import AVFoundation
import MediaPlayer
import UIKit

/// Callbacks for Lock Screen, Dynamic Island, and CarPlay media remote commands.
struct RemoteCommandHandlers: Sendable {
    var onPlay: @MainActor @Sendable () -> Void
    var onPause: @MainActor @Sendable () -> Void
    var onTogglePlayPause: @MainActor @Sendable () -> Void
    var onSkipForward: @MainActor @Sendable (Double) -> Void
    var onSkipBackward: @MainActor @Sendable (Double) -> Void
    var onNextTrack: @MainActor @Sendable () -> Void
}

/// Configures AVAudioSession and MPRemoteCommandCenter so audio continues playing in the background.
@MainActor
enum AudioSessionManager {
    private static var commandsConfigured = false
    private static var notificationsConfigured = false
    private static var handlers: RemoteCommandHandlers?
    private static var keepAlivePlayer: AVAudioPlayer?

    private static let silentWAVData: Data = {
        let sampleRate: UInt32 = 8000
        let dataSize: UInt32 = sampleRate * 2 // 1 second, 16-bit mono
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        var chunkSize = (36 + dataSize).littleEndian
        data.append(Data(bytes: &chunkSize, count: 4))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        var subchunk1Size = UInt32(16).littleEndian
        data.append(Data(bytes: &subchunk1Size, count: 4))
        var audioFormat = UInt16(1).littleEndian
        data.append(Data(bytes: &audioFormat, count: 2))
        var numChannels = UInt16(1).littleEndian
        data.append(Data(bytes: &numChannels, count: 2))
        var sr = sampleRate.littleEndian
        data.append(Data(bytes: &sr, count: 4))
        var byteRate = (sampleRate * 2).littleEndian
        data.append(Data(bytes: &byteRate, count: 4))
        var blockAlign = UInt16(2).littleEndian
        data.append(Data(bytes: &blockAlign, count: 2))
        var bitsPerSample = UInt16(16).littleEndian
        data.append(Data(bytes: &bitsPerSample, count: 2))
        data.append(contentsOf: "data".utf8)
        var subchunk2Size = dataSize.littleEndian
        data.append(Data(bytes: &subchunk2Size, count: 4))
        data.append(Data(count: Int(dataSize)))
        return data
    }()

    static func configure(backgroundEnabled: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if backgroundEnabled {
                try session.setCategory(
                    .playback,
                    mode: .default,
                    options: [.allowAirPlay, .allowBluetoothA2DP]
                )
                try session.setActive(true)
                UIApplication.shared.beginReceivingRemoteControlEvents()
            } else {
                try session.setCategory(.ambient, mode: .default)
            }
        } catch {
            // Audio session errors are non-fatal on Simulator or restricted environments.
        }
    }

    static func registerRemoteHandlers(_ newHandlers: RemoteCommandHandlers) {
        handlers = newHandlers
        guard !commandsConfigured else { return }
        commandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { _ in
            Task { @MainActor in handlers?.onPlay() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { _ in
            Task { @MainActor in handlers?.onPause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in handlers?.onTogglePlayPause() }
            return .success
        }

        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in handlers?.onSkipForward(interval) }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in handlers?.onSkipBackward(interval) }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { _ in
            Task { @MainActor in handlers?.onNextTrack() }
            return .success
        }

        configureAudioNotifications()
    }

    private static func configureAudioNotifications() {
        guard !notificationsConfigured else { return }
        notificationsConfigured = true

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in
                guard let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
                switch type {
                case .began:
                    keepAlivePlayer?.pause()
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
                    if options.contains(.shouldResume) {
                        try? AVAudioSession.sharedInstance().setActive(true)
                        if keepAlivePlayer != nil {
                            keepAlivePlayer?.play()
                        }
                        handlers?.onPlay()
                    }
                @unknown default:
                    break
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { notification in
            let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                guard let reasonValue,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue),
                      reason == .oldDeviceUnavailable else { return }
                handlers?.onPause()
            }
        }
    }

    static func updateNowPlaying(
        title: String,
        duration: Double? = nil,
        elapsedTime: Double? = nil,
        isPlaying: Bool = true
    ) {
        guard !title.isEmpty else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "TubePlus",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let duration, duration.isFinite, duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let elapsedTime, elapsedTime.isFinite, elapsedTime >= 0 {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsedTime
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    static func startBackgroundKeepAlive() {
        configure(backgroundEnabled: true)
        if let player = keepAlivePlayer {
            if !player.isPlaying {
                player.play()
            }
            return
        }
        do {
            let player = try AVAudioPlayer(data: silentWAVData, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = 0.001
            player.prepareToPlay()
            player.play()
            keepAlivePlayer = player
        } catch {
            // Non-fatal on Simulator or restricted audio environments.
        }
    }

    static func stopBackgroundKeepAlive() {
        keepAlivePlayer?.stop()
    }
}
