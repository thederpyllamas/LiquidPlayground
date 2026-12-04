# LiquidPlayground

An interactive **iOS 26.0+ SwiftUI + Metal Liquid Glass & Optical Sandbox** featuring a **3-way live-switchable rendering engine** (**Native iOS Liquid Glass**, **Metal Colored Mercury**, and **Metal Stained Glass**), 11 procedural geometric Metal pattern generators, a non-destructive full-screen image cropper, full Portrait & Landscape adaptive UI, a lock-free real-time procedural waveform synthesizer, and a mode-aware `CoreHaptics` engine.

---

## Features

### 1. Decoupled Scene State & 3-Way Live Optical Switcher
All scene geometry is stored in `SandboxStore` using resolution-independent normalized coordinates `(0...1)` so switching between **Native**, **Mercury**, and **Stained Glass** happens in a single frame with zero loss of position, scale, rotation, Z-order, colors, or animation phase.

### 2. Shared Zero-Readback Backdrop Pipeline
`MetalOpticalRenderer` maintains a single offscreen `MTLTexture` (`backdropTexture`, `bgra8Unorm`):
- **Native Mode:** `MTKView` blits `backdropTexture` directly behind SwiftUI's `GlassEffectContainer` (pausing redraws automatically when using a Still Pattern or Photo backdrop).
- **Mercury & Stained Glass Modes:** Fragment shaders sample `backdropTexture` directly in the same `MTLCommandBuffer` with zero CPU-GPU readback.

### 3. Interactive Elements & Fidget Widgets
- **Geometric & Custom Shapes:** Circle, Capsule, Rounded Rectangle, Squircle, Regular Polygon (`3–12` sides), Star (`3–16` points + inner ratio), Ring/Donut, Heart, Organic Blob, and a **Freehand Custom Shape Drawer** (smoothed with closed Catmull-Rom splines and baked on the GPU via Jump Flooding).
- **Glass Typography & SF Symbol Badges:** Customizable text/symbol pills.
- **Interactive UI Fidget Widgets:**
  - **Floating Nav Bar** (`3–5` items with smooth sliding liquid highlight lens & detents)
  - **Glass Segmented Scrubber** (scrubbable pill slider + segmented selector)
  - **Expandable Morphing FAB Cluster** (`glassEffectID` + `.matchedGeometry` in Native mode; smooth SDF radial extrusion in Metal modes)
  - **Magnifier Loupe Lens** (clear high-IOR optical inspection lens)
  - **Glass Button Trio** (`.buttonStyle(.glass)` and `.buttonStyle(.glassProminent)`)
- **Scene & Physics Tools:** Drag with inertia, pinch-to-scale, two-finger rotate (`15°` snap ticks), Playground Motion (`Gentle Drift`, `Orbital Swirl`, `Wall Bounce`), 40-step Undo/Redo, 5 curated presets (*Nav Bar Fidget*, *Colored Mercury Swirl*, *Stained Glass Prism Stack*, *Refraction Lab*, *Morphing Dock*), JSON persistence in `Application Support`, and edge-to-edge **Zen Mode** (triple-tap background to toggle).

### 4. Procedural Pattern Studio & Custom Photo Cropper
- **11 Metal Pattern Generators (`PatternShaders.metal`):** Refraction Grid, Micro-Dot Matrix, Wave Stripes, Concentric Ripples, Hexagonal Honeycomb, Isometric Cubes, Truchet Maze, Voronoi Mosaic, Spirograph Mandala, Moiré Sunburst, and Multi-Point Mesh Gradient.
- **Pattern Controls:** Animated vs. Still mode with phase scrubbing, 2–6 stop palette editor, Pure Black (`#000000`) OLED toggle, 5 animation styles (*Scroll*, *Orbit*, *Breathe*, *Rotate*, *Hue Cycle*), and touch-reactive canvas ripples.
- **Photo Picker & Full-Screen Cropper:** Import via `PhotosPicker` or Files (`.png`, `.jpeg`, `.heic`), crop separately for Portrait and Landscape masks with clamped pan (no black borders), `1x–6x` zoom, `90°` + `-45°...+45°` straighten, H/V flip, rule-of-thirds overlay, non-destructive transform persistence, and live Blur / Brightness / Contrast / Saturation finishing sliders.

