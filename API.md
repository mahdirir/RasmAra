# API.md - RasmAra API reference

Signatures reflect the shipped modules (through 0.0.35). See SPEC.md for the
contract and ROADMAP.md for status.

## rasmara (root)
- `version string`
- `backend_name() string` — `sokol`, or `wgpu` / `vulkan` under the matching build flag
- `new_sokol_backend()`, `new_wgpu_backend()`, `new_vulkan_backend()`,
  `new_metal_backend()`, `new_dx12_backend()`

## rasmara.maths
- `Vec2`, `Vec3`, `Vec4`, `Mat4`, `Quat`, `Transform`
- `identity() Mat4`, `perspective(fov, aspect, near, far)`,
  `ortho(left, right, bottom, top, near, far)`, `look_at(eye, center, up)`
- `(m Mat4) mul(b)`, `transpose()`, `inverse()`, `to_slice()`
- `quat_from_axis_angle(axis, angle) Quat`,
  `(q Quat) mul(b)`, `conjugate()`, `rotate(v)`, `to_mat4()`, `normalized()`,
  `slerp(a, b, t)`
- `(t Transform) matrix() Mat4`, `transform_point(p) Vec3`

## rasmara.core
- `Color`, `Rect`
- constants: white, black, red, green, blue, transparent

## rasmara.backend
- `BackendKind` enum
- `Backend` interface

## rasmara.window
- `WindowConfig`, `Window`, `new_window(cfg) !Window`

## rasmara.scene
- `Node`, `new_node(name) &Node`
- `Camera3D`, `default_camera3d()`
- `Light`, `Model`, `Scene`, `new_scene()`

## rasmara.mesh
- `Mesh`, `gen_mesh_cube(size) Mesh`

## rasmara.material
- `Material`

## rasmara.asset
- `HdrImage { width, height, pixels []f32 }` (linear RGB)
- `load_hdr(path) !HdrImage`, `parse_hdr(bytes) !HdrImage`: Radiance RGBE
  equirectangular maps (flat and new-world RLE scanlines)

## rasmara.shader

The module has a stable reuse boundary: the compiler APIs below import no
graphics runtime, so another V project can `import rasmara.shader` (or copy the
`shader/` sources) without a device, window, scene or renderer. RasmAra-specific
adapters are listed separately. See SPEC.md §4 for dependency direction.

Reusable compiler API (no graphics runtime, Slang optional):
- `artifact_schema_version int` (= 3), `rasm_language_version string` (= `tier1`)
- `ShaderArtifact { schema_version, language_version, generator, target,
  entry_points, resources, required_capabilities, workgroup_size, layouts,
  diagnostics }`; `new_artifact(target) ShaderArtifact`;
  `(a &ShaderArtifact) supported() bool`, `entry_point(name) ?EntryPointInfo`,
  `resource(name) ?ResourceInfo`
- `ResourceLayout { name, align, size, stride, space }`; `AddressSpace`
  (`uniform|storage|workgroup|function_`), `LayoutType`, `LayoutField`,
  `LayoutInfo`, `layout(t, space) !LayoutInfo`, `matrix_layout(dim, space)`,
  `round_up(value, alignment)` — the normative host/device ABI algorithm.
- `program_caps(prog) []string`, `has_explicit_matrix_components(prog) bool` —
  capability reporting used by the compiler and artifact.
- `EntryPointInfo { name, stage }`, `ShaderStage` (`unknown|vertex|fragment|compute`)
- `ResourceInfo { name, kind, tool_kind, group, binding }`, `ResourceKind`,
  `ShaderDiagnostic { severity, message, line, col, code }`, `DiagnosticSeverity`
- `parse_diagnostic(msg string) ?ShaderDiagnostic` — converts the frontend's
  `rasm: line N, col M: ...` errors into source-located diagnostics; returns
  `none` for errors with no source position.
- `compile_rasm_artifact(src string, target ShaderLang) !(string, ShaderArtifact)`
  — one parse yields generated text plus interface metadata; no external tool.
