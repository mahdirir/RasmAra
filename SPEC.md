# SPEC.md - RasmAra detailed specification

Companion to GOAL.md, ROADMAP.md, API.md. This is the contract; implementation follows it.

## 0. Reuse inventory

| Need | Source | Notes |
|---|---|---|
| Vec2/3/4 | vlib/math.vec (generic) | alias/expose; don't reinvent |
| Mat4 | vlib/gg/m4 (adapt) | add Quat + transforms |
| Camera3D, Mesh3D, Material3D, Model3D, Light3D | gg-3d/vlib/gg | port, not rewrite |
| scene.Node, scene.App/System | gg-3d/vlib/gg/scene | port; upgrade transforms to matrices |
| Mesh generators (cube/plane/sphere/cylinder) | gg-3d | port |
| Text shaping/raster/layout | harfara | adapter in rasmara.text; pin version |
| Image loading | vlib/image + vlib/stbi | reuse |
| Legacy fonts | vlib/fontstash | fallback path |
| Vulkan bindings + device/buffer patterns | vsl/vulkan | extend for graphics in P6 |
| C interop patterns | v-browser-gfx, vsl | reference |
| Windowing (P1) | sokol (bundled) | replace gradually |
| Audio (P5) | miniaudio (to be bundled) | single-header |
| Model loading (P3) | cgltf (to be bundled) | glTF 2.0 |
| Shaders | Slang (`slangc`, optional external tool) | primary; RS lowers to it; text lowering needs no tool |

## 1. Module layout and dependency direction

Modules (one directory = one submodule, V convention `module <shortname>`):

rasmara, rasmara.maths, rasmara.core, rasmara.backend, rasmara.window, rasmara.input,
rasmara.draw2d, rasmara.text, rasmara.mesh, rasmara.material, rasmara.scene,
rasmara.asset, rasmara.audio, rasmara.ui, rasmara.debug, rasmara.shader.

Dependency direction (no cycles):
core <- maths <- backend <- {window, input, draw2d, ...}
scene <- {mesh, material}; text <- harfara.

    RasmAra application / graphics / game library
                    |
                    v
          RasmAra shader integration (`rasmara.shader`:
          file caching, hot reload; pipeline artifact
          selection is a future integration responsibility)
                    |
                    v
            Reusable RasmShader compiler (same module, no device)
                    |
                    v
       Slang / WGSL emitters -> external tools (slangc, shdc)

`rasmara.shader` is the exception to the "rendering modules depend on the
compiler" rule: its non-test sources import only V stdlib modules (`os`,
`json2`, `time`). They import no `rasmara.*` module at all, so the compiler can
be copied or installed independently of the graphics runtime.
`tools/verify_independent_consumer.v` enforces that property: it builds an
unchanged consumer against a copy containing ONLY `shader/*.v` (non-test).
RasmAra-specific integration stays in the same module as thin adapters
(`ShaderCache` and, when implemented, shader asset/pipeline selection), never
inside the frontend.

Backend sub-backends (sokol/wgpu/vulkan/metal/dx12) are files inside rasmara.backend,
not nested modules, to follow V's one-level convention. No module is split
without a concrete reuse, testability, dependency-isolation or ownership win.

## 2. Level B - mid-level API

### 2.1 Handles (generation-checked, no use-after-free)

    pub struct Buffer       { pub: id u64 }
    pub struct Texture      { pub: id u64 }
    pub struct Sampler      { pub: id u64 }
    pub struct ShaderModule { pub: id u64 }
    pub struct Pipeline     { pub: id u64 }
    pub struct RenderPass    { pub: id u64 }
    pub struct Fence        { pub: id u64 }
    pub struct Semaphore    { pub: id u64 }

Stale handle -> validation error, not crash.

