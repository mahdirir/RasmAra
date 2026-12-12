# Changelog

## [Unreleased] - 2026-12-01

### Added (Rasm language semantics)
- Normative `LANGUAGE_SPEC.md` and `DECISIONS.md`: bounds/zero-read/discard-write,
  index overflow interaction, column-major matrix convention and ABI, host ABI
  (`bool` excluded), relaxed atomics and ordering/scopes, barrier visibility and
  uniformity, portable-core/capability classification, and the discrepancy matrix
  against implementation, docs and PR #39.
- Frontend semantic validation for all four areas, explicit WGSL guarded indexing
  (reads and compound writes), matrix constructor expansion, compute builtin and
  workgroup-size checks, conservative uniformity rejection and capability
  diagnostics. `shader/layout.v` implements the WGSL-compatible layout algorithm.

### Changed (semantics)
- `ShaderArtifact` schema bumped 1 -> 2 to carry `required_capabilities`,
  `workgroup_size` and computed resource layouts. `slangc` invocations now pass
  `-matrix-layout-column-major` explicitly. Slang lowers relaxed atomics and
  barriers through typed `Atomic<T>` methods and group/device barrier intrinsics;
  explicit-component matrix constructors are rejected instead of relying on defaults.
- Generic constructor spelling `matN<f32>(...)` is now accepted in expressions.

### Added (shader toolchain architecture)
- Versioned, runtime-neutral `ShaderArtifact` contract (`shader/artifact.v`,
  schema 2) with entry points, resource group/binding metadata and source-located
  diagnostics; `compile_rasm_artifact` derives it from the same AST as the
  emitted code with one parse, and `SlangReflection.to_artifact` adapts Slang
  JSON without leaking tool types into the generic API.
- Standalone `tools/rasmc.v` command interface and
  `examples/independent_shader_consumer.v` plus
  `tools/verify_independent_consumer.v`, which builds the consumer against a
  copy of ONLY the shader sources (no RasmAra runtime).
- `ShaderCache.compile(target)` adapter to the authoritative compiler and
  new artifact/independence/emitter-consistency tests.

### Changed
- The legacy `lex()` is now a typed view over the authoritative tokenizer;
  `transpile()` remains only as a documented non-compiling compatibility helper.
- GOAL, SPEC, ROADMAP, API, USAGE and README document the reusable compiler
  boundary and the cross-cutting Shader Toolchain track; the product phases and
  public shader APIs are unchanged. Compute text lowering (WGSL and Slang)
  is implemented for the portable subset; target execution is not claimed.

### Added (this session's increments)
- Compute execution: `examples/compute_exec.v` and
  `tools/verify_compute_exec.v` run a Rasm compute shader on the GPU
  (Rasm -> Slang -> SPIR-V -> Vulkan dispatch via vsl.vulkan -> readback) and
  assert its numerical result. The shader uses workgroup memory, two
  barriers, a workgroup atomic counter and an atomic load, so those compute
  features are validated by execution, not just by text lowering.
- `rasmara.maths`: added `Quat` (axis-angle constructor, Hamilton product,
  conjugate, rotate, to_mat4, slerp) and `Transform` (TRS matrix and point
  transform), completing the module map already documented in README. Covered
  by maths tests.
- `texture()` is now rejected outside fragment shaders: it lowers to
  `textureSample`/`.Sample`, which need implicit derivatives (naga rejects the
  vertex-stage output as "operations forbidden at this stage").
- Fixed `maths.look_at` and `maths.ortho`: they wrote the translation into the
  bottom row (`m[3]`/`m[7]`/`m[11]`) instead of the fourth column of the
  column-major matrix, so view and orthographic projections were untranslated.
  `perspective` was already correct and now has a near/far convention test.
- Added `shadows/shadows_test.v` (light-space centering, scene-radius coverage,
  depth monotonicity), `material/material_test.v` (PBR defaults), and
  `maths.look_at`/`perspective` tests.
- Runtime-sized arrays of structs can be dynamically indexed: the bounds
  guard's zero value is the struct's no-argument constructor (`P()`), accepted
  by both WGSL and Slang (previously `RS_BND_UNBOUNDED`).
- The WGSL f16 preamble now uses real newlines; `enable f16;` was emitted
  with literal `\n` text, which made every f16 shader invalid. An f16 shader
  is now naga-validated.
