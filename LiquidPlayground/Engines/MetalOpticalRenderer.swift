import Foundation
import Metal
import MetalKit
import UIKit
import Observation
import simd

@MainActor
@Observable
final class MetalOpticalRenderer {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let jfaBaker: JFABaker?

    private let patternPipeline: MTLRenderPipelineState
    private let imageFinishPipeline: MTLRenderPipelineState
    private let passthroughPipeline: MTLRenderPipelineState
    private let mercuryPipeline: MTLRenderPipelineState
    private let stainedPipeline: MTLRenderPipelineState

    private var backdropTexture: MTLTexture?
    private var photoSourceTexture: MTLTexture?
    private var uploadedPhotoIdentifier: ObjectIdentifier?
    private var pingTex: MTLTexture?
    private var pongTex: MTLTexture?
    private var texSize: (width: Int, height: Int) = (0, 0)

    private var startTime: CFTimeInterval = CACurrentMediaTime()
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var frozenPatternTime: Float = 0.0

    @ObservationIgnored weak var store: SandboxStore?
    @ObservationIgnored weak var audioEngine: LiquidAudioEngine?
    @ObservationIgnored weak var hapticsEngine: HapticsEngine?
    @ObservationIgnored let motionLightManager = MotionLightManager()
    @ObservationIgnored let interactionDetector = InteractionDetector()

    @ObservationIgnored var activelyDraggedElementID: UUID? = nil
    @ObservationIgnored var activeDragVelocityNorm: Double = 0.0

    init() {
        guard
            let dev = MTLCreateSystemDefaultDevice(),
            let queue = dev.makeCommandQueue(),
            let lib = dev.makeDefaultLibrary()
        else {
            fatalError("Metal is required for LiquidPlayground.")
        }

        self.device = dev
        self.commandQueue = queue
        self.jfaBaker = JFABaker(device: dev, library: lib)

        self.patternPipeline = Self.makePipeline(device: dev, library: lib, vertex: "fullscreenQuadVertex", fragment: "patternBackdropFragment")
        self.imageFinishPipeline = Self.makePipeline(device: dev, library: lib, vertex: "fullscreenQuadVertex", fragment: "imageBackdropFinishFragment")
        self.passthroughPipeline = Self.makePipeline(device: dev, library: lib, vertex: "fullscreenQuadVertex", fragment: "passthroughBlitFragment")
        self.mercuryPipeline = Self.makePipeline(device: dev, library: lib, vertex: "fullscreenQuadVertex", fragment: "mercuryGlassFragment")
        self.stainedPipeline = Self.makePipeline(device: dev, library: lib, vertex: "stainedQuadVertex", fragment: "stainedGlassElementFragment")
    }