### 5. Lock-Free Audio Synthesizer & CoreHaptics
- **`AVAudioEngine` + Pure C11 Atomics (`AudioDSPRender.c`):** Zero allocations, zero locks, and zero Swift/Obj-C runtime calls inside the `AVAudioSourceNode` render thread. Supports 8 waveforms (*Pure Sine*, *Soft Triangle*, *Rich Sawtooth*, *Hollow Square*, *Variable Pulse*, *Crystal FM Bell*, *Warm Pluck*, *Liquid Whoosh*), resonant 2-pole SVF filtering, 7 musical quantization scales + Continuous Theremin, portamento glide, `AVAudioUnitDelay` + `AVAudioUnitReverb`, `.ambient` background music mixing, and a 16-voice lock-free SPSC ring buffer for tap pings, Mercury merge bloops, and Stained Glass edge clinks.
- **`CoreHaptics` (`HapticsEngine.swift`):** Continuous wet-glass drag texture via `CHHapticAdvancedPatternPlayer`, rotation snap ticks, Mercury merge pulses, and Stained Glass crystal edge-crossing clicks with automatic foreground/reset recovery.

---

## How the 3 Shader & Rendering Modes Work

```text
                       ┌──────────────────────┐
                       │   backdropTexture    │
                       │ (Pattern / Photo GPU)│
                       └──────────┬───────────┘
           ┌──────────────────────┼──────────────────────┐
           ▼                      ▼                      ▼
┌─────────────────────┐┌─────────────────────┐┌─────────────────────┐
│  Engine A: Native   ││  Engine B: Mercury  ││ Engine C: Stained   │
│ GlassEffectContainer││ Single-Pass N-Body  ││ Batch Ping-Pong     │
│ + .glassEffect()    ││ Log-Sum-Exp + Snell ││ + Beer-Lambert      │
└─────────────────────┘└─────────────────────┘└─────────────────────┘
```

### Engine A: Native iOS Liquid Glass (`NativeGlassStageView.swift`)
Uses Apple's official iOS 26+/27 SwiftUI Liquid Glass APIs directly over the blitted `backdropTexture`:
- Elements share a `GlassEffectContainer(spacing:)` so dragging shapes near each other triggers native boundary coalescence (with optional per-element `separateLayerPlane` containers when non-merging stacking is desired).
- Each element applies `.frame(...)` before `.glassEffect(variant, in: shape)` supporting `.regular`, `.clear`, `.identity`, `.tint(...)`, and `.interactive()`, plus `.glassEffectUnion(id:namespace:)` for resting welded slabs and `.glassEffectID` + `.glassEffectTransition` (`.matchedGeometry`, `.materialize`, `.identity`).
- **Backlit Gel Color-Mixing:** Keeps the `.glassEffect` itself untinted so native merging remains unbroken while placing a `.blur(...)` colored glow orb behind each shape using `.blendMode(.screen)`, causing native glass to refract and mix overlapping colors organically.

### Engine B: Metal Colored Mercury (`MercuryGlass.metal` + `JFA.metal`)
A single-pass full-screen fragment shader evaluating all active elements (`LP_MAX_ELEMENTS = 48`) as one continuous liquid field:
1. **Analytic & JFA-Baked SDFs (`OpticalCommon.h`):** Evaluates exact analytic signed distances $d_i(p)$ for primitives and samples a pre-baked `256 × 256` `R16Float` `type2DArray` SDF atlas for freehand shapes (generated in `< 2 ms` on creation by 8-step GPU Jump Flooding in `JFA.metal`).
2. **Shifted Log-Sum-Exp Smooth Minimum:** Prevents overflow/underflow and ensures order-independent liquid merging regardless of Z-index:
   $$m(p) = \min_{i=1..N} d_i(p), \qquad D(p) = m(p) - \frac{1}{\alpha}\ln\!\left(\sum_{i=1}^{N} e^{-\alpha (d_i(p) - m(p))}\right)$$
   where $\alpha$ is inversely mapped from the Merge Radius slider.