- Uniform buffers: arrays whose element stride is not a multiple of 16 are
  rejected with `RS_ABI_UNIFORM` instead of emitting WGSL that naga rejects,
  and `array<vec4, N>` now spells its element as `vec4<f32>`.
- Matrix products on the Slang target lower to `mul(a, b)` (HLSL `*` is
  componentwise); scalar scaling stays `*`. WGSL output is unchanged because
  its `*` already means linear algebra. Verified by compiling the lowered
  shader with slangc.
- Compare-exchange result structs: WGSL now emits them without naming the
  reserved `__atomic_compare_exchange_result` type (`let r = ...`), validated
  by naga. Slang returns only the old value, so CAS result fields are rejected
  with `RS_CAS_RESULT` instead of emitting invalid code; the type cannot be
  named on either target.
- Slang storage arrays are real structured buffers: fixed and runtime arrays
  of storage memory lower to `StructuredBuffer<T>` (read) or
  `RWStructuredBuffer<T>` (read_write/atomic) with the matching SRV/UAV
  register class, instead of a plain global array in an SRV register.
- Resource binding uniqueness is checked per `(group, binding)` pair, so
  `@group(1) @binding(0)` no longer conflicts with `@group(0) @binding(0)`.
- `texture_store` now emits a real call on both targets: WGSL `textureStore`
  and Slang `RWTexture2D.Store` (with a UAV `u` register, not an SRV `t`
  register). Its arguments are type-checked: storage texture, integer `vec2`
  coordinates, `vec4` value.
- Integer vector constructors keep their element type: `vec2<i32>(0, 0)`
  previously emitted `vec2<f32>`/`float2`; it now emits `vec2<i32>`/`int2`
  (and `u32`/`f16` likewise). The integer-literal rejection for implicit
  conversions now applies only to `f32` vector constructors.
- `texture_barrier()` is now validated (zero arguments, compute only), lowers
  to WGSL `textureBarrier()` and Slang `DeviceMemoryBarrier()` (no
  texture-specific barrier exists in HLSL), and reports the `texture_barrier`
  capability.
- Subgroups: `subgroup_invocation_id()`/`subgroup_size()` are accepted (the
  zero-argument arity was wrongly rejected) and both targets lower the subgroup
  builtins - WGSL emits `enable subgroups;` plus the `subgroup*` builtins, and
  Slang emits `Wave*` intrinsics (`WaveActiveSum`, `WaveGetLaneIndex`, ...).
  `subgroup_barrier()` stays WGSL-only because Slang has no portable subgroup
  barrier.
- Diagnostics: `ShaderDiagnostic` now carries the frontend error `code`
  (for example `RS_ATOM_ORDER`) as its own field, and `parse_diagnostic`
  strips the `error[CODE]:` prefix from the human message. `ShaderArtifact`
  schema bumped 2 -> 3 (field added); consumers should reject unknown versions.
- Atomic memory orders: explicit `relaxed` is accepted on both targets;
  `acquire`/`release`/`acq_rel`/`seq_cst` require the `atomic_order_strong`
  capability and lower to Slang's `MemoryOrder::*`. The WGSL target rejects
  non-relaxed orders with `RS_ATOM_ORDER` instead of emitting invalid code.
  `atomic_fence(order?)` validates its order and lowers to `AllMemoryBarrier()`
  on Slang (rejected on WGSL). Order/operation mismatches (load+release,
  store+acquire) are rejected, and explicit `relaxed` no longer reports the
  capability.
- `rasmara.input`: full frame-aware input state tracking. `InputState` now
  records keyboard/mouse down/pressed/released, mouse position and deltas,
  and scroll accumulation; `update`/`handle_event`, `begin_frame`/`end_frame`,
  and `key_down`/`key_pressed`/`key_released`/`mouse_pos`/`mouse_down`/
  `mouse_pressed`/`mouse_released`/`mouse_delta`/`scroll_delta` queries.
- `asset.load_gltf` now accepts `.gltf` (external and data URIs) in addition
  to `.glb`; `asset.load_mesh` routes both extensions.
- `rasmara.text`: `TextQuad` (with `Quad`/`GlyphQuad`/`TextGlyphQuad`/
  `RasterQuad` aliases) and `draw_quads`/`raster_quads` (plus aliases and
  free-function forms) rasterise shaped glyphs to ink quads; `TextRenderer.draw`
  stamps them through `draw2d`.
