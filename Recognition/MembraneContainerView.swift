import SwiftUI

struct MembraneContainerView: View {
    @State private var engine = StateEngine()
    @State private var haptics = HapticEngine()
    @State private var showInstruction = false
    @State private var instructionOpacity: Double = 0
    @State private var screenBlack = false

    var body: some View {
        ZStack {
            // Black background for silence mode
            Color.black

            // The membrane — fills everything, fades in silence
            if !screenBlack {
                MembraneView(state: engine.membraneState)
                    .transition(.opacity)

                // Gesture overlay for touch interaction
                MembraneGestureView(state: engine.membraneState)
            }

            // Instruction overlay
            if let transition = engine.currentTransition, !transition.instruction.isEmpty {
                VStack {
                    Spacer()

                    Text(transition.instruction)
                        .font(.system(size: 20, weight: .light, design: .serif))
                        .foregroundStyle(.white.opacity(instructionOpacity))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .padding(.bottom, 120)
                }
                .allowsHitTesting(false)
            }

            // State indicator — very subtle, bottom
            if !screenBlack {
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(MindState.allCases, id: \.self) { state in
                            Circle()
                                .fill(state <= engine.currentState
                                    ? Color.white.opacity(0.3)
                                    : Color.white.opacity(0.06))
                                .frame(width: 4, height: 4)
                        }
                    }
                    .padding(.bottom, 8)
                }
                .allowsHitTesting(false)
            }
        }
        .background(.black)
        .statusBarHidden()
        .onAppear {
            engine.start()
        }
        .onDisappear {
            engine.stop()
            haptics.stop()
        }
        .onChange(of: engine.currentTransition?.id) { _, _ in
            onTransitionChanged()
        }
        .onChange(of: engine.currentState) { _, newState in
            onStateChanged(newState)
        }
    }

    private func onTransitionChanged() {
        guard let transition = engine.currentTransition else {
            withAnimation(.easeOut(duration: 1.0)) {
                instructionOpacity = 0
            }
            return
        }

        // Show instruction
        withAnimation(.easeIn(duration: 0.8)) {
            instructionOpacity = 0.7
        }

        // Play haptic
        haptics.play(transition.hapticPattern)

        // Fade instruction after a while for timed transitions
        if let duration = transition.duration {
            DispatchQueue.main.asyncAfter(deadline: .now() + min(duration * 0.7, 5)) {
                withAnimation(.easeOut(duration: 2.0)) {
                    instructionOpacity = 0.3
                }
            }
        }
    }

    private func onStateChanged(_ state: MindState) {
        withAnimation(.easeInOut(duration: 2.0)) {
            // In silence/open states, screen goes black
            screenBlack = state >= .still

            // Instructions fade in deeper states
            if state >= .still {
                instructionOpacity = 0
            }
        }

        // Stop haptics in open state — complete silence
        if state == .open {
            haptics.stop()
        }
    }
}
