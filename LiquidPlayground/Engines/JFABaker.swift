import Foundation
import Metal
import CoreGraphics
import simd

@MainActor
final class JFABaker {
    private let device: MTLDevice
    private let seedPipeline: MTLComputePipelineState
    private let stepPipeline: MTLComputePipelineState
    private let finalizePipeline: MTLComputePipelineState

    let atlasTexture: MTLTexture
    private var seedTexA: MTLTexture
    private var seedTexB: MTLTexture
    private var signTex: MTLTexture

    private var slotMap: [UUID: Int] = [:]
    private var nextSlot: Int = 0

    init?(device: MTLDevice, library: MTLLibrary) {
        self.device = device
        guard
            let seedFn = library.makeFunction(name: "jfaSeedKernel"),
            let stepFn = library.makeFunction(name: "jfaStepKernel"),
            let finFn = library.makeFunction(name: "jfaFinalizeKernel"),
            let seedPSO = try? device.makeComputePipelineState(function: seedFn),
            let stepPSO = try? device.makeComputePipelineState(function: stepFn),
            let finPSO = try? device.makeComputePipelineState(function: finFn)
        else {
            return nil
        }

        self.seedPipeline = seedPSO
        self.stepPipeline = stepPSO
        self.finalizePipeline = finPSO

        let size = Int(LP_JFA_SIZE)
        let atlasDesc = MTLTextureDescriptor()
        atlasDesc.textureType = .type2DArray
        atlasDesc.pixelFormat = .r16Float
        atlasDesc.width = size
        atlasDesc.height = size
        atlasDesc.arrayLength = Int(LP_MAX_JFA_SLOTS)
        atlasDesc.usage = [.shaderRead, .shaderWrite]
        atlasDesc.storageMode = .private

        let seedDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rg16Float,
            width: size,
            height: size,
            mipmapped: false
        )
        seedDesc.usage = [.shaderRead, .shaderWrite]
        seedDesc.storageMode = .private

        let signDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Snorm,
            width: size,
            height: size,
            mipmapped: false
        )
        signDesc.usage = [.shaderRead, .shaderWrite]
        signDesc.storageMode = .private

        guard
            let atlas = device.makeTexture(descriptor: atlasDesc),
            let texA = device.makeTexture(descriptor: seedDesc),
            let texB = device.makeTexture(descriptor: seedDesc),
            let sTex = device.makeTexture(descriptor: signDesc)
        else {
            return nil
        }

        self.atlasTexture = atlas
        self.seedTexA = texA
        self.seedTexB = texB
        self.signTex = sTex
    }

    func slot(for shape: CustomDrawnShape, commandQueue: MTLCommandQueue) -> Int {
        if let existing = slotMap[shape.id] {
            return existing
        }
        let assigned = nextSlot % Int(LP_MAX_JFA_SLOTS)
        nextSlot += 1
        // Reclaim old UUID if wrapping around
        for (k, v) in slotMap where v == assigned {
            slotMap.removeValue(forKey: k)
        }
        slotMap[shape.id] = assigned
        bake(shape: shape, intoSlot: assigned, commandQueue: commandQueue)
        return assigned
    }

    func bakeAllMissing(shapes: [CustomDrawnShape], commandQueue: MTLCommandQueue) {
        for shape in shapes where slotMap[shape.id] == nil {
            _ = slot(for: shape, commandQueue: commandQueue)
        }
    }

    private func bake(shape: CustomDrawnShape, intoSlot slot: Int, commandQueue: MTLCommandQueue) {
        guard shape.normalizedPoints.count >= 3,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return }

        let pts: [SIMD2<Float>] = Array(shape.normalizedPoints.prefix(Int(LP_MAX_POLY_POINTS))).map {
            SIMD2<Float>(Float($0.x), Float($0.y))
        }
        let size = Int(LP_JFA_SIZE)
        let threadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let threadGroups = MTLSize(
            width: (size + 15) / 16,
            height: (size + 15) / 16,
            depth: 1
        )

        var uniforms = JFAUniforms(
            pointCount: Int32(pts.count),
            textureSize: LP_JFA_SIZE,
            jumpStep: LP_JFA_SIZE / 2,
            slotIndex: Int32(slot)
        )

        // Pass 1: Seed boundary & inside/outside sign
        encoder.setComputePipelineState(seedPipeline)
        pts.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                encoder.setBytes(base, length: raw.count, index: 0)
            }
        }
        encoder.setBytes(&uniforms, length: MemoryLayout<JFAUniforms>.stride, index: 1)
        encoder.setTexture(seedTexA, index: 0)
        encoder.setTexture(signTex, index: 1)
        encoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadsPerGroup)

        // Pass 2: 8 Jump Flooding passes (128, 64, 32, 16, 8, 4, 2, 1)
        var readTex = seedTexA
        var writeTex = seedTexB
        var step = size / 2
        encoder.setComputePipelineState(stepPipeline)
        while step >= 1 {
            uniforms.jumpStep = Int32(step)
            encoder.setBytes(&uniforms, length: MemoryLayout<JFAUniforms>.stride, index: 0)
            encoder.setTexture(readTex, index: 0)
            encoder.setTexture(writeTex, index: 1)
            encoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadsPerGroup)
            swap(&readTex, &writeTex)
            step /= 2
        }

        // Pass 3: Finalize signed distance into R16Float atlas slice
        encoder.setComputePipelineState(finalizePipeline)
        encoder.setBytes(&uniforms, length: MemoryLayout<JFAUniforms>.stride, index: 0)
        encoder.setTexture(readTex, index: 0)
        encoder.setTexture(signTex, index: 1)
        encoder.setTexture(atlasTexture, index: 2)
        encoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadsPerGroup)

        encoder.endEncoding()
        commandBuffer.commit()
    }
}