- RasmShader: CAS result type for compare-exchange
  (`atomic_cas_result`/`atomic_compare_exchange_result` with `old_value` and
  `exchanged`), `f16` element type for `vecN`/`matN`/`atomic` constructors,
  and subgroup builtins (`subgroup_*`, `subgroup_barrier`,
  `subgroup_invocation_id`, `subgroup_size`) gated by the `subgroup_scope`
  capability.
- Slang backend: runtime storage arrays now lower to `RWStructuredBuffer<T>`
  with a `_rasm_len` helper for bounds guards (no longer capability-rejected).
- Native DX12 and Metal scene renderers (`backend.dx12_render_scene`,
  `backend.metal_render_scene`) as gated scaffolding behind `-d dx12_native`
  / `-d metal_native` (default builds report "not linked").
- CI builds `examples/game.v`.

### Changed (this session)
- `window.WindowConfig.resizable` was removed: sokol_app's Desc has no such
  option, so the field silently did nothing.
- CI harfara install is now optional (tolerates clone failure) and the
  example build step was added.
- Docs reconciled with measured behaviour and checked with `v check-md .`
  (now a CI step): matrix component constructors lower on Slang, Slang runtime
  arrays are structured buffers, USAGE snippets compile, and long lines were
  wrapped.
- Packaging: `v.mod` reports `0.0.35` (it was stale at `0.0.1`), matching
  `rasmara.version`. A clean-`VMODULES` consumer build was verified locally;
  see `docs/DEMO.md`.

## [0.0.35] - 2026-11-30

### Added (parallel roadmap push, one integration commit)
- P5: sokol-backed audio device with fallible config/submit/query APIs,
  immediate-mode UI with click arbitration and stable scoped IDs, and a
  profiler with markers, counters, frame timing and bounded capture.
- P7: `MetalBackend` and `Dx12Backend` device paths behind `-d metal_native` /
  `-d dx12_native`; default builds stay portable and report "not linked".
  Link/runtime verification on macOS/D3D12 hardware is not claimed.
- Native Vulkan scene renderer: `backend.vulkan_render_scene` performs a full
  render pass, indexed draws and host readback; verified on a real GPU with a
  4×4 all-red pixel assert via `tools/verify_vulkan_scene.v`.
- RS language: `for` ranges/`for cond`, `enum` + `match`, `array<T,N>` with
  constant-index checks, `texture2d<T>`/`sampler` + `@group`/`@binding`,
  `import`/`pub`/`export` module composition, lowered by both emitters.
- Slang compiler bindings: `slangc` compile to SPIR-V/WGSL/DXIL plus reflection
  JSON parsing and query helpers; verified with `tools/verify_slang_compile.v`.
- Advanced rendering: generation-safe bindless descriptor heap, real CPU BVH
  with ray intersection, meshlet partitioning, and honest capability queries
  (GPU RT/mesh-shader execution is not claimed).
- Playable coin-chase demo (`examples/game.v`) with controls, HUD, audio and
  restart; `docs/DEMO.md` records the design and vpm publish checklist.
  Publishing itself was NOT performed. Removed the obsolete `slang_backend.v`
  placeholder that conflicted with the real `SlangCompiler`.

## [0.0.34] - 2026-11-29

### Fixed (first adversarial review of increment 2)
- `if` conditions now run the same path/expression validation as other
  statements; parenthesized conditions work, chained comparisons are rejected.
- `bool` targets accept `bool(x)` casts and comparison results; cast result
  types are checked against the declared target.
- Locals declared in an `if` block are scoped to that block.
- Slang emitter uses `POSITION` (not `SV_POSITION`) for vertex-input fields
  and allocates auto `TEXCOORD` slots without colliding with explicit ones.

## [0.0.33] - 2026-11-29

### Added (RS increment 2, brief approved before implementation)
- `compile_rasm(src, .slang)` emits HLSL-like Slang (`floatN`, `SV_POSITION`,
  `TEXCOORDn`, `[shader("vertex")]`) from the same RS AST as the WGSL target.
- Braced `if`/`else` statements, comparison operators (`>`, `<`, `>=`, `<=`,
  `==`, `!=`) and function-style explicit casts (`f32(x)`, `i32(x)`, `u32(x)`,
  `bool(x)`), lowered by both emitters. Casts suppress implicit-conversion
  checks; conditions must be bool.
