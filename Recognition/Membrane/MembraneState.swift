import Foundation
import simd

struct TouchPoint {
    var position: SIMD2<Float>  // normalized 0..1
    var energy: Float
    var time: Float
}

@Observable
final class MembraneState {
    var time: Float = 0
    var dustLevel: Float = 0.3
    var dampingFactor: Float = 0.9955
    var waveSpeed: Float = 0.3
    var activeTouches: [TouchPoint] = []
    var lensType: Int = 0  // 0 = wave, 1 = landscape

    // Simulation grid size
    let gridWidth: Int = 512
    let gridHeight: Int = 512
}
