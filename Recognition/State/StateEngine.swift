import Foundation
import Combine

/// The central state machine. Detects where you are and guides you toward stillness.
@Observable
final class StateEngine {

    private(set) var currentState: MindState = .agitated
    private(set) var currentTransition: Transition?
    private(set) var transitionProgress: Double = 0  // 0..1

    let bodyDetector = BodyDetector()
    let membraneState = MembraneState()

    // Session tracking
    private(set) var sessionStart: Date = .now
    private(set) var stateHistory: [(MindState, Date)] = []

    // Timing
    private var transitionStartTime: Date?
    private var silenceStartTime: Date?
    private var tickTimer: Timer?
    private var ambientDropTimer: Float = 0

    // Adaptivity: how often user arrives in each state
    private var arrivalCounts: [MindState: Int] = [:]

    func start() {
        bodyDetector.start()
        sessionStart = .now
        stateHistory = [(.agitated, .now)]

        // Estimate initial state from body
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }

        // Begin first transition after a moment
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.beginNextTransition()
        }
    }

    func stop() {
        bodyDetector.stop()
        tickTimer?.invalidate()
        tickTimer = nil
    }

    // MARK: - State transitions

    private func tick() {
        // Update membrane to match current state
        updateMembrane()

        // Check if current transition completed via body detection
        if let transition = currentTransition {
            checkTransitionCompletion(transition)
        }

        // Check for state changes based on body
        detectStateFromBody()

        // Track silence duration
        if currentState == .still || currentState == .open {
            if silenceStartTime == nil {
                silenceStartTime = .now
            }
        } else {
            silenceStartTime = nil
        }

        // Update transition progress for timed transitions
        if let transition = currentTransition,
           let duration = transition.duration,
           let startTime = transitionStartTime {
            transitionProgress = min(Date.now.timeIntervalSince(startTime) / duration, 1.0)
            if transitionProgress >= 1.0 {
                completeTransition()
            }
        }
    }

    private func detectStateFromBody() {
        let body = bodyDetector

        // Face-down → at least still
        if body.posture == .faceDown && currentState < .still {
            moveTo(.still)
            return
        }

        // High motion intensity → probably agitated or restless
        if body.motionIntensity > 0.3 && currentState > .restless {
            moveTo(.restless)
            return
        }

        // Lying down and still for a while → present or still
        if body.posture == .lyingDown && !body.isMoving && currentState < .present {
            moveTo(.present)
        }
    }

    private func checkTransitionCompletion(_ transition: Transition) {
        guard transition.duration == nil else { return }  // timed transitions complete via tick

        let body = bodyDetector

        switch transition.kind {
        case .physical:
            // "Stand up" → detected standing
            if transition.instruction.lowercased().contains("stand") && body.posture == .standing {
                completeTransition()
            }
            // "Walk" → detected walking then stopping
            if transition.instruction.lowercased().contains("walk") && body.posture == .standing && !body.isMoving {
                completeTransition()
            }
            // "Sit down" → detected sitting
            if transition.instruction.lowercased().contains("sit") && body.posture == .sitting {
                completeTransition()
            }
            // "Lie down" → detected lying
            if transition.instruction.lowercased().contains("lie") && body.posture == .lyingDown {
                completeTransition()
            }

        case .surrender:
            // "Lay phone face down" → detected face-down
            if transition.instruction.lowercased().contains("face down") && body.posture == .faceDown {
                completeTransition()
            }

        default:
            break
        }
    }

    private func completeTransition() {
        let nextState = MindState(rawValue: currentState.rawValue + 1) ?? .open
        moveTo(nextState)
    }

    private func moveTo(_ state: MindState) {
        guard state != currentState else { return }
        currentState = state
        stateHistory.append((state, .now))
        arrivalCounts[state, default: 0] += 1
        currentTransition = nil
        transitionStartTime = nil
        transitionProgress = 0

        // Brief pause before next transition
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.beginNextTransition()
        }
    }

    private func beginNextTransition() {
        let options = TransitionLibrary.transitions(from: currentState)
        guard !options.isEmpty else {
            // We're at open — nothing to do
            currentTransition = nil
            return
        }

        // Pick a transition — for now random, later adaptive
        let transition = pickTransition(from: options)
        currentTransition = transition
        transitionStartTime = .now
        transitionProgress = 0
    }

    private func pickTransition(from options: [Transition]) -> Transition {
        // Adaptive: prefer physical transitions if user is often agitated
        // For now: weighted random based on body state
        let body = bodyDetector

        if body.isMoving {
            // If already moving, prefer attention/breath over more physical
            let preferred = options.filter { $0.kind == .attention || $0.kind == .breath }
            if let pick = preferred.randomElement() { return pick }
        }

        return options.randomElement()!
    }

    // MARK: - Membrane sync

    private func updateMembrane() {
        let target = currentState

        // Smoothly interpolate membrane parameters toward target state
        let speed: Float = 0.02

        membraneState.dampingFactor += (target.damping - membraneState.dampingFactor) * speed
        membraneState.dustLevel += (target.dustVisibility - membraneState.dustLevel) * speed

        // Inject ambient energy based on state (simulates internal restlessness)
        // Rare random ripples — one every few seconds at most
        if currentState <= .restless && ambientDropTimer <= 0 {
            let energy = target.membraneEnergy
            let randomTouch = TouchPoint(
                position: SIMD2<Float>(Float.random(in: 0.1...0.9), Float.random(in: 0.1...0.9)),
                energy: energy * 0.8,
                time: membraneState.time
            )
            membraneState.activeTouches.append(randomTouch)

            // Clean up after one frame
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                self?.membraneState.activeTouches.removeAll { $0.time == randomTouch.time }
            }

            // Next ambient drop in 3–10 seconds
            ambientDropTimer = Float.random(in: 3...10)
        }
        ambientDropTimer -= 0.5  // tick runs every 0.5s
    }

    // MARK: - Session info

    var silenceDuration: TimeInterval {
        guard let start = silenceStartTime else { return 0 }
        return Date.now.timeIntervalSince(start)
    }

    var sessionDuration: TimeInterval {
        Date.now.timeIntervalSince(sessionStart)
    }
}
