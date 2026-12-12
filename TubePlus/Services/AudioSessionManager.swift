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

/// Seam isolating AVAudioSession and MPRemoteCommandCenter from ViewModels and tests.
@MainActor
protocol AudioSessionControlling: AnyObject {
    func configure(backgroundEnabled: Bool)
    func registerRemoteHandlers(_ handlers: RemoteCommandHandlers)
}

/// Configures AVAudioSession and MPRemoteCommandCenter so audio continues playing in the background.
@MainActor
final class AudioSessionManager: AudioSessionControlling {
    private var commandsConfigured = false
    private var notificationsConfigured = false
    private var isConfiguredForBackground = false
    private var handlers: RemoteCommandHandlers?
    nonisolated(unsafe) private var notificationObservers: [NSObjectProtocol] = []

    deinit {
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func configure(backgroundEnabled: Bool) {
        guard isConfiguredForBackground != backgroundEnabled else { return }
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
                isConfiguredForBackground = true
            } else {
                try session.setCategory(.ambient, mode: .default)
                isConfiguredForBackground = false
            }
        } catch {
            // Audio session errors are non-fatal on Simulator or restricted environments.
        }
    }

    func registerRemoteHandlers(_ newHandlers: RemoteCommandHandlers) {
        handlers = newHandlers
        guard !commandsConfigured else { return }
        commandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.handlers?.onPlay() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.handlers?.onPause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.handlers?.onTogglePlayPause() }
            return .success
        }

        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.handlers?.onSkipForward(interval) }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.handlers?.onSkipBackward(interval) }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.handlers?.onNextTrack() }
            return .success
        }

        configureAudioNotifications()
    }

    private func configureAudioNotifications() {
        guard !notificationsConfigured else { return }
        notificationsConfigured = true

        let interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in
                guard let self,
                      let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
                switch type {
                case .began:
                    break
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
                    if options.contains(.shouldResume) {
                        try? AVAudioSession.sharedInstance().setActive(true)
                        self.handlers?.onPlay()
                    }
                @unknown default:
                    break
                }
            }
        }

        let routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in
                guard let self,
                      let reasonValue,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue),
                      reason == .oldDeviceUnavailable else { return }
                self.handlers?.onPause()
            }
        }

        notificationObservers = [interruptionObserver, routeObserver]
    }
}
