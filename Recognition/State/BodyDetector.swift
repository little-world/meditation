import CoreMotion
import Combine

/// Detects physical state from accelerometer and device orientation.
@Observable
final class BodyDetector {

    enum Posture: String {
        case unknown
        case standing    // upright, not moving
        case walking     // upright, rhythmic motion
        case sitting     // stable, lower than standing
        case lyingDown   // horizontal
        case faceDown    // phone face-down on surface
    }

    private(set) var posture: Posture = .unknown
    private(set) var isMoving = false
    private(set) var motionIntensity: Double = 0  // 0 = still, 1 = vigorous

    private let motionManager = CMMotionManager()
    private var accelerationHistory: [CMAcceleration] = []
    private let historySize = 30  // ~0.5 seconds at 60Hz

    func start() {
        guard motionManager.isAccelerometerAvailable else { return }
        motionManager.accelerometerUpdateInterval = 1.0 / 60.0

        motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            self.process(data.acceleration)
        }
    }

    func stop() {
        motionManager.stopAccelerometerUpdates()
    }

    private func process(_ accel: CMAcceleration) {
        accelerationHistory.append(accel)
        if accelerationHistory.count > historySize {
            accelerationHistory.removeFirst()
        }

        guard accelerationHistory.count >= 10 else { return }

        // Compute motion intensity (variance of acceleration magnitude)
        let magnitudes = accelerationHistory.map { sqrt($0.x * $0.x + $0.y * $0.y + $0.z * $0.z) }
        let mean = magnitudes.reduce(0, +) / Double(magnitudes.count)
        let variance = magnitudes.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(magnitudes.count)

        motionIntensity = min(variance * 50, 1.0)  // normalized
        isMoving = variance > 0.005

        // Detect posture from gravity direction
        let latest = accel

        // Face-down: z strongly positive (back of phone faces up)
        if latest.z > 0.85 && !isMoving {
            posture = .faceDown
            return
        }

        // Lying down: z strongly negative (screen faces up) and stable
        if latest.z < -0.85 && !isMoving {
            posture = .lyingDown
            return
        }

        // Upright: y strongly negative (portrait, top up)
        let isUpright = abs(latest.y) > 0.6

        if isUpright && isMoving && variance > 0.01 {
            posture = .walking
        } else if isUpright && !isMoving {
            posture = .standing
        } else if !isMoving {
            posture = .sitting
        }
    }
}
