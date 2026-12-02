import AVFoundation

/// Configures AVAudioSession so video audio continues playing when backgrounded or locked.
@MainActor
enum AudioSessionManager {
    static func configure(backgroundEnabled: Bool) {
        Task.detached(priority: .userInitiated) {
            let session = AVAudioSession.sharedInstance()
            do {
                if backgroundEnabled {
                    try session.setCategory(
                        .playback,
                        mode: .moviePlayback,
                        options: [.allowAirPlay, .allowBluetoothA2DP]
                    )
                    try session.setActive(true)
                } else {
                    try session.setCategory(.ambient, mode: .default)
                }
            } catch {
                // Audio session errors are non-fatal on Simulator or restricted environments.
            }
        }
    }
}
