import MetalKit
import simd

struct MembraneUniforms {
    var time: Float
    var dustLevel: Float
    var resolution: SIMD2<Float>
    var dampingFactor: Float
    var waveSpeed: Float
    var lensType: Int32
    var touchCount: Int32
    var touchPoints: (SIMD2<Float>, SIMD2<Float>, SIMD2<Float>, SIMD2<Float>, SIMD2<Float>)
    var touchEnergies: (Float, Float, Float, Float, Float)
    var colorMode: Int32
}

final class MembraneRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let state: MembraneState

    // Render pipelines
    private var wavePipeline: MTLRenderPipelineState!
    private var landscapePipeline: MTLRenderPipelineState!

    // Compute pipeline
    private var computePipeline: MTLComputePipelineState!

    // Wave simulation textures (ping-pong)
    private var waveTextures: [MTLTexture] = []
    private var currentTextureIndex = 0

    private var startTime: CFTimeInterval = CACurrentMediaTime()

    init(device: MTLDevice, state: MembraneState) {
        self.device = device
        self.commandQueue = device.makeCommandQueue()!
        self.state = state
        super.init()

        setupPipelines()
        setupWaveTextures()
    }

    private func setupPipelines() {
        guard let library = device.makeDefaultLibrary() else {
            fatalError("Failed to create Metal library")
        }

        let vertexFunc = library.makeFunction(name: "membrane_vertex")!

        // Wave lens pipeline
        let waveDesc = MTLRenderPipelineDescriptor()
        waveDesc.vertexFunction = vertexFunc
        waveDesc.fragmentFunction = library.makeFunction(name: "membrane_fragment_wave")
        waveDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        wavePipeline = try! device.makeRenderPipelineState(descriptor: waveDesc)

        // Landscape lens pipeline
        let landscapeDesc = MTLRenderPipelineDescriptor()
        landscapeDesc.vertexFunction = vertexFunc
        landscapeDesc.fragmentFunction = library.makeFunction(name: "membrane_fragment_landscape")
        landscapeDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        landscapePipeline = try! device.makeRenderPipelineState(descriptor: landscapeDesc)

        // Compute pipeline for wave equation
        let computeFunc = library.makeFunction(name: "wave_update")!
        computePipeline = try! device.makeComputePipelineState(function: computeFunc)
    }

    private func setupWaveTextures() {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r32Float,
            width: state.gridWidth,
            height: state.gridHeight,
            mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private

        // Three textures: current, previous, next
        for _ in 0..<3 {
            waveTextures.append(device.makeTexture(descriptor: desc)!)
        }
    }

    private func buildUniforms(viewSize: CGSize) -> MembraneUniforms {
        let elapsed = Float(CACurrentMediaTime() - startTime)

        var tp: (SIMD2<Float>, SIMD2<Float>, SIMD2<Float>, SIMD2<Float>, SIMD2<Float>) =
            (.zero, .zero, .zero, .zero, .zero)
        var te: (Float, Float, Float, Float, Float) = (0, 0, 0, 0, 0)

        let touches = Array(state.activeTouches.prefix(5))
        if touches.count > 0 { tp.0 = touches[0].position; te.0 = touches[0].energy }
        if touches.count > 1 { tp.1 = touches[1].position; te.1 = touches[1].energy }
        if touches.count > 2 { tp.2 = touches[2].position; te.2 = touches[2].energy }
        if touches.count > 3 { tp.3 = touches[3].position; te.3 = touches[3].energy }
        if touches.count > 4 { tp.4 = touches[4].position; te.4 = touches[4].energy }

        return MembraneUniforms(
            time: elapsed,
            dustLevel: state.dustLevel,
            resolution: SIMD2<Float>(Float(viewSize.width), Float(viewSize.height)),
            dampingFactor: state.dampingFactor,
            waveSpeed: state.waveSpeed,
            lensType: Int32(state.lensType),
            touchCount: Int32(touches.count),
            touchPoints: tp,
            touchEnergies: te,
            colorMode: Int32(state.colorMode)
        )
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        let viewSize = view.drawableSize
        var uniforms = buildUniforms(viewSize: viewSize)
        state.time = uniforms.time

        // --- Compute pass: wave equation update ---
        let curr = waveTextures[currentTextureIndex]
        let prev = waveTextures[(currentTextureIndex + 2) % 3]
        let next = waveTextures[(currentTextureIndex + 1) % 3]

        if let computeEncoder = commandBuffer.makeComputeCommandEncoder() {
            computeEncoder.setComputePipelineState(computePipeline)
            computeEncoder.setTexture(curr, index: 0)
            computeEncoder.setTexture(prev, index: 1)
            computeEncoder.setTexture(next, index: 2)
            computeEncoder.setBytes(&uniforms, length: MemoryLayout<MembraneUniforms>.size, index: 0)

            let w = computePipeline.threadExecutionWidth
            let h = computePipeline.maxTotalThreadsPerThreadgroup / w
            let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
            let threadgroupCount = MTLSize(
                width: (state.gridWidth + w - 1) / w,
                height: (state.gridHeight + h - 1) / h,
                depth: 1
            )
            computeEncoder.dispatchThreadgroups(threadgroupCount, threadsPerThreadgroup: threadsPerGroup)
            computeEncoder.endEncoding()
        }

        currentTextureIndex = (currentTextureIndex + 1) % 3

        // --- Render pass ---
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

        if let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) {
            let pipeline = state.lensType == 0 ? wavePipeline! : landscapePipeline!
            renderEncoder.setRenderPipelineState(pipeline)
            renderEncoder.setFragmentTexture(waveTextures[currentTextureIndex], index: 0)
            renderEncoder.setFragmentBytes(&uniforms, length: MemoryLayout<MembraneUniforms>.size, index: 0)
            renderEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            renderEncoder.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
