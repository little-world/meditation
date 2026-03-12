import CoreHaptics
import UIKit

/// Drives haptic patterns that guide you toward stillness.
final class HapticEngine {

    private var engine: CHHapticEngine?
    private var currentPlayer: CHHapticPatternPlayer?
    private var advancedPlayer: CHHapticAdvancedPatternPlayer?
    private var breathTimer: Timer?

    init() {
        setupEngine()
    }

    private func setupEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }

        do {
            engine = try CHHapticEngine()
            engine?.resetHandler = { [weak self] in
                try? self?.engine?.start()
            }
            try engine?.start()
        } catch {
            print("Haptic engine failed: \(error)")
        }
    }

    func stop() {
        breathTimer?.invalidate()
        breathTimer = nil
        try? currentPlayer?.stop(atTime: 0)
        try? advancedPlayer?.stop(atTime: 0)
        currentPlayer = nil
        advancedPlayer = nil
    }

    // MARK: - Patterns

    func play(_ pattern: Transition.HapticPattern) {
        stop()

        switch pattern {
        case .heartbeat(let bpm):
            playHeartbeat(bpm: bpm)
        case .breathe(let inhale, let exhale):
            playBreathing(inhale: inhale, exhale: exhale)
        case .tap:
            playTap()
        case .doubleTap:
            playDoubleTap()
        case .longFade:
            playLongFade()
        case .none:
            break
        }
    }

    private func playTap() {
        guard let engine else { return }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.6),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.4)
            ],
            relativeTime: 0
        )
        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {}
    }

    private func playDoubleTap() {
        guard let engine else { return }
        let tap1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.7),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
            ],
            relativeTime: 0
        )
        let tap2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)
            ],
            relativeTime: 0.12
        )
        do {
            let pattern = try CHHapticPattern(events: [tap1, tap2], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {}
    }

    private func playHeartbeat(bpm: Double) {
        let interval = 60.0 / bpm

        breathTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.playTap()
        }
    }

    private func playBreathing(inhale: TimeInterval, exhale: TimeInterval) {
        guard let engine else { return }

        let cycle = inhale + exhale

        // Inhale: rising continuous haptic
        let inhaleEvent = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1)
            ],
            relativeTime: 0,
            duration: inhale
        )

        // Ramp up intensity during inhale
        let rampUp = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.1),
                CHHapticParameterCurve.ControlPoint(relativeTime: inhale, value: 0.5),
            ],
            relativeTime: 0
        )

        // Exhale: falling continuous haptic
        let exhaleEvent = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.05)
            ],
            relativeTime: inhale + 0.3,  // brief pause at top
            duration: exhale
        )

        let rampDown = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.5),
                CHHapticParameterCurve.ControlPoint(relativeTime: exhale, value: 0.0),
            ],
            relativeTime: inhale + 0.3
        )

        do {
            let pattern = try CHHapticPattern(
                events: [inhaleEvent, exhaleEvent],
                parameterCurves: [rampUp, rampDown]
            )
            advancedPlayer = try engine.makeAdvancedPlayer(with: pattern)
            advancedPlayer?.loopEnabled = true
            try advancedPlayer?.start(atTime: 0)
        } catch {}
    }

    private func playLongFade() {
        guard let engine else { return }

        let event = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1)
            ],
            relativeTime: 0,
            duration: 5.0
        )

        let fade = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.5),
                CHHapticParameterCurve.ControlPoint(relativeTime: 5.0, value: 0.0),
            ],
            relativeTime: 0
        )

        do {
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [fade])
            currentPlayer = try engine.makePlayer(with: pattern)
            try currentPlayer?.start(atTime: 0)
        } catch {}
    }
}
