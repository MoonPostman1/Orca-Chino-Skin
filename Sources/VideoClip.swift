import AVFoundation
import Foundation
import QuartzCore

enum VideoSlot: Int, CaseIterable {
    case intro, background

    var title: String { self == .intro ? "开屏视频" : "背景视频" }
    var preferenceKey: String { self == .intro ? "introVideoBookmark" : "backgroundVideoBookmark" }
}

@MainActor
final class VideoClip {
    enum LoadError: LocalizedError {
        case unsupported

        var errorDescription: String? {
            "请选择 macOS 可解码的 MP4 或 MOV 视频。"
        }
    }

    let url: URL
    let duration: Double
    let layer: AVPlayerLayer
    private let player: AVPlayer
    private let looper: AVPlayerLooper?
    private var playing = false

    static func load(_ url: URL, for slot: VideoSlot) async throws -> VideoClip {
        guard ["mp4", "mov"].contains(url.pathExtension.lowercased()),
              url.isFileURL else { throw LoadError.unsupported }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard try await asset.load(.isPlayable), duration.isFinite, duration > 0, !tracks.isEmpty else {
            throw LoadError.unsupported
        }
        return VideoClip(url: url, asset: asset, duration: duration, loops: slot == .background)
    }

    private init(url: URL, asset: AVURLAsset, duration: Double, loops: Bool) {
        self.url = url
        self.duration = duration
        let item = AVPlayerItem(asset: asset)
        if loops {
            let queue = AVQueuePlayer()
            looper = AVPlayerLooper(player: queue, templateItem: item)
            queue.isMuted = true
            player = queue
        } else {
            looper = nil
            player = AVPlayer(playerItem: item)
            player.actionAtItemEnd = .pause
        }
        layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
    }

    var failed: Bool { looper?.status == .failed || player.currentItem?.status == .failed || player.status == .failed }

    var elapsed: Double {
        let time = player.currentTime().seconds
        return time.isFinite ? max(0, min(duration, time)) : 0
    }

    func play() {
        guard !playing else { return }
        playing = true
        player.play()
    }

    func pause() {
        guard playing else { return }
        playing = false
        player.pause()
    }

    func rewind() {
        pause()
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setVolume(_ volume: Float) {
        guard player.volume != volume else { return }
        player.volume = volume
    }
}