3. **Softmax Pigment Swirl Mixing:** Computes smooth color weights across liquid necks so colliding droplets blend continuously:
   $$w_i(p) = \frac{e^{-\beta (d_i(p) - m(p))}}{\sum_{j=1}^{N} e^{-\beta (d_j(p) - m(p))}}, \qquad C_{\text{mix}}(p) = \sum_{i=1}^{N} w_i(p)\, C_i$$
4. **2.5D Dome Normals, Chromatic Dispersion & Specular:** Computes $\nabla D(p)$ via 4-point central differences, maps bevel depth to a curved quarter-ellipse dome normal $\vec{N}$, bends rays with Snell's Law (`refract(-V, N, 1.0 / ior)`), samples `backdropTexture` at offset R/G/B UVs (edge-clamped to `[0.001, 0.999]`), optionally applies a 5-tap frost blur, and finishes with Schlick Fresnel + CoreMotion gyroscope specular highlights.

### Engine C: Metal Stained Glass (`StainedGlass.metal`)
A multi-pass optical stack where each element is an independent rigid glass pane at its own Z-elevation:
1. **Non-Overlapping Batch Ping-Pong:** Seeds `pingTex` with `backdropTexture`, sorts elements back-to-front by `zIndex`, and partitions them into mutually non-overlapping bounding-box batches. Each batch copies `readTex -> writeTex` and renders tight expanded bounding quads sampling `readTex`, swapping textures between batches. Non-overlapping layouts collapse to 1 pass while stacked panes genuinely magnify, bend, and split the borders and highlights of lower panes.
2. **Physical Beer-Lambert Subtractive Absorption:** Models colored glass transmission exponentially by local dome thickness $d_{\text{glass}}(p)$:
   $$I_{\text{out}}(\lambda) = I_{\text{in}}(\lambda) \cdot \exp\!\left(-\sigma(\lambda) \cdot d_{\text{glass}}(p)\right)$$
   producing deep jewel-toned optical mixing (e.g., red + blue yielding rich amethyst) with crisp white top-surface specular glints.
3. **Elevation Shadows & Tinted Caustics:** Just outside each pane's edge ($D(p) \ge 0$), an offset shadow SDF darkens the layer beneath while projecting a subtle tinted caustic halo.

---

## Project Structure

```text
LiquidPlayground/
├── App/          # LiquidPlaygroundApp.swift, Info.plist
├── Models/       # OpticalMode, GlassElement, PatternConfig, AudioHapticsConfig, SandboxScene, PresetScenes
├── State/        # SandboxStore.swift (@Observable normalized coordinate state & physics loop)
├── Shaders/      # ShaderTypes.h, OpticalCommon.h, PatternShaders.metal, JFA.metal, MercuryGlass.metal, StainedGlass.metal
├── Engines/      # MetalOpticalRenderer, JFABaker, MotionLightManager, LiquidAudioEngine + AudioDSPRender.c, HapticsEngine, InteractionDetector, PersistenceManager
└── Views/
    ├── Sandbox/      # SandboxStageView, NativeGlassStageView, MetalGlassStageView, WidgetViews, FreehandShapeDrawerView, ZenModeOverlay
    ├── Backgrounds/  # BackgroundStudioSheet, PatternStudioView, ImageBackgroundPickerView, FullScreenCropperView
    └── Controls/     # AdaptiveChromeView, PortraitChromeView, LandscapeChromeView, AddElementSheet, OpticalInspectorView, ElementInspectorPopover, AudioHapticsStudioSheet, SceneManagerSheet
```

---

## Building & Sideloading

- **Requirements:** iOS 26.0+ device or Xcode 26 / Xcode 27 on macOS.
- **Local Build:** Open `LiquidPlayground.xcodeproj` in Xcode (or regenerate via `xcodegen generate` from `project.yml`).
- **GitHub Actions Unsigned IPA:** Trigger **Build LiquidPlayground Unsigned IPA** manually from the repository's **Actions** tab to build an unsigned `arm64` `.ipa` (`LiquidPlayground-Release-unsigned.ipa`) on `macos-26` (using the latest installed Xcode `27.x` or `26.x`) ready for sideloading via AltStore, SideStore, Sideloadly, or TrollStore.