- `tools/verify_slang.v` compiles emitted Slang for both SPEC example entry
  points and an if/else + casts shader with Vulkan SDK `slangc` (PASS here).

## [0.0.32] - 2026-11-29

### Fixed (fourth adversarial review round)
- Removed non-WGSL `@builtin` names (`sample_position`, `frag_coord`) from
  the accepted set; kept `sample_index` / `sample_mask`.
- Dotted assignment targets now resolve every segment, so vector component
  writes (`out.p.x = 1.0`) are valid and unknown fields are caught.
- Stage attributes cannot decorate a return type; separate tests now pin the
  arity and field-placement checks independently.
- Composite literal conversions (matN, bool) and scalar→vector binary/call
  expressions are rejected; undeclared names inside expressions are diagnosed.
- A function cannot reuse a struct name.

## [0.0.31] - 2026-11-29

### Fixed (third adversarial review round)
- Builtin whitelist expanded to the WGSL vertex/fragment builtins used by the
  language (sample_index, sample_mask, sample_position, frag_coord added).
- Parser variable table is reset per function; undeclared, duplicate and
  shadowing locals are rejected, and unknown fields / scalar→vector field
  assignments are diagnosed.
- Integer literals composed by binary operators are checked against f32
  targets; returned literals are checked against the declared return type.
- Stage attributes take no arguments and cannot appear on struct fields;
  `@location` values must be normal decimal integers in range.
- A struct may not shadow a builtin type name (e.g. `struct f32`).

## [0.0.30] - 2026-11-29

### Fixed (second adversarial review round)
- Grouped literals no longer bypass conversion checks; nested group/binary
  literals inside `vecN<f32>` constructors are rejected too.
- Duplicate explicit `@location` values and duplicate function names are
  rejected; typed function parameters' fields are checked on assignment.
- Attribute names must be from the supported set (`@vertex`, `@fragment`,
  `@location`, `@builtin`) and `@builtin` arguments are checked.
- The vec-constructor diagnostic now carries a column, like other source
  errors; the location-argument test now asserts a real rejection.

## [0.0.29] - 2026-11-29

### Fixed (adversarial review of 0.0.28)
- Parenthesised expressions are now grouped nodes, so `(a + b) * c` no longer
  lowers to `a + b * c`.
- Auto `@location` allocation skips explicit locations instead of colliding.
- `let` without an initializer is a positioned parse error (WGSL `let` needs
  one); `mut` may still omit it.
- Implicit-conversion checks now cover assignments, float literals into
  i32/u32 and integer literals in `vecN<f32>` constructors; diagnostics carry
  line and column. Docs now say "common conversions", not full inference.
- Generic element types, annotation arguments and duplicate struct/field
  names are validated; malformed attributes and duplicate declarations no
  longer emit invalid WGSL.
- Tests strengthened: target-guard error text, error line>1 + column, and
  golden coverage for grouped expressions, non-vec calls, `-` and `/`.

## [0.0.28] - 2026-11-29

### Added
- Tier-1 RasmShader compiler: `shader.compile_rasm(src, .wgsl) !string` —
  lexer, recursive-descent parser, static type checks (no implicit
  conversions) and a WGSL emitter for the SPEC §4 subset. Errors carry line
  and column; golden-output, bad-type, implicit-conversion, lex and
  unsupported-target tests are included.
- Scope decisions approved before implementation: WGSL only, SPEC-example
  grammar, positioned errors, source-string return. Slang output, control
  flow, textures and sokol pipeline integration are out of scope.

## [0.0.27] - 2026-11-29

### Changed
- Deferred IBL no longer samples a raw equirectangular texture: `render/ibl.v`
  convolves HDR data on the CPU into a diffuse irradiance cubemap (16²) and a
  5-mip roughness-prefiltered specular cubemap (32²), sampled with
  `textureLod`. Generated skies and loaded .hdr files both use this path.
- Fixed sokol-shdc's actual image bind slots for the lighting shader (cubemaps
  at 0/1, G-buffer textures at 2/3/4) and cubemap mip-major data ordering;
  verified with a file logger (zero validation errors) and no assert dialog.

## [0.0.26] - 2026-11-28

### Added
- `rasmara.asset` Radiance RGBE (.hdr) loader: `HdrImage`, `load_hdr`,
  `parse_hdr` (flat and new-world RLE scanlines), with synthetic-fixture tests.