### 2.2 Device

    pub enum BackendKind { auto, sokol, wgpu, vulkan, metal, dx12 }

    pub struct DeviceConfig {
    pub:
        backend       BackendKind = .auto
        validation    bool        = true
        debug_markers bool        = true
        max_frames_in_flight int = 2
    }

    pub fn new_device(cfg DeviceConfig) !Device
    pub fn (d &Device) create_swapchain(surface Surface, cfg SwapchainConfig) !Swapchain
    pub fn (d &Device) create_buffer(desc BufferDesc) !Buffer
    pub fn (d &Device) create_texture(desc TextureDesc) !Texture
    pub fn (d &Device) create_sampler(desc SamplerDesc) !Sampler
    pub fn (d &Device) create_shader_module(src ShaderSource) !ShaderModule
    pub fn (d &Device) create_render_pipeline(desc RenderPipelineDesc) !Pipeline
    pub fn (d &Device) create_compute_pipeline(desc ComputePipelineDesc) !Pipeline
    pub fn (d &Device) begin_command_buffer() CommandBuffer
    pub fn (d &Device) create_fence() Fence
    pub fn (d &Device) create_semaphore() Semaphore
    pub fn (d &Device) create_timeline_semaphore() TimelineSemaphore
    pub fn (d &Device) wait_idle()
    pub fn (d &Device) release()

Desc structs have sensible defaults (V struct defaults). ShaderSource = {path, source, lang}
where lang = .rasm | .slang | .wgsl | .glsl.

### 2.3 Bindless (default model)

    pub fn (d &Device) bindless_heap() BindlessHeap
    pub fn (h BindlessHeap) register_texture(t Texture) u32
    pub fn (h BindlessHeap) register_buffer(b Buffer) u32
    pub fn (h BindlessHeap) unregister(index u32)

Pipelines take bindless indices, not descriptor sets.

### 2.4 Command buffer

    pub fn (cb CommandBuffer) begin_render_pass(desc RenderPassDesc)
    pub fn (cb CommandBuffer) set_pipeline(p Pipeline)
    pub fn (cb CommandBuffer) set_vertex_buffer(slot int, b Buffer, offset u64)
    pub fn (cb CommandBuffer) set_index_buffer(b Buffer, format IndexFormat)
    pub fn (cb CommandBuffer) set_push_constants(data []u8, stages ShaderStageFlags)
    pub fn (cb CommandBuffer) draw(vertex_count int, instance_count int,
        first_vertex int, first_instance int)
    pub fn (cb CommandBuffer) draw_indexed(index_count int, instance_count int,
        first_index int, vertex_offset int, first_instance int)
    pub fn (cb CommandBuffer) draw_indirect(buf Buffer, offset u64, draw_count int, stride int)
    pub fn (cb CommandBuffer) dispatch(x int, y int, z int)
    pub fn (cb CommandBuffer) dispatch_indirect(buf Buffer, offset u64)
    pub fn (cb CommandBuffer) copy_buffer(src Buffer, dst Buffer, regions []BufferCopyRegion)
    pub fn (cb CommandBuffer) copy_texture(src Texture, dst Texture, regions []TextureCopyRegion)
    pub fn (cb CommandBuffer) blit_texture(src Texture, dst Texture, filter Filter)
    pub fn (cb CommandBuffer) end_render_pass()
    pub fn (cb CommandBuffer) begin_compute_pass()
    pub fn (cb CommandBuffer) end_compute_pass()
    pub fn (cb CommandBuffer) end()
    pub fn (d &Device) submit(cb CommandBuffer, wait []Semaphore, signal []Semaphore, fence ?Fence)

### 2.5 Sync

    pub struct TimelineSemaphore { ... }
    pub fn (s TimelineSemaphore) signal(value u64)
    pub fn (s TimelineSemaphore) wait(value u64)
    pub fn (s TimelineSemaphore) value() u64
    // Fence: wait(), reset(), status()

Barriers hidden behind render graph; manual barrier escape hatch exists
(cb.pipeline_barrier(...)) for advanced users.

