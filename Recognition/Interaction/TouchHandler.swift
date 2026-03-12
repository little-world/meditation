import SwiftUI

struct MembraneGestureView: View {
    let state: MembraneState

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let normalized = SIMD2<Float>(
                                Float(value.location.x / geo.size.width),
                                Float(value.location.y / geo.size.height)
                            )
                            let touch = TouchPoint(
                                position: normalized,
                                energy: 1.0,
                                time: state.time
                            )
                            // Keep only the latest touch for single-finger
                            state.activeTouches = [touch]
                        }
                        .onEnded { _ in
                            state.activeTouches = []
                        }
                )
                .simultaneousGesture(
                    // Horizontal swipe to switch lenses
                    DragGesture(minimumDistance: 100)
                        .onEnded { value in
                            let horizontal = value.translation.width
                            if abs(horizontal) > abs(value.translation.height) * 2 {
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    state.lensType = state.lensType == 0 ? 1 : 0
                                }
                            }
                        }
                )
        }
    }
}