- `stage_from_rs(stage string) ShaderStage`, `kind_from_rs(typ RsType) ResourceKind`
- `SlangCompiler`, `SlangTarget`, `SlangStage`, `find_slangc`,
  `slangc_available`, `SlangReflection` and its queries;
  `(r &SlangReflection) to_artifact(target SlangTarget) ShaderArtifact` adapts
  Slang JSON to the generic contract. Slang tooling stays optional.
- Command interface: `v run tools/rasmc.v --input <file.rasm> [--target wgsl|slang]
  [--output <file>]`; `--version` reports language and schema versions.

RasmAra-specific integration (not part of the reusable compiler):
- `ShaderCache` (file caching/hot reload) plus `(sc &ShaderCache) compile(target)
  !string`, which uses the authoritative frontend; `wgsl_source()` remains the
  legacy textual normalisation for compatibility.
- Pipeline/asset selection and build-time verification tools.

Normative semantics are in `LANGUAGE_SPEC.md`; the decision record and
discrepancy matrix are in `DECISIONS.md`. Tier-1 also accepts
`@workgroup_size(x,y,z)`, `@builtin(...)` on the single parameter,
`var<workgroup> name: T`, `atomic<i32/u32>`, the atomic intrinsics,
`workgroup_barrier()`/`storage_barrier()`, compound assignment, and the
documented `matN<f32>(...)` constructor spelling. Guarded dynamic indexing is
emitted for fixed arrays, vectors and matrices; out-of-range reads yield the
element zero value and writes are discarded. Slang lowers relaxed atomics through
`Atomic<T>` methods and barriers through group/device barrier intrinsics;
explicit-component matrix constructors lower column-major on both targets.
`bool` is not host-shareable.
Explicit atomic memory orders are accepted: `relaxed` on both targets, stronger
orders behind the `atomic_order_strong` capability on Slang only (`MemoryOrder::*`);
WGSL rejects them with `RS_ATOM_ORDER`.

Compatibility notes: `lex()` is now a typed view over the authoritative
tokenizer (annotation tokens use the full `@name` text); `transpile()` remains a
legacy textual `mut` -> `var` helper and is not used by the compiler. The artifact
schema was bumped from 1 to 2 (added capability, workgroup-size and layout
fields); consumers should reject unknown schema versions. No existing public
function signature was removed. The release/compatibility model for the
reusable shader module is documented in `docs/SHADER_COMPATIBILITY.md`.

Original API entries:
- `ShaderLang`, `ShaderSource`
- `compile_rasm(src string, target ShaderLang) !string` — Tier-1 RasmShader
  front-end: lexer + parser + static type checks and two emitters for the
  SPEC §4 subset. `.wgsl` emits WGSL; `.slang` emits HLSL-like Slang
  (`float4`, `SV_POSITION`, `[shader("vertex")]`). Supports structs,
  `@vertex`/`@fragment`, `let`/`mut`, assignment, `return`, `if`/`else` with
  `>`/`<`/`>=`/`<=`/`==`/`!=`, and function-style casts `f32(x)`/`i32(x)`/
  `u32(x)`/`bool(x)` that suppress conversion checks. Source errors carry line
  and column. Common implicit conversions are rejected; full inference is not
  implemented. Also supports `for` ranges / `for cond`, `enum` + `match`,
  `array<T,N>` indexing, `texture2d<T>`/`sampler` with `@group`/`@binding`,
  `import`/`pub`/`export` module composition, and `compile_rasm_modules`.
  `SlangCompiler` compiles emitted Slang via `slangc` to SPIR-V/WGSL/DXIL and
  parses reflection JSON; `compile_rasm_to_binary[_with_reflection]` combines
  both. Verify with `tools/verify_slang.v` and `tools/verify_slang_compile.v`.

## rasmara.backend (concrete)
- `SokolBackend` — default, always available
- `WgpuBackend` — real wgpu-native adapter/device with `-d wgpu_native`
  (see `tools/verify_wgpu_backend.v`); without the flag its device reports
  that support was not linked in
- `VulkanBackend` — real native Vulkan device via vsl.vulkan with
  `-d vulkan_native` (see `tools/verify_vulkan_backend.v`)