### 2.6 Render graph

    pub fn new_render_graph() RenderGraph
    pub fn (g &mut RenderGraph) create_texture(name string, desc TextureDesc) ResourceHandle
    pub fn (g &mut RenderGraph) create_buffer(name string, desc BufferDesc) ResourceHandle
    pub fn (g &mut RenderGraph) import_texture(name string, t Texture) ResourceHandle
    pub fn (g &mut RenderGraph) add_pass(name string, setup fn (mut PassBuilder),
        execute fn (ctx PassContext))
    pub fn (g &RenderGraph) execute(device &Device, cmd &mut CommandBuffer)
    pub fn (g &mut RenderGraph) reset()

    pub fn (pb &mut PassBuilder) read(r ResourceHandle)
    pub fn (pb &mut PassBuilder) write(r ResourceHandle)
    pub fn (pb &mut PassBuilder) set_color_target(r ResourceHandle, load LoadOp, store StoreOp)
    pub fn (pb &mut PassBuilder) set_depth_target(r ResourceHandle, load LoadOp, store StoreOp)
    pub fn (pb &mut PassBuilder) set_render_area(w int, h int)

    pub fn (pc PassContext) texture(name string) Texture
    pub fn (pc PassContext) buffer(name string) Buffer

Library computes execution order (topological), barriers (layout transitions,
memory), memory aliasing of transient resources, async compute overlap where safe.

### 2.7 Memory

    pub fn new_allocator(device &Device, cfg AllocatorConfig) Allocator
    pub fn (p &mut TransientPool) alloc_buffer(desc BufferDesc) !Buffer
    pub fn (p &mut TransientPool) alloc_texture(desc TextureDesc) !Texture
    pub fn (p &mut TransientPool) reset()

Allocator = TLSF/buddy over device memory; TransientPool = per-frame scratch.

### 2.8 Validation & debug

- Compile-time flag -d rasmara_validation (on by default in debug builds).
- Lifetime tracking: freed resource -> stale handle -> validation error with source location.
- Sync validation: missing barrier / wrong layout -> error.
- GPU markers: device.push_marker(name), device.pop_marker().
- Shader printf + debug names for resources/pipelines.
- RenderDoc-friendly: named passes, resource names, marker regions.

## 3. Level C - high-level API

### 3.1 Window & input

    pub struct WindowConfig { title, width, height, resizable, vsync, hdr }
    pub fn new_window(cfg WindowConfig) !Window
    pub fn (w &Window) poll_events() []Event
    pub fn (w &Window) should_close() bool
    pub fn (w &Window) size() (int, int)
    pub fn (w &Window) framebuffer_size() (int, int)
    pub fn (w &Window) set_title(s string)
    pub fn (w &Window) request_close()

    pub struct InputState { ... }
    pub fn (i &InputState) key_down(k Key) bool
    pub fn (i &InputState) key_pressed(k Key) bool
    pub fn (i &InputState) mouse_pos() (f32, f32)
    pub fn (i &InputState) mouse_button_down(b MouseButton) bool
    pub fn (i &InputState) scroll_delta() (f32, f32)

Events: EventKey, EventMouse, EventResize, EventClose, EventDrop, EventFocus.

### 3.2 2D immediate draw

    pub fn (d &Draw2D) begin(surface SwapchainImage)
    pub fn (d &Draw2D) end()
    pub fn (d &Draw2D) clear(color Color)
    pub fn (d &Draw2D) rect(x, y, w, h f32, color Color)
    pub fn (d &Draw2D) rect_lines(x, y, w, h f32, thickness f32, color Color)
    pub fn (d &Draw2D) circle(cx, cy, r f32, color Color)
    pub fn (d &Draw2D) line(x1, y1, x2, y2 f32, thickness f32, color Color)
    pub fn (d &Draw2D) triangle(x1,y1, x2,y2, x3,y3 f32, color Color)
    pub fn (d &Draw2D) texture(t Texture, x, y, w, h f32, src_rect ?Rect, tint Color)
    pub fn (d &Draw2D) text(s string, x, y f32, size f32, color Color)
    pub fn (d &Draw2D) push_transform(m math.Mat4)
    pub fn (d &Draw2D) pop_transform()
    pub fn (d &Draw2D) push_scissor(r Rect)
    pub fn (d &Draw2D) pop_scissor()
    pub fn (d &Draw2D) push_blend(mode BlendMode)
    pub fn (d &Draw2D) pop_blend()