    private static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        vertex: String,
        fragment: String
    ) -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: vertex)
        desc.fragmentFunction = library.makeFunction(name: fragment)
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        do {
            return try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            fatalError("Failed to compile Metal pipeline (\(vertex)/\(fragment)): \(error)")
        }
    }

    func handleDrawableResize(_ size: CGSize) {
        ensureOffscreenTextures(width: max(1, Int(size.width)), height: max(1, Int(size.height)))
        store?.isBackdropDirty = true
    }

    func draw(in view: MTKView) {
        renderFrame(in: view)
    }

    private func ensureOffscreenTextures(width: Int, height: Int) {
        guard width > 0, height > 0 else { return }
        if texSize.width == width && texSize.height == height && backdropTexture != nil {
            return
        }
        texSize = (width, height)

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private

        backdropTexture = device.makeTexture(descriptor: desc)
        pingTex = device.makeTexture(descriptor: desc)
        pongTex = device.makeTexture(descriptor: desc)
        store?.isBackdropDirty = true
    }

    private func uploadPhotoIfNeeded(store: SandboxStore) {
        guard store.backdropSource == .photo else { return }
        guard let img = store.activeCroppedImage else { return }
        let objID = ObjectIdentifier(img)
        if !store.isPhotoTextureDirty && uploadedPhotoIdentifier == objID && photoSourceTexture != nil {
            return
        }
        guard let cgImage = img.cgImage else { return }

        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [
            .SRGB: false,
            .origin: MTKTextureLoader.Origin.topLeft
        ]
        if let tex = try? loader.newTexture(cgImage: cgImage, options: options) {
            photoSourceTexture = tex
            uploadedPhotoIdentifier = objID
            store.isPhotoTextureDirty = false
            store.isBackdropDirty = true
        }
    }

    private func renderFrame(in view: MTKView) {
        guard let store else { return }
        let drawableSize = view.drawableSize
        let width = Int(drawableSize.width)
        let height = Int(drawableSize.height)
        guard width > 0, height > 0 else { return }

        ensureOffscreenTextures(width: width, height: height)

        let now = CACurrentMediaTime()
        let dt = now - lastFrameTime
        lastFrameTime = now

        // Step 60fps physics + mode-aware merge/edge-clink interaction detector
        let canvasPts = view.bounds.size.width > 1 ? view.bounds.size : store.canvasSize
        store.stepPhysics(dt: dt, activelyDraggedID: activelyDraggedElementID)
        if let audio = audioEngine, let haptics = hapticsEngine {
            interactionDetector.evaluate(
                store: store,
                canvasSize: canvasPts,
                activelyDraggedID: activelyDraggedElementID,
                dragVelocityNorm: activeDragVelocityNorm,
                audio: audio,
                haptics: haptics
            )
        }

        // Bake any newly added freehand custom shapes via GPU JFA
        if let jfaBaker, !store.customShapes.isEmpty {
            jfaBaker.bakeAllMissing(shapes: store.customShapes, commandQueue: commandQueue)
        }

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let backdropTex = backdropTexture else {
            return
        }

        // 1. Update shared backdropTexture only when animated or marked dirty
        let isAnimatedPattern = store.backdropSource == .pattern
            && store.patternConfig.isAnimated
            && store.patternConfig.isPlaying
        let activeRippleAge = Float(now - store.lastRippleTimestamp)
        let hasActiveRipple = store.backdropSource == .pattern
            && store.patternConfig.touchRippleEnabled
            && activeRippleAge >= 0 && activeRippleAge < 2.5

        if store.backdropSource == .photo {
            uploadPhotoIfNeeded(store: store)
        }

        if isAnimatedPattern || hasActiveRipple || store.isBackdropDirty {
            if isAnimatedPattern {
                frozenPatternTime = Float(now - startTime)
            } else if !store.patternConfig.isAnimated {
                frozenPatternTime = Float(store.patternConfig.scrubPhase * 12.0)
            }
            encodeBackdropPass(
                commandBuffer: commandBuffer,
                target: backdropTex,
                store: store,
                width: width,
                height: height,
                elapsed: frozenPatternTime,
                rippleAge: activeRippleAge
            )
            store.isBackdropDirty = false
        }

        guard let rpd = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else {
            commandBuffer.commit()
            return
        }

        // 2. Dispatch active optical mode
        switch store.opticalMode {
        case .native:
            encodePassthroughBlit(commandBuffer: commandBuffer, source: backdropTex, targetRPD: rpd)
        case .mercury:
            let gpuElements = buildGPUElements(store: store, canvasPts: canvasPts, drawableSize: drawableSize)
            encodeMercuryPass(
                commandBuffer: commandBuffer,
                backdrop: backdropTex,
                targetRPD: rpd,
                store: store,
                elements: gpuElements,
                drawableSize: drawableSize,
                elapsed: Float(now - startTime)
            )
        case .stainedGlass:
            let gpuElements = buildGPUElements(store: store, canvasPts: canvasPts, drawableSize: drawableSize)
            encodeStainedGlassPasses(
                commandBuffer: commandBuffer,
                backdrop: backdropTex,
                targetRPD: rpd,
                store: store,
                elements: gpuElements,
                drawableSize: drawableSize
            )
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Backdrop Pass
    private func encodeBackdropPass(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        store: SandboxStore,
        width: Int,
        height: Int,
        elapsed: Float,
        rippleAge: Float
    ) {
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = target
        rpd.colorAttachments[0].loadAction = .dontCare
        rpd.colorAttachments[0].storeAction = .store

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) else { return }
        encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(width), height: Double(height), znear: 0, zfar: 1))

        if store.backdropSource == .photo, let photoTex = photoSourceTexture {
            var u = ImageFinishUniforms(
                resolution: SIMD2<Float>(Float(width), Float(height)),
                sourceSize: SIMD2<Float>(Float(photoTex.width), Float(photoTex.height)),
                blurAmount: Float(store.photoState.finishing.blur),
                brightness: Float(store.photoState.finishing.brightness),
                contrast: Float(store.photoState.finishing.contrast),
                saturation: Float(store.photoState.finishing.saturation)
            )
            encoder.setRenderPipelineState(imageFinishPipeline)
            encoder.setFragmentTexture(photoTex, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<ImageFinishUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        } else {
            let p = store.patternConfig
            var paletteTuple = (
                SIMD4<Float>(0, 1, 1, 1),
                SIMD4<Float>(1, 0, 1, 1),
                SIMD4<Float>(0, 0, 0, 1),
                SIMD4<Float>(0, 0, 0, 1),
                SIMD4<Float>(0, 0, 0, 1),
                SIMD4<Float>(0, 0, 0, 1)
            )
            let cols = p.palette.prefix(Int(LP_MAX_PALETTE))
            if cols.count > 0 { paletteTuple.0 = cols[0].simd4 }
            if cols.count > 1 { paletteTuple.1 = cols[1].simd4 }
            if cols.count > 2 { paletteTuple.2 = cols[2].simd4 }
            if cols.count > 3 { paletteTuple.3 = cols[3].simd4 }
            if cols.count > 4 { paletteTuple.4 = cols[4].simd4 }
            if cols.count > 5 { paletteTuple.5 = cols[5].simd4 }

            var u = PatternUniforms(
                resolution: SIMD2<Float>(Float(width), Float(height)),
                rippleOrigin: SIMD2<Float>(Float(store.lastRipplePoint.x), Float(store.lastRipplePoint.y)),
                time: elapsed,
                rippleAge: rippleAge,
                tileScale: Float(p.tileScale),
                strokeWidth: Float(p.strokeWidth),
                density: Float(p.density),
                rotationRad: Float(p.rotationDegrees * .pi / 180.0),
                warpAmplitude: Float(p.warpAmplitude),
                warpFrequency: Float(p.warpFrequency),
                cornerSoftness: Float(p.cornerSoftness),
                brightness: Float(p.brightness),
                contrast: Float(p.contrast),
                saturation: Float(p.saturation),
                flowAngleRad: Float(p.flowAngleDegrees * .pi / 180.0),
                speed: Float(p.speed),
                generatorIndex: p.generator.shaderIndex,
                motionStyle: p.motionStyle.shaderIndex,
                symmetryFold: Int32(p.symmetryFold),
                paletteCount: Int32(max(2, cols.count)),
                pureBlackOLED: p.pureBlackOLED ? 1 : 0,
                touchRippleEnabled: p.touchRippleEnabled ? 1 : 0,
                seed: p.seed,
                _pad0: 0,
                palette: paletteTuple
            )
            encoder.setRenderPipelineState(patternPipeline)
            encoder.setFragmentBytes(&u, length: MemoryLayout<PatternUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        encoder.endEncoding()
    }

    // MARK: - Passthrough Blit (Native Mode)
    private func encodePassthroughBlit(
        commandBuffer: MTLCommandBuffer,
        source: MTLTexture,
        targetRPD: MTLRenderPassDescriptor
    ) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: targetRPD) else { return }
        encoder.setRenderPipelineState(passthroughPipeline)
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    // MARK: - Engine B: Metal Colored Mercury Pass
    private func encodeMercuryPass(
        commandBuffer: MTLCommandBuffer,
        backdrop: MTLTexture,
        targetRPD: MTLRenderPassDescriptor,
        store: SandboxStore,
        elements: [OpticalElementGPU],
        drawableSize: CGSize,
        elapsed: Float
    ) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: targetRPD) else { return }
        let m = store.mercuryConfig
        let pxScale = Float(drawableSize.width / max(store.canvasSize.width, 1.0))
        let mergePx = max(Float(m.mergeRadius) * pxScale, 1.0)
        let light = motionLightManager.update(gyroEnabled: m.gyroscopeLighting, manualAngleDegrees: m.manualLightAngleDegrees)

        var u = MercuryUniforms(
            resolution: SIMD2<Float>(Float(drawableSize.width), Float(drawableSize.height)),
            rippleOrigin: SIMD2<Float>(Float(store.lastRipplePoint.x), Float(store.lastRipplePoint.y)),
            lightDir: light,
            mergeAlpha: 1.0 / max(mergePx * 0.45, 0.75),
            swirlBeta: Float(m.colorSwirlSharpness),
            ior: Float(m.indexOfRefraction),
            dispersion: Float(m.chromaticDispersion),
            bevelHeightPx: Float(m.bevelHeight) * pxScale,
            frostAmount: Float(m.glassFrost),
            time: elapsed,
            elementCount: Int32(min(elements.count, Int(LP_MAX_ELEMENTS))),
            _pad0: 0
        )

        encoder.setRenderPipelineState(mercuryPipeline)
        encoder.setFragmentTexture(backdrop, index: 0)
        if let atlas = jfaBaker?.atlasTexture {
            encoder.setFragmentTexture(atlas, index: 1)
        }
        encoder.setFragmentBytes(&u, length: MemoryLayout<MercuryUniforms>.stride, index: 0)

        let safeElements = elements.isEmpty ? [OpticalElementGPU()] : Array(elements.prefix(Int(LP_MAX_ELEMENTS)))
        safeElements.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                encoder.setFragmentBytes(base, length: raw.count, index: 1)
            }
        }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    // MARK: - Engine C: Metal Stained Glass Batch Ping-Pong
    private func encodeStainedGlassPasses(
        commandBuffer: MTLCommandBuffer,
        backdrop: MTLTexture,
        targetRPD: MTLRenderPassDescriptor,
        store: SandboxStore,
        elements: [OpticalElementGPU],
        drawableSize: CGSize
    ) {
        guard let texA = pingTex, let texB = pongTex else {
            encodePassthroughBlit(commandBuffer: commandBuffer, source: backdrop, targetRPD: targetRPD)
            return
        }

        // Seed texA with backdropTexture
        if let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(from: backdrop, to: texA)
            blit.endEncoding()
        }

        if elements.isEmpty {
            encodePassthroughBlit(commandBuffer: commandBuffer, source: texA, targetRPD: targetRPD)
            return
        }

        let s = store.stainedConfig
        let pxScale = Float(drawableSize.width / max(store.canvasSize.width, 1.0))
        let light = motionLightManager.update(gyroEnabled: s.gyroscopeLighting, manualAngleDegrees: s.manualLightAngleDegrees)
        let padPx: Float = max(44.0, Float(s.bevelHeight) * pxScale * 1.6)

        // Partition back-to-front sorted elements into non-overlapping batches
        var batches: [[(OpticalElementGPU, CGRect)]] = []
        var currentBatch: [(OpticalElementGPU, CGRect)] = []

        for el in elements {
            let maxHalf = max(el.halfSizePx.x, el.halfSizePx.y) + padPx
            let bounds = CGRect(
                x: Double(el.centerPx.x - maxHalf),
                y: Double(el.centerPx.y - maxHalf),
                width: Double(maxHalf * 2),
                height: Double(maxHalf * 2)
            ).intersection(CGRect(origin: .zero, size: drawableSize))
            if bounds.isNull || bounds.width < 2 || bounds.height < 2 { continue }

            let overlapsCurrent = currentBatch.contains { $0.1.intersects(bounds) }
            if overlapsCurrent && !currentBatch.isEmpty {
                batches.append(currentBatch)
                currentBatch = [(el, bounds)]
            } else {
                currentBatch.append((el, bounds))
            }
        }
        if !currentBatch.isEmpty {
            batches.append(currentBatch)
        }

        var readTex = texA
        var writeTex = texB

        for batch in batches {
            if let blit = commandBuffer.makeBlitCommandEncoder() {
                blit.copy(from: readTex, to: writeTex)
                blit.endEncoding()
            }

            let rpd = MTLRenderPassDescriptor()
            rpd.colorAttachments[0].texture = writeTex
            rpd.colorAttachments[0].loadAction = .load
            rpd.colorAttachments[0].storeAction = .store

            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) {
                encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: drawableSize.width, height: drawableSize.height, znear: 0, zfar: 1))
                encoder.setRenderPipelineState(stainedPipeline)
                encoder.setFragmentTexture(readTex, index: 0)
                if let atlas = jfaBaker?.atlasTexture {
                    encoder.setFragmentTexture(atlas, index: 1)
                }

                for (el, rect) in batch {
                    var qu = StainedQuadUniforms(
                        resolution: SIMD2<Float>(Float(drawableSize.width), Float(drawableSize.height)),
                        quadOriginPx: SIMD2<Float>(Float(rect.origin.x), Float(rect.origin.y)),
                        quadSizePx: SIMD2<Float>(Float(rect.size.width), Float(rect.size.height)),
                        _pad0: .zero,
                        lightDir: light,
                        opticalDensity: Float(s.opticalDensity),
                        ior: Float(s.indexOfRefraction),
                        dispersion: Float(s.chromaticDispersion),
                        bevelHeightPx: Float(s.bevelHeight) * pxScale,
                        shadowCausticIntensity: Float(s.shadowCausticIntensity),
                        element: el
                    )
                    encoder.setVertexBytes(&qu, length: MemoryLayout<StainedQuadUniforms>.stride, index: 0)
                    encoder.setFragmentBytes(&qu, length: MemoryLayout<StainedQuadUniforms>.stride, index: 0)
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                }
                encoder.endEncoding()
            }

            swap(&readTex, &writeTex)
        }

        encodePassthroughBlit(commandBuffer: commandBuffer, source: readTex, targetRPD: targetRPD)
    }

    // MARK: - Element -> GPU Buffer Mapper (including multi-part Interactive Widgets)
    private func buildGPUElements(
        store: SandboxStore,
        canvasPts: CGSize,
        drawableSize: CGSize
    ) -> [OpticalElementGPU] {
        let scaleX = Float(drawableSize.width / max(canvasPts.width, 1.0))
        let scaleY = Float(drawableSize.height / max(canvasPts.height, 1.0))
        let pxScale = (scaleX + scaleY) * 0.5

        var result: [OpticalElementGPU] = []
        result.reserveCapacity(store.elements.count + 8)

        for el in store.sortedElements {
            let centerPt = el.screenCenter(in: canvasPts)
            let cPx = SIMD2<Float>(Float(centerPt.x) * scaleX, Float(centerPt.y) * scaleY)
            let effW = Float(el.effectiveSize.width) * scaleX
            let effH = Float(el.effectiveSize.height) * scaleY
            let halfSize = SIMD2<Float>(effW * 0.5, effH * 0.5)
            let rotRad = Float(el.rotationDegrees * .pi / 180.0)
            let col = SIMD4<Float>(
                Float(el.tintColor.r),
                Float(el.tintColor.g),
                Float(el.tintColor.b),
                Float(el.tintOpacity)
            )
            let optParams = SIMD4<Float>(
                rotRad,
                Float(el.bevelMultiplier),
                Float(el.opticalDensityMultiplier),
                Float(el.shapeParams.blobWaviness)
            )

            switch el.kind {
            case .shape(let shapeKind):
                var shapeType: Int32 = LP_SHAPE_CIRCLE
                var jfaSlot: Int32 = -1
                switch shapeKind {
                case .circle: shapeType = LP_SHAPE_CIRCLE
                case .capsule: shapeType = LP_SHAPE_CAPSULE
                case .roundedRect: shapeType = LP_SHAPE_ROUNDED_RECT
                case .squircle: shapeType = LP_SHAPE_SQUIRCLE
                case .polygon: shapeType = LP_SHAPE_POLYGON
                case .star: shapeType = LP_SHAPE_STAR
                case .ring: shapeType = LP_SHAPE_RING
                case .heart: shapeType = LP_SHAPE_HEART
                case .organicBlob: shapeType = LP_SHAPE_ORGANIC_BLOB
                case .customDrawn:
                    shapeType = LP_SHAPE_CUSTOM_JFA
                    if let cid = el.shapeParams.customShapeID,
                       let custom = store.customShapes.first(where: { $0.id == cid }),
                       let jfaBaker {
                        jfaSlot = Int32(jfaBaker.slot(for: custom, commandQueue: commandQueue))
                    }
                }

                let minHalf = min(halfSize.x, halfSize.y)
                let sp = SIMD4<Float>(
                    minHalf * Float(el.shapeParams.cornerRadiusRatio),
                    Float(shapeKind == .star ? el.shapeParams.starPoints : el.shapeParams.polygonSides),
                    Float(shapeKind == .ring ? el.shapeParams.ringThicknessRatio : el.shapeParams.starInnerRatio),
                    Float(el.shapeParams.blobLobes)
                )
                result.append(OpticalElementGPU(
                    centerPx: cPx,
                    halfSizePx: halfSize,
                    color: col,
                    shapeParams: sp,
                    opticalParams: optParams,
                    shapeType: shapeType,
                    jfaSlot: jfaSlot,
                    _pad0: 0,
                    _pad1: 0
                ))

            case .badge:
                result.append(OpticalElementGPU(
                    centerPx: cPx,
                    halfSizePx: halfSize,
                    color: col,
                    shapeParams: SIMD4<Float>(halfSize.y, 0, 0, 0),
                    opticalParams: optParams,
                    shapeType: LP_SHAPE_CAPSULE,
                    jfaSlot: -1,
                    _pad0: 0,
                    _pad1: 0
                ))

            case .widget(let widgetKind):
                switch widgetKind {
                case .floatingNavBar:
                    // Outer capsule body
                    result.append(OpticalElementGPU(
                        centerPx: cPx,
                        halfSizePx: halfSize,
                        color: SIMD4<Float>(col.x, col.y, col.z, col.w * 0.65),
                        shapeParams: SIMD4<Float>(halfSize.y, 0, 0, 0),
                        opticalParams: optParams,
                        shapeType: LP_SHAPE_CAPSULE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))
                    // Sliding liquid highlight pill
                    let count = max(3, min(5, el.widgetState.navItemCount))
                    let tabW = effW / Float(count)
                    let localX = (Float(el.widgetState.continuousTabProgress) + 0.5) * tabW - halfSize.x
                    let rx = cos(rotRad) * localX
                    let ry = sin(rotRad) * localX
                    result.append(OpticalElementGPU(
                        centerPx: cPx + SIMD2<Float>(rx, ry),
                        halfSizePx: SIMD2<Float>(tabW * 0.45, halfSize.y * 0.82),
                        color: SIMD4<Float>(min(1, col.x + 0.25), min(1, col.y + 0.25), min(1, col.z + 0.25), min(0.95, col.w + 0.25)),
                        shapeParams: SIMD4<Float>(halfSize.y * 0.82, 0, 0, 0),
                        opticalParams: optParams,
                        shapeType: LP_SHAPE_CAPSULE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))

                case .segmentedScrubber:
                    // Track pill
                    result.append(OpticalElementGPU(
                        centerPx: cPx,
                        halfSizePx: SIMD2<Float>(halfSize.x, halfSize.y * 0.56),
                        color: SIMD4<Float>(col.x, col.y, col.z, col.w * 0.55),
                        shapeParams: SIMD4<Float>(halfSize.y * 0.56, 0, 0, 0),
                        opticalParams: optParams,
                        shapeType: LP_SHAPE_CAPSULE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))
                    // Scrubbing glass thumb
                    let thumbTravel = halfSize.x * 1.48
                    let localX = (Float(el.widgetState.sliderValue) - 0.5) * thumbTravel
                    let rx = cos(rotRad) * localX
                    let ry = sin(rotRad) * localX
                    result.append(OpticalElementGPU(
                        centerPx: cPx + SIMD2<Float>(rx, ry),
                        halfSizePx: SIMD2<Float>(28 * pxScale * Float(el.scale), 22 * pxScale * Float(el.scale)),
                        color: SIMD4<Float>(1.0, 1.0, 1.0, 0.35),
                        shapeParams: SIMD4<Float>(22 * pxScale, 0, 0, 0),
                        opticalParams: optParams,
                        shapeType: LP_SHAPE_CAPSULE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))

                case .expandableFABCluster:
                    // Central FAB sphere
                    result.append(OpticalElementGPU(
                        centerPx: cPx,
                        halfSizePx: halfSize,
                        color: col,
                        shapeParams: .zero,
                        opticalParams: optParams,
                        shapeType: LP_SHAPE_CIRCLE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))
                    let p = Float(el.widgetState.expandProgress)
                    if p > 0.02 {
                        let radius = 78.0 * pxScale * Float(el.scale) * p
                        let satHalf = SIMD2<Float>(halfSize.x * 0.68, halfSize.y * 0.68) * p
                        for sIdx in 0..<4 {
                            let angle = rotRad + Float(sIdx) * (.pi * 0.5) - .pi * 0.25
                            let offset = SIMD2<Float>(cos(angle) * radius, sin(angle) * radius)
                            result.append(OpticalElementGPU(
                                centerPx: cPx + offset,
                                halfSizePx: satHalf,
                                color: col,
                                shapeParams: .zero,
                                opticalParams: optParams,
                                shapeType: LP_SHAPE_CIRCLE,
                                jfaSlot: -1,
                                _pad0: 0,
                                _pad1: 0
                            ))
                        }
                    }

                case .magnifierLoupe:
                    result.append(OpticalElementGPU(
                        centerPx: cPx,
                        halfSizePx: halfSize,
                        color: SIMD4<Float>(0.96, 0.99, 1.0, 0.08),
                        shapeParams: .zero,
                        opticalParams: SIMD4<Float>(rotRad, 1.45, 0.12, 0),
                        shapeType: LP_SHAPE_CIRCLE,
                        jfaSlot: -1,
                        _pad0: 0,
                        _pad1: 0
                    ))

                case .buttonTrio:
                    let pillW = (effW / 3.0) * 0.88
                    let spacing = effW / 3.0
                    for bIdx in 0..<3 {
                        let localX = (Float(bIdx) - 1.0) * spacing
                        let offset = SIMD2<Float>(cos(rotRad) * localX, sin(rotRad) * localX)
                        let isActive = el.widgetState.activeButtonIndex == bIdx
                        result.append(OpticalElementGPU(
                            centerPx: cPx + offset,
                            halfSizePx: SIMD2<Float>(pillW * 0.5, halfSize.y * 0.86),
                            color: isActive ? SIMD4<Float>(col.x, col.y, col.z, min(0.95, col.w + 0.35)) : col,
                            shapeParams: SIMD4<Float>(halfSize.y * 0.86, 0, 0, 0),
                            opticalParams: optParams,
                            shapeType: LP_SHAPE_CAPSULE,
                            jfaSlot: -1,
                            _pad0: 0,
                            _pad1: 0
                        ))
                    }
                }
            }
        }
        return result
    }
}