- `vulkan_offscreen_pixel_assert(spv_dir) !bool` — full native Vulkan render
  pass + pipeline + draw + image readback + 4×4 red pixel assert through the
  library API (see `tools/verify_vulkan_render.v`)
- `MetalBackend` / `Dx12Backend` — P7 device paths behind `-d metal_native` /
  `-d dx12_native`; default builds report "not linked" (link/runtime verification
  requires macOS / a D3D12 adapter and is not claimed on this host)
- `backend.vulkan_render_scene(scene, w, h) ![]u8` — general native Vulkan scene
  render to an RGBA8 readback buffer (Vulkan SDK + SPIR-V required)

## rasmara.render
- `render_scene_pbr(s &Scene, aspect f32, ready bool)`
- `render_scene_pbr_with_shadow(sm &shadows.ShadowMap, s &Scene, aspect f32, ready bool)`
- `DeferredRenderer`: `make_deferred(w, h) &DeferredRenderer`, `ensure(w, h)`,
  `render_gbuffer(s, aspect)` (owns its pass), `render_lights(s)` (call inside
  the swapchain pass), `set_env_hdr(path) !` (load a Radiance .hdr IBL map),
  `destroy()`
- `render.ibl`: `IblMaps`, `make_ibl_maps(hdr) !IblMaps` — CPU-prefiltered
  irradiance and roughness-mip cubemaps; `IblMaps.destroy()`
- Shadowed PBR uses the shadow map's filterable `color_target` (depth in R)
  with 3x3 PCF; deferred lighting uses analytic sky IBL.

## rasmara.shadows
- `ShadowMap` (fields include `color_target` and `light_space`)
- `create_shadow_map(width, height) ShadowMap`
- `render_shadow_map(mut sm, s, light_index, ready)` (owns its pass)

## Verification tools
- `v run tools/verify_vulkan.v` — standalone native Vulkan render pass + draw +
  readback + pixel assert
- `v run tools/verify_vulkan_render.v` — the same path through `rasmara.backend`'s API
- `v run tools/verify_wgpu.v` — wgpu-native instance + adapter + device
- `v run tools/verify_wgpu_backend.v` — RasmAra WgpuBackend device
- `v run tools/verify_vulkan_backend.v` — RasmAra VulkanBackend device
- `v run tools/verify_shader_targets.v` — all shaders × 6 dialects (WGSL, GLES included)
- `v run tools/verify_vulkan_scene.v` — native Vulkan scene render + readback + pixel assert
- `v run tools/verify_compute_exec.v` — Rasm compute shader executed on the GPU (Rasm -> Slang -> SPIR-V -> Vulkan -> readback)
- `v run tools/verify_slang.v` — emitted Slang compiles with `slangc`
- `v run tools/verify_slang_compile.v` — Slang compile targets + reflection JSON
- `v run tools/gen_shader.v` — regenerate all shader headers with module prefixes

## rasmara.render (advanced)
- `BindlessHeap`: generation-safe descriptor handles with allocate/register/
  lookup/free; `render/bindless.v`
- CPU `Bvh` (ray-AABB/triangle intersection) + RT/dispatch descriptors and
  honest capability queries; `render/raytracing.v`
- meshlet partitioning + task/mesh dispatch descriptors and capability queries;
  `render/mesh_shaders.v`
- GPU ray tracing / mesh shader execution is **not** claimed: capability queries
  report unsupported until backend pipelines are implemented.

## rasmara.debug
- `Profiler` with scoped markers, counters, frame timing, bounded capture
  history and `gfx` frame-stat snapshots; module-level helpers delegate to it

## rasmara.audio
- `AudioConfig`, `AudioDevice`, `default_config()`, `validate()`,
  `open(config) !AudioDevice`, `new_audio_device(sample_rate, channels)`,
  `push(frames, num_frames) !int`, `get_sample_rate()`, `suspended()`,
  `is_open()`, `shutdown()`, `close()`

## rasmara.ui
- `Ui`, `WidgetHit`, `TextDrawer`; widgets: `label`, `button`, `checkbox`,
  `slider`, `separator`, `button_at_width`; layout: `begin`, `end`,
  `set_input`, `push_id`/`pop_id`