- `DeferredRenderer.set_env_hdr(path) !` uploads a loaded HDR equirectangular
  map as the IBL environment (f32 -> f16 via render/half.h). The deferred
  example reads `RASMARA_ENV_HDR` to use one.

## [0.0.25] - 2026-11-28

### Changed
- `v vet .` is now completely clean: documented every public function in
  audio, backend, debug, input, maths, render_graph, scene, UI and the root
  API (76 doc lines, no behaviour changes).

## [0.0.24] - 2026-11-28

### Changed
- Documented the measured web-target blocker: V 0.5.2's C backend rejects
  `-os browser`/`-os wasi`, and the SSA `-b wasm` backend cannot link sokol.
  Emscripten 7.0.1 is installed; browser runtime remains unavailable until V
  supports an Emscripten C target. WGSL/GLES shader compilation is unaffected.

## [0.0.23] - 2026-11-28

### Added
- `backend.vulkan_offscreen_pixel_assert(spv_dir) !bool`: the full native
  Vulkan offscreen path (instance/device, render pass, graphics pipeline,
  draw, image->buffer readback, 4x4 all-red pixel assert) is now callable
  through RasmAra's API behind `-d vulkan_native`.
- `examples/vulkan_render_backend.v` and `tools/verify_vulkan_render.v`
  (PASS: real GPU, `PIXEL ASSERT OK: 4x4 all red`).
- `tests/vulkan_render_test.v` guards the compile-time gate and shim wiring.

## [0.0.22] - 2026-11-28

### Changed
- Generated IBL environment map is now true HDR RGBA16F (RGBA8 LDR before):
  `render/half.h` converts the generated f32 sky/sun values to binary16, so
  the sun can exceed 1.0 without an external HDR asset.

## [0.0.21] - 2026-11-28

### Changed
- Deferred IBL now samples a generated equirectangular environment map
  (sky/ground gradient + sun) at a dedicated fragment bind slot, instead of
  the earlier purely analytic sky function. The map is RGBA8 (no HDR asset,
  no f32->f16 conversion); roughness still blurs the reflection by tilting
  it toward the normal.

## [0.0.20] - 2026-11-28

### Changed
- Documentation refreshed: README/API/USAGE now describe the shipped backends,
  deferred renderer + IBL, shadowed PBR and all verification tools. Stale
  claims about unimplemented Metal/DX12 backends removed.

## [0.0.19] - 2026-11-28

### Fixed
- `rasmara.version` was stale (0.0.13); kept in sync with the changelog.
- `backend_name()` now reflects the active build flags (sokol / wgpu / vulkan).

### Added
- Root API convenience constructors: `new_sokol_backend()`,
  `new_wgpu_backend()`, `new_vulkan_backend()`.

## [0.0.18] - 2026-11-28

### Added
- VulkanBackend now implements the Backend interface and creates a real native
  Vulkan device through vsl.vulkan behind `-d vulkan_native` (default builds
  stay portable). `examples/vulkan_backend_device.v` and
  `tools/verify_vulkan_backend.v` report the selected GPU (GTX 1650 here).
- `tests/vulkan_backend_test.v` guards the device API; ROADMAP now records
  the actual P4/P6 status.

## [0.0.17] - 2026-11-28

### Added
- WgpuBackend now implements the Backend interface and performs real
  wgpu-native instance -> adapter -> device creation behind the compile-time
  flag `-d wgpu_native`. The WebGPU ABI lives in a thin C shim
  (`backend/wgpu_shim.h`); default builds remain portable and report that
  support was not linked in.
- `examples/wgpu_device.v` and `tools/verify_wgpu_backend.v`: real adapter
  reported as "NVIDIA GeForce GTX 1650" on this host (PASS).

## [0.0.16] - 2026-11-28

### Added
- Deferred IBL: analytic sky gradient drives diffuse irradiance and Fresnel-
  weighted specular reflections (roughness blurs the reflection by tilting it
  toward the normal). No HDR cubemap/prefiltered environment yet.
- `tests/render_pipeline_test.v` guards the IBL shader path.

## [0.0.15] - 2026-11-28

### Fixed
- Real cause of the shadow/PBR failures (found via a sokol validation logger):
  mesh indices are u32, but index buffers were created with the default
  VERTEXBUFFER type and pipelines with the default NONE index type, so every
  indexed draw was silently rejected. Both are now explicit in pbr, shadows
  and deferred.
- pbr and shadow passes created a shader + pipeline (and attachments) every
  frame without destroying them; the pools filled after a few hundred frames
  and sokol then asserted. All per-frame resources are now released.
- A depth texture cannot be sampled with a normal filterable sampler. The
  shadow pass now writes gl_FragCoord.z into an RGBA8 color target (shadow
  map's `color_target`), which pbr samples with normal 3x3 PCF.
- Deferred G-buffer pipeline must set `color_count = 3` (sokol defaults to 1).
- Verification lesson: a hidden CRT assertion dialog was previously mistaken
  for a healthy "RUNNING" example. Verification now checks sokol validation
  messages and assertion dialogs explicitly. This supersedes the incomplete
  depth-only color-format note in 0.0.14.

### Added
- Deferred renderer (G-buffer + fullscreen Cook-Torrance lighting) and
  `examples/deferred.v`.
- `tools/gen_shader.v` regenerates all headers with their module prefixes
  (shadow/gbuf/dlight) plus the unprefixed pbr header.
- `tests/render_pipeline_test.v` guards the index-type, resource-release and
  shadow-target invariants above.

## [0.0.14] - 2026-11-28

### Added
- PBR texture maps: albedo, metallic, roughness, normal sampling in pbr.glsl
  (separate texture2D + sampler per sokol-shdc), material texture-slot binding
  (0 = built-in default: white / flat-normal), material.ao/emissive wired.
- Combined shadowed PBR: render_scene_pbr_with_shadow samples a directional
  shadow map (3x3 PCF, light 0 casts shadows); examples/shadow3d.v.
- Depth-only pipeline fix: `colors[0].pixel_format = .none` - without it the
  D3D11 backend crashed (0xC0000005) on sg_apply_pipeline.
- Prefixed shadow shader header (`sokol-shdc -m shadow`, tools/shadow_shader.v)
  so shadow_depth.h and pbr.h can share one C translation unit; guarded by
  tests/shader_prefix_test.v (plain `v shader` regenerates it unprefixed).
- tools/verify_vulkan.v + examples/vulkan_offscreen.c: native Vulkan
  render-pass + pipeline + draw + readback + pixel assert (PASS on this host).
- tools/verify_wgpu.v + examples/wgpu_native_probe.c: wgpu-native v29.0.1.1
  instance + adapter (GTX 1650) + device (PASS on this host).
- tools/verify_shader_targets.v: all .glsl x 6 dialects incl. wgsl and
  glsl300es (18 PASS).

## [0.0.13] - 2026-11-27

### Added
- Full PBR renderer (Cook-Torrance metallic-roughness, HDR tonemap, gamma), ender_scene_pbr.
- shader/glsl/pbr.glsl + generated pbr.h.
- examples/lit3d.v uses PBR.


## [0.0.12] - 2026-11-27

### Added
- Forward Phong lit renderer (custom sokol shader via  shader), ender_scene_lit.
- examples/lit3d.v.


## [0.0.11] - 2026-11-27

### Added
- Native Vulkan backend scaffold (P6) implementing Backend interface.
- Shader hot-reload cache (re-transpile on file change) + test.

## [0.0.10] - 2026-11-27

### Added
- Pure-V glTF 2.0 (.glb) loader + test fixture.
- scene.Node full tree, orthographic camera, App/System.
- examples/demo.v.

## [0.0.9] - 2026-11-27

### Added
- rasmara.asset.load_obj + test.

## [0.0.8] - 2026-11-27

### Added
- rasmara.shader: RasmShader lexer + transpiler.

## [0.0.7] - 2026-11-27

### Added
- rasmara.render_graph, rasmara.asset (load_image/load_texture).

## [0.0.6] - 2026-11-27

### Added
- rasmara.ui.

## [0.0.5] - 2026-11-27

### Added
- rasmara.audio.

## [0.0.4] - 2026-11-27

### Added
- rasmara.maths, mesh, scene, cube3d example.

## [0.0.3] - 2026-11-27

### Added
- rasmara.window.run_app, clear/drawing examples.

## [0.0.2] - 2026-11-27

### Added
- core.Handle / HandleTable[T], backend.Backend interface.

## [0.0.1] - 2026-11-27

### Added
- Project skeleton, module stubs, docs, CI.