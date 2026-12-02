import AVFoundation
import MediaPlayer

/// Configures AVAudioSession and MPRemoteCommandCenter so audio continues playing in the background.
@MainActor
enum AudioSessionManager {
    private static var commandsConfigured = false

    static func configure(backgroundEnabled: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if backgroundEnabled {
                try session.setCategory(
                    .playback,
                    mode: .moviePlayback,
                    options: [.allowAirPlay, .allowBluetoothA2DP]
                )
                try session.setActive(true)
                configureRemoteCommandsIfNeeded()
            } else {
                try session.setCategory(.ambient, mode: .default)
            }
        } catch {
            // Audio session errors are non-fatal on Simulator or restricted environments.
        }
    }

    static func updateNowPlaying(title: String) {
        guard !title.isEmpty else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "TubePlus",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
    }

    private static func configureRemoteCommandsIfNeeded() {
        guard !commandsConfigured else { return }
        commandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
    }
}