### 3.3 Scene (port of gg-3d, upgraded)

    pub struct Camera3D { position, target, up, fovy, near, far, ... }
    pub fn default_camera3d() Camera3D
    pub fn (mut c Camera3D) orbit(yaw, pitch, distance f32)
    pub fn (mut c Camera3D) fly(fwd, side, rise, yaw_delta, pitch_delta f32)
    pub fn (c Camera3D) view_matrix() Mat4
    pub fn (c Camera3D) proj_matrix(aspect f32) Mat4

    pub struct Mesh { vertices, normals, uvs, indices, gpu Buffer, ... }
    pub fn gen_mesh_cube(size Vec3) Mesh
    pub fn gen_mesh_plane(width, depth f32, segments int) Mesh
    pub fn gen_mesh_sphere(radius f32, rings, slices int) Mesh
    pub fn gen_mesh_cylinder(start, end Vec3, radius f32, slices int) Mesh

    pub struct Material { albedo, albedo_tex, normal_tex, roughness, metallic, emissive, shader }
    pub struct Light { direction, color, intensity }
    pub struct Model { mesh &Mesh; material Material; transform Transform }

    pub struct Node { name, position, rotation, scale, visible, children }
    pub fn new_node(name string) &Node
    pub fn (mut n Node) add(mut child &Node)
    pub fn (n &Node) world_transform() Mat4
    pub fn (n &Node) traverse(visit fn (&Node))

    pub struct Scene { root &Node; camera Camera3D; lights []Light; models []Model }
    pub fn new_scene() Scene
    pub fn (s &mut Scene) add_model(m Model) &Node
    pub fn (s &Scene) render(pass RenderPass, renderer &Renderer)

### 3.4 Renderer

    pub fn new_renderer(device &Device, cfg RendererConfig) !Renderer
    pub fn (r &Renderer) render_scene(scene &Scene, camera &Camera3D, target RenderTarget)
    pub fn (r &Renderer) set_shadow_quality(q ShadowQuality)

Forward renderer in P3; deferred + RT in P6.

### 3.5 Assets

    pub fn load_image(path string) !Image
    pub fn load_texture(device &Device, path string) !Texture
    pub fn load_mesh(path string) !Mesh          // glTF 2.0 via cgltf
    pub fn load_font(path string) !harfara.font.Font
    pub fn load_shader(path string) !ShaderModule

### 3.6 Text (harfara integration)

    pub fn new_text_renderer(device &Device, cfg TextRendererConfig) !TextRenderer
    pub fn (tr &mut TextRenderer) draw(text string, x, y f32, size f32, color Color,
        opts TextDrawOpts)
    pub fn (tr &mut TextRenderer) measure(text string, size f32) (f32, f32)
    pub fn (tr &mut TextRenderer) shape_paragraph(text string, size f32, max_width f32) []ShapedLine

Internally: harfara.shape for shaping, harfara.layout for line breaking/wrapping,
harfara.raster for glyph bitmaps, uploaded into a GPU atlas texture.
RTL/bidi/complex scripts (Persian/Arabic) work out of the box via harfara.

## 4. Shader language - RasmShader (RS)

Decision: don't invent a backend; invent a front-end that lowers to Slang, keeping
Slang's targets/backends. Slang already targets D3D12, Vulkan, Metal, D3D11,
OpenGL, CUDA, WebGPU, CPU, and supports modules, generics, interfaces, autodiff.

### Two tiers
- Tier 1 (default, simple): RasmShader (.rasm) - small, statically typed, V-flavored.
  Transpiles to Slang (or directly to WGSL for the trivial subset).
- Tier 2 (advanced): raw Slang (.slang) compiled directly - full power.

### RS design
- Syntax: V-like (fn, struct, let/mut, match, if/else, for).
- Types: f32, f64, i32, u32, bool, vec2/3/4<T>, mat2/3/4<T>, array<T,N>,
  struct, enum, texture2d<T>, sampler.
- No implicit conversions; explicit casts f32(x).
- Control: if/else, for (range + while), while, match (exhaustive on enums),
  return, break, continue.
- No pointers in Tier 1 (bounds-checked arrays/slices); Tier 2 (Slang) allows pointers.
- Modules: import, export, pub.
- Attributes (WGSL-style): @vertex, @fragment, @compute, @builtin, @location,
  @group, @binding.
