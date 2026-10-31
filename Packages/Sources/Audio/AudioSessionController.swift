import AVFoundation

/// Owns the AVAudioSession policy for gameplay and turns system events into intents.
///
/// - Category `.ambient`: the ring/silent switch mutes the game, and other apps' audio
///   (music, podcasts) keeps playing, which suits an arcade game.
/// - Interruptions (phone call, Siri, alarm): report `.interrupted`; on `.ended` report
///   `.interruptionEnded`. The game stays paused either way; the player resumes it.
/// - Headphones unplugged (`.oldDeviceUnavailable`): report `.outputLost` so the game
///   pauses instead of suddenly playing through the speaker.
@MainActor
public final class AudioSessionController {
    public enum Event: Sendable, Equatable {
        case interrupted
        case interruptionEnded
        case outputLost
        case mediaServicesReset
    }

    public var onEvent: ((Event) -> Void)?
    private var observers: [NSObjectProtocol] = []

    public init() {}

    public func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.ambient, mode: .default, options: [])
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        guard observers.isEmpty else { return }

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated { self?.handleInterruption(raw.flatMap(AVAudioSession.InterruptionType.init)) }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: session, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                if raw.flatMap(AVAudioSession.RouteChangeReason.init) == .oldDeviceUnavailable {
                    self?.onEvent?(.outputLost)
                }
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onEvent?(.mediaServicesReset) }
        })
    }

    public func deactivate() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func handleInterruption(_ type: AVAudioSession.InterruptionType?) {
        switch type {
        case .began: onEvent?(.interrupted)
        case .ended: onEvent?(.interruptionEnded)
        default: break
        }
    }
}
