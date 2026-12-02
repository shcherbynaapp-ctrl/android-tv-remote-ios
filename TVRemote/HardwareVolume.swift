import AVFoundation
import MediaPlayer
import SwiftUI

/// Turns the iPhone side volume buttons into TV volume buttons.
///
/// iOS has no public API for the buttons themselves, so we watch the system
/// output volume and put it back to the middle after every press. A hidden
/// MPVolumeView hides the system volume HUD and lets us set the level.
/// The phone's own volume is restored when the feature stops.
final class HardwareVolume {
    static let shared = HardwareVolume()

    var onUp: (() -> Void)?
    var onDown: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()
    private var observation: NSKeyValueObservation?
    private weak var volumeView: MPVolumeView?
    private var originalVolume: Float?
    private let middle: Float = 0.5
    private(set) var isRunning = false

    func attach(_ view: MPVolumeView) {
        volumeView = view
    }

    func start() {
        guard !isRunning else { return }
        do {
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }
        isRunning = true
        originalVolume = session.outputVolume
        setSystemVolume(middle)
        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self, let value = change.newValue else { return }
            DispatchQueue.main.async { self.handle(value) }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        observation?.invalidate()
        observation = nil
        if let originalVolume { setSystemVolume(originalVolume) }
        originalVolume = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, !self.isRunning else { return }
            try? self.session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func handle(_ value: Float) {
        guard isRunning else { return }
        if value > middle + 0.001 {
            onUp?()
        } else if value < middle - 0.001 {
            onDown?()
        } else {
            return // our own reset back to the middle
        }
        setSystemVolume(middle)
    }

    private func setSystemVolume(_ value: Float) {
        guard let slider = volumeView?.subviews.compactMap({ $0 as? UISlider }).first else { return }
        DispatchQueue.main.async { slider.value = value }
    }
}

/// Invisible MPVolumeView: while it is on screen iOS does not show its volume HUD.
struct SystemVolumeHost: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: -200, y: -200, width: 10, height: 10))
        view.alpha = 0.001
        view.isUserInteractionEnabled = false
        HardwareVolume.shared.attach(view)
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