- Capability gating is explicit: Rasm capabilities are reported in artifact
  metadata and unsupported target/profile pairs are rejected with diagnostics.
  Portable atomics/barriers are implemented on both emitters; CAS result
  structs, strong memory orders on Slang and runtime arrays are reported as
  capabilities, while explicit-component matrix constructors on Slang are
  rejected.

Example:

    struct VertexIn  { position: vec3<f32>; normal: vec3<f32>; uv: vec2<f32> }
    struct VertexOut {
        @builtin(position) pos: vec4<f32>
        @location(0) n: vec3<f32>
        @location(1) uv: vec2<f32>
    }

    @vertex
    fn vs_main(in: VertexIn) -> VertexOut {
        mut out: VertexOut
        out.pos = vec4(in.position, 1.0)
        out.n = in.normal
        out.uv = in.uv
        return out
    }

    @fragment
    fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
        return vec4(in.n * 0.5 + 0.5, 1.0)
    }

### Compilation pipeline
1. RS front-end (V): lex + parse .rasm -> AST.
2. Lowering: RS AST -> Slang source (or WGSL for the supported subset).
3. Slang compiler (`slangc`, external/optional) -> SPIR-V / DXIL / MSL / WGSL.
4. Tool reflection is adapted into the versioned, runtime-neutral artifact
   contract; no runtime object or V-specific type enters the metadata.
5. RasmAra-side hot reload (file watcher -> recompile -> swap pipeline) is
   integration code, not part of the reusable compiler.

### Compiler responsibilities and boundaries

| Responsibility | Owner | Reusable without RasmAra runtime? |
|---|---|---|
| Lexer, parser, AST, type checks, diagnostics | `rs.v` | yes |
| Language builtins and attributes | `rs.v` | yes |
| WGSL emitter and Slang lowering | `rs.v` | yes |
| Compile target selection (`ShaderLang`) | `shader.v` | yes |
| Versioned interface metadata | `artifact.v` | yes |
| External `slangc` invocation and Slang reflection JSON | `slang_compiler.v` | yes (tool optional) |
| File caching, hot reload (future: pipeline artifact selection) | `hotreload.v` + `rasmara.shader` integration | no, RasmAra-side |

`lex()`/`transpile()` in `rasmshader_compiler.v` are legacy compatibility
helpers. `lex()` is a typed view over the authoritative tokenizer; `transpile()`
is a textual `mut` -> `var` normaliser with no validation and is not a
compilation path. There is exactly one authoritative parser, type checker and
lowering implementation (`rs.v`).

Public reusable API: `compile_rasm`, `compile_rasm_artifact`, `compile_rasm_modules`,
`ShaderLang`, `ShaderSource`, the artifact types and helpers, `SlangCompiler`
with its reflection API, and the `rasmc` command interface (`tools/rasmc.v`).
RasmAra-specific API: `ShaderCache` and its `compile()` adapter, asset/pipeline
integration, and build-time verification tools. Both live in `rasmara.shader`
so existing `import rasmara.shader` users keep working.

### Artifact and metadata contract

`shader/artifact.v` defines `ShaderArtifact` with `artifact_schema_version`
(currently 2) and `rasm_language_version` (currently `tier1`). It carries the
target spelling, entry points and their stages, declared resources with
group/binding indices and computed layouts, required optional capabilities,
compute workgroup size, and source-located diagnostics. It deliberately contains
no device handles, module paths, RFC identifiers or host-language types.
`compile_rasm_artifact` derives it from the same AST as the emitted code with a
single parse; `SlangReflection.to_artifact` adapts tool-specific reflection for
callers that ran `slangc`. No persistent manifest format is introduced.

### Toolchain integration

`slangc` is discovered explicitly (`find_slangc`, `VULKAN_SDK` or scoop path) and
its absence is a normal, skipped check. Ordinary RasmAra builds, tests and
examples never invoke an external shader compiler. WGSL validation tools and
`sokol-shdc` remain optional verification steps.

### Normative language semantics

