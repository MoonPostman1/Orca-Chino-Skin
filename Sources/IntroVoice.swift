import AVFoundation
import Foundation

enum IntroVoiceMix {
    static let sampleRate = 48_000
    static let voiceStart = 4.65
    static let voiceLimit = 2.85

    enum MixError: LocalizedError {
        case unreadable, silent, tooLong, missingChimes

        var errorDescription: String? {
            switch self {
            case .unreadable: return "无法解码所选文件的音轨。请检查文件是否包含可播放的声音。"
            case .silent: return "文件中没有检测到可用的人声。"
            case .tooLong: return "裁掉首尾静音后的配音最长为 2.85 秒。"
            case .missingChimes: return "无法读取 48 kHz 内置风铃音轨。请重新生成音轨并构建应用。"
            }
        }
    }

    static func prepare(voice: URL, chimes: URL) async throws -> Data {
        let speech = try await readVoice(voice)
        let file = try AVAudioFile(forReading: chimes)
        let format = file.processingFormat
        let frames = Int(file.length)
        let offset = Int(voiceStart * Double(sampleRate))
        guard format.sampleRate == Double(sampleRate), format.channelCount == 2,
              frames >= offset + speech.count,
              let bed = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else {
            throw MixError.missingChimes
        }
        try file.read(into: bed)
        guard Int(bed.frameLength) == frames, let channels = bed.floatChannelData else { throw MixError.missingChimes }

        let peak = speech.reduce(Float.zero) { max($0, abs($1)) }
        let gain = min(8, 0.64 / peak)
        let attack = Double(sampleRate) * 0.006
        let release = Double(sampleRate) * 0.065
        let duckBefore = Int(Double(sampleRate) * 0.025)
        let duckAfter = Int(Double(sampleRate) * 0.095)
        var mix = Wave24(frameCount: frames, sampleRate: sampleRate)
        for frame in 0..<frames {
            let position = frame - offset
            let remaining = speech.count - position
            let duckIn = smooth(Double(position + duckBefore) / Double(duckBefore))
            let duckOut = smooth(Double(remaining + duckAfter) / Double(duckAfter))
            let bedGain = 1 - 0.27 * duckIn * duckOut
            var voice: Float = 0
            if position >= 0 && remaining > 0 {
                let envelope = smooth(Double(position) / attack) * smooth(Double(remaining - 1) / release)
                voice = softLimit(speech[position] * gain) * envelope
            }
            mix.append(channels[0][frame] * bedGain + voice)
            mix.append(channels[1][frame] * bedGain + voice)
        }
        return mix.data
    }

    private static func readVoice(_ url: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw MixError.unreadable }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MixError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? MixError.unreadable }
        defer { if reader.status == .reading { reader.cancelReading() } }

        let limit = Int(voiceLimit * Double(sampleRate))
        let silenceFloor: Float = 0.0015
        // Lossy decoding and resampling can leave a quiet ripple past the cut.
        let edgeTolerance = sampleRate / 1000
        let tailTolerance = 30 * edgeTolerance
        var speech: [Float] = []
        var firstActive: Int?
        var lastActive = 0
        var overflowPeak: Float = 0
        var position = 0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let description = sample.formatDescription else { throw MixError.unreadable }
            let format = AVAudioFormat(cmAudioFormatDescription: description)
            guard sample.numSamples > 0, format.sampleRate == Double(sampleRate), format.channelCount == 1,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples))
            else { throw MixError.unreadable }
            buffer.frameLength = buffer.frameCapacity
            let result = CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(buffer.frameLength),
                                                                     into: buffer.mutableAudioBufferList)
            guard result == noErr, let samples = buffer.floatChannelData?[0] else { throw MixError.unreadable }
            for index in 0..<Int(buffer.frameLength) {
                let value = samples[index].isFinite ? samples[index] : 0
                let active = abs(value) >= silenceFloor
                if active && firstActive == nil { firstActive = position }
                if let firstActive {
                    let relative = position - firstActive
                    if relative < limit {
                        speech.append(value)
                        if active { lastActive = relative + 1 }
                    } else if active {
                        guard relative < limit + tailTolerance else { throw MixError.tooLong }
                        if relative >= limit + edgeTolerance { overflowPeak = max(overflowPeak, abs(value)) }
                    }
                }
                position += 1
            }
        }
        guard reader.status == .completed else { throw reader.error ?? MixError.unreadable }
        guard lastActive > 0 else { throw MixError.silent }
        let peak = speech.reduce(Float.zero) { max($0, abs($1)) }
        guard overflowPeak <= min(0.015, 0.10 * peak) else { throw MixError.tooLong }
        speech.removeLast(speech.count - lastActive)
        return speech
    }

    private static func smooth(_ progress: Double) -> Float {
        let value = Float(min(1, max(0, progress)))
        return value * value * (3 - 2 * value)
    }

    private static func softLimit(_ sample: Float) -> Float {
        let knee: Float = 0.48
        let range: Float = 0.28
        let magnitude = abs(sample)
        guard magnitude > knee else { return sample }
        let limited = knee + range * (1 - exp(-(magnitude - knee) / range))
        return sample.sign == .minus ? -limited : limited
    }

    private struct Wave24 {
        var data = Data()

        init(frameCount: Int, sampleRate: Int) {
            let byteCount = UInt32(frameCount * 6)
            data.reserveCapacity(44 + Int(byteCount))
            data.append(contentsOf: "RIFF".utf8)
            appendLE(36 + byteCount)
            data.append(contentsOf: "WAVEfmt ".utf8)
            appendLE(UInt32(16))
            appendLE(UInt16(1)) // Linear PCM
            appendLE(UInt16(2))
            appendLE(UInt32(sampleRate))
            appendLE(UInt32(sampleRate * 6))
            appendLE(UInt16(6))
            appendLE(UInt16(24))
            data.append(contentsOf: "data".utf8)
            appendLE(byteCount)
        }

        mutating func append(_ sample: Float) {
            let value = Int32((min(0.999_999, max(-1, sample)) * 8_388_608).rounded())
            data.append(UInt8(truncatingIfNeeded: value))
            data.append(UInt8(truncatingIfNeeded: value >> 8))
            data.append(UInt8(truncatingIfNeeded: value >> 16))
        }

        private mutating func appendLE<T: FixedWidthInteger>(_ integer: T) {
            Swift.withUnsafeBytes(of: integer.littleEndian) { data.append(contentsOf: $0) }
        }
    }
}
