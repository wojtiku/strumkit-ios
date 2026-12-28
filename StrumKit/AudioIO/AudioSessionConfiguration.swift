import AVFoundation
import Foundation

/// The device-specific `AVAudioSession` configuration for microphone capture, and
/// the notifications that report changes to it.
///
/// Behind the microphone seam. What the session is asked for — a measurement-mode
/// category so Apple's voice processing leaves the low strings alone, a 10 ms
/// preferred I/O duration, never a Bluetooth headset's microphone — is a property of
/// the device the tuner happens to be running on, and nothing above the seam can act
/// on any of it.
///
/// The interruption and route-change observers are registered once and live as long
/// as this object, removed in `deinit`. Deliberately *not* tied to the tap's
/// lifetime: an interruption is reported whether or not a tap is installed, and the
/// notification that it *ended* — the one carrying the system's invitation to
/// resume — arrives after the tap has been stopped, because stopping the tap is
/// what the interruption caused. Unregistering on stop meant the resume could never
/// be heard, and the tuner sat at "interrupted" until the player toggled it by hand.
final class AudioSessionConfiguration: @unchecked Sendable {
    /// Reports that the system took the session away and, if it gave it back,
    /// whether it invited capture to resume.
    var onInterruption: (@Sendable (_ began: Bool, _ shouldResume: Bool) -> Void)?
    /// Reports that a running capture is on the wrong input, or on one that no longer
    /// exists: a device was plugged in or pulled out, or the system's audio restarted.
    var onInputLost: (@Sendable () -> Void)?

    #if os(iOS)
    private var interruptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var mediaResetObserver: NSObjectProtocol?
    #endif

    /// Configures and activates the shared session, and subscribes to the
    /// notifications that report changes to it.
    func activate() throws {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            // Measurement mode keeps Apple's gain control and voice filters off the signal:
            // both reshape a decaying string, and the high-pass eats a low E.
            //
            // Bluetooth is allowed for playback only. Allowing the hands-free profile makes
            // the headset's microphone the input as soon as AirPods are in — a voice
            // microphone, at the player's ear, band-limited and noise-suppressed.
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]
            )
            // The built-in microphone's own rate, so nothing is resampled on the way in.
            // A preference: an interface that runs at another rate keeps it.
            try? session.setPreferredSampleRate(48_000)
            // Without this the confirmation tap is silenced for as long as the tuner listens.
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            // Ten milliseconds: each hardware buffer is handed straight to the analysis,
            // so this is how evenly, and how late, the readings arrive.
            try session.setPreferredIOBufferDuration(0.010)

            // Hardware gain is left alone: raising it raises the room with the string, and
            // the detector works on the ratio between the two.

            try session.setActive(true, options: .notifyOthersOnDeactivation)

            // Register notification observers for interruptions and route changes
            if self.interruptionObserver == nil {
                self.interruptionObserver = NotificationCenter.default.addObserver(
                    forName: AVAudioSession.interruptionNotification,
                    object: session,
                    queue: nil
                ) { [weak self] notification in
                    guard let self,
                          let userInfo = notification.userInfo,
                          let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }

                    switch type {
                    case .began:
                        self.onInterruption?(true, false)
                    case .ended:
                        var shouldResume = false
                        if let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                            shouldResume = options.contains(.shouldResume)
                        }
                        self.onInterruption?(false, shouldResume)
                    @unknown default:
                        break
                    }
                }
            }

            if self.routeChangeObserver == nil {
                self.routeChangeObserver = NotificationCenter.default.addObserver(
                    forName: AVAudioSession.routeChangeNotification,
                    object: session,
                    queue: nil
                ) { [weak self] notification in
                    guard let self,
                          let userInfo = notification.userInfo,
                          let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }

                    // Activating the session reports a route change of its own. Only a
                    // change of device is a reason to start again; answering the others
                    // would have the tuner restarting because it had just started.
                    switch reason {
                    case .newDeviceAvailable, .oldDeviceUnavailable, .wakeFromSleep:
                        self.onInputLost?()
                    default:
                        break
                    }
                }
            }

            if self.mediaResetObserver == nil {
                self.mediaResetObserver = NotificationCenter.default.addObserver(
                    forName: AVAudioSession.mediaServicesWereResetNotification,
                    object: session,
                    queue: nil
                ) { [weak self] _ in
                    self?.onInputLost?()
                }
            }
        } catch {
            print("[StrumKit] AVAudioSession setup failure: \(error.localizedDescription)")
            throw AudioCaptureError.sessionActivationFailed(error.localizedDescription)
        }
        #endif
    }

    /// Releases the session. Failing to is worth a log line and nothing more: the
    /// tap is already gone by the time this runs, and there is nothing to retry.
    func deactivate() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            print("[StrumKit] Could not deactivate AVAudioSession: \(error.localizedDescription)")
        }
        #endif
    }

    #if os(iOS)
    /// Observers are registered once and live as long as this object — see the type
    /// comment for why they are not tied to the tap. They capture `self` weakly, so
    /// unregistering here is tidiness rather than correctness.
    deinit {
        if let obs = interruptionObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = routeChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = mediaResetObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }
    #endif
}