`LANGUAGE_SPEC.md` is the normative source for Rasm language semantics;
`DECISIONS.md` records the 15 required decisions, the discrepancy matrix and
target mappings. This section remains the RasmAra architecture summary. The
following decisions are finalized: guarded zero-read/discard-write indexing,
column-major square matrices with diagonal scalar constructors and a WGSL-compatible
host ABI, relaxed atomics with barrier-provided visibility, and conservative
uniformity validation. `SPEC.md` §4 and the PR #39 companion specification are
kept semantically aligned with `LANGUAGE_SPEC.md`.

### Compute profile (specified; partially implemented)

`@compute`, `@workgroup_size(x,y,z)`, compute builtins, `var<workgroup>` storage,
`atomic<i32/u32>` operations and `workgroup_barrier()`/`storage_barrier()` are
parsed, type-checked and lowered to WGSL with explicit bounds guards and
uniformity validation. The canonical Slang path lowers the same portable atomics
and barriers through typed `Atomic<T>` methods and group/device barrier intrinsics,
verified against WGSL and SPIR-V output. Runtime-sized storage arrays are
implemented on WGSL with `arrayLength` guards and on Slang as
`RWStructuredBuffer` with a length helper; CAS result structs are WGSL-only
(Slang returns the old value), and stronger memory orders lower on Slang
(`MemoryOrder::*`) while WGSL rejects them. Capability diagnostics name the
missing feature rather than emitting weaker operations. No target
execution is claimed for compute; the host/runtime synchronization boundary stays
in RasmAra/V RFC #39 integration, not in the Rasm language.

### Effort
- Slang binding + reflection: ~1 month.
- RS lexer/parser/transpiler: ~2-3 months.
- Hot reload + tooling: ~1 month.

## 5. Backends (phased)

| Phase | Backend | Unlocks |
|---|---|---|
| P1 | sokol (gfx + sapp) wrapped behind Backend | all platforms day one; replaces gg ergonomically |
| P4 | wgpu-native | modern safety, bindless roadmap, web target, RT later |
| P6 | Native Vulkan (extend vsl/vulkan) | max perf, mesh shaders, RT, work graphs |
| P7 | Native Metal, DX12 | full native parity |

Backend selected at runtime (DeviceConfig.backend = .auto picks best available, or explicit).
Windowing follows same phasing (sokol app -> native).

## 6. Sync, memory, validation

- Sync: timeline semaphores exposed simply; fences for CPU wait; barriers hidden behind
  render graph; manual escape hatch for advanced users. No implicit global sync.
- Memory: TLSF/buddy allocator over device memory; transient (frame-scratch) pool with
  per-frame reset; explicit raw-memory mode.
- Validation: on by default in debug - lifetime tracking, sync validation, handle
  staleness, shader binding checks. Readable errors with source locations. GPU markers
  + shader printf. RenderDoc-friendly (named passes/resources).

## 7. Platform & build matrix

- Windows: DX12 (P6) / Vulkan / wgpu / sokol; MinGW + MSVC.
- Linux: Vulkan + Wayland/X11.
- macOS: Metal (Vulkan via MoltenVK fallback).
- Web: WebGPU (P4).
- Build flags: -d rasmara_backend_sokol, -d rasmara_backend_wgpu, -d rasmara_validation,
  -d rasmara_debug.
- CI: compile examples on all platforms; headless smoke test (software/offscreen) for PR gating.

## 8. Risk register

1. Scope explosion (biggest). Mitigation: ship P0-P2 as "better gg"; rest additive.
2. Backend abstraction leaking. Mitigation: conformance suite per backend; non-uniform
   features are backend-specific, not core.
3. V language limits (interfaces, generics, async). Mitigation: design around V; use
   callbacks where needed (as gg does); compile-test early.
4. RS compiler scope. Mitigation: P1 uses Slang directly; RS transpiler is P4+ and optional.
5. Native backends (Metal/DX12 COM interop). Mitigation: defer; wgpu covers 95%.
6. harfara versioning. Mitigation: pin version in v.mod; adapter layer in rasmara.text.
7. Maintenance. Mitigation: keep backend count low (sokol + wgpu); native experimental.