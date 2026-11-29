# API.md - RasmAra API reference

Detailed signatures will be filled in as modules are implemented (Phases 1+).
See SPEC.md for the contract and ROADMAP.md for status.

## rasmara (root)
- `version string`
- `backend_name() string` — `sokol`, or `wgpu` / `vulkan` under the matching build flag
- `new_sokol_backend()`, `new_wgpu_backend()`, `new_vulkan_backend()`,
  `new_metal_backend()`, `new_dx12_backend()`

## rasmara.maths
- `Vec2`, `Vec3`, `Vec4`, `Mat4`
- `identity() Mat4`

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
- `v run tools/verify_vulkan.v` — standalone native Vulkan render pass + draw + readback + pixel assert
- `v run tools/verify_vulkan_render.v` — the same path through `rasmara.backend`'s API
- `v run tools/verify_wgpu.v` — wgpu-native instance + adapter + device
- `v run tools/verify_wgpu_backend.v` — RasmAra WgpuBackend device
- `v run tools/verify_vulkan_backend.v` — RasmAra VulkanBackend device
- `v run tools/verify_shader_targets.v` — all shaders × 6 dialects (WGSL, GLES included)
- `v run tools/verify_vulkan_scene.v` — native Vulkan scene render + readback + pixel assert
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