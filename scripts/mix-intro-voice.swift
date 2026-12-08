import Foundation

@main
struct MixIntroVoice {
    static func main() async {
        let files = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }
        guard files.count == 3 else { exit(2) }
        do {
            let mix = try await IntroVoiceMix.prepare(voice: files[0], chimes: files[1])
            try mix.write(to: files[2])
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
}
