# ROADMAP.md - RasmAra

Phases are sequential; each must ship a usable increment before the next starts.

| Phase | Deliverable | Est. |
|---|---|---|
| 0 | Skeleton + v.mod + Backend interface + handles + sokol triangle | 3-4 wk |
| 1 | Level B on sokol: resources, pipelines, shaders (Slang), cmd buffers, sync, validation | 2-3 mo |
| 2 | Render graph + allocator + 2D draw + text (harfara) + window/input | 2-3 mo |
| 3 | Level C scene (camera/mesh/material/light, port gg-3d) + glTF + forward renderer | 2-3 mo |
| 4 | wgpu backend + web target + RasmShader (RS) compiler (Tier 1 transpiler) | 3-4 mo |
| 5 | Audio (miniaudio) + immediate-mode UI + profiling/capture | 2-3 mo |
| 6 | Native Vulkan backend + full bindless + RT + mesh shaders | 6-12 mo |
| 7 | Native Metal + DX12 | 6-12 mo |
| 8 | Demo game + docs + vpm publish + optional vlib PR | 1-2 mo |

## Current status (2026-12-12)
- Shader toolchain: the release/compatibility model is documented in
  `docs/SHADER_COMPATIBILITY.md`. The tree is formatted and warning-free; all
  54 test files pass, and the CPU-side verifier tools plus the Vulkan
  render/compute verifiers (real GPU) pass.
- Shipped through version 0.0.35 (see CHANGELOG.md): P5 audio (miniaudio-backed),
  immediate-mode UI with click arbitration and stable scoped IDs, and a profiler
  with markers, counters, frame timing and bounded capture; P7 `MetalBackend` and
  `Dx12Backend` device paths behind `-d metal_native` / `-d dx12_native`
  (default builds stay portable and report "not linked"); native Vulkan scene
  renderer (`backend.vulkan_render_scene`) with indexed draws and host readback,
  verified on a real GPU; RS language additions (`for`, `enum` + `match`,
  `array<T,N>`, `texture2d`/`sampler`, module composition); Slang compiler
  bindings (SPIR-V/WGSL/DXIL + reflection); advanced rendering (bindless heap,
  CPU BVH, meshlet partitioning, honest capability queries); and a playable
  coin-chase demo (`examples/game.v`).
- This session's increments: `rasmara.input` now tracks keyboard/mouse state
  across frames (pressed/released, deltas, scroll); `asset.load_gltf` accepts
  `.gltf` (external/data URIs) as well as `.glb`; `rasmara.text` rasterises
  shaped glyphs to quads (`draw_quads`/`raster_quads`) and stamps them via
  `draw2d`; native DX12 and Metal scene renderers added as gated scaffolding
  behind `-d dx12_native` / `-d metal_native` (default builds report "not
  linked"); RasmShader compute profile advanced (workgroup memory, atomics,
  barriers, uniformity) per S3.
- P4: `WgpuBackend` creates a real wgpu-native adapter/device with
  `-d wgpu_native`; all shaders compile to WGSL/GLES dialects. Browser runtime
  is BLOCKED on V 0.5.3: the C backend still rejects `-os browser`
  ("unsupported target OS"), and the new pure-V browser paths do not help the
  renderer - `-b js_browser` only accepts literal println/JS.eval statements,
  and `-b wasm -os browser` cannot link the C libraries (sokol) it is built on.
  Emscripten 7.0.1 is installed locally; revisit when V supports an
  Emscripten C target.
- P4 RS compiler: Tier-1 `.rasm` lexer/parser/type-checker lowering the SPEC §4
  subset to both WGSL and HLSL-like Slang is shipped (`shader.compile_rasm`),
  with braced `if`/`else`, comparisons and explicit casts; Slang output is
  compiled by `slangc` in `tools/verify_slang.v`. Loops, `match`, textures and
  modules remain for a later increment.
- Shading: shadowed forward PBR and deferred PBR with CPU-prefiltered IBL
  cubemaps (diffuse irradiance + roughness mips) from generated or .hdr
  equirectangular environments are shipped.
- P6: `VulkanBackend` creates a real native Vulkan device with
  `-d vulkan_native` (vsl.vulkan). A full offscreen Vulkan render pass,
  pipeline, draw, readback and pixel assert runs through the library API
  (`backend.vulkan_offscreen_pixel_assert`, `tools/verify_vulkan_render.v`),
  in addition to the standalone `tools/verify_vulkan.v`. It is a fixed-shader
  verification path, not yet a general purpose library renderer.

## Milestones
- M1 (end P1): "better gg" - textured 3D mesh with lighting, < 40 lines.
- M2 (end P2): render graph + text + 2D; game-jam viable.
- M3 (end P3): scene graph + glTF; engine-grade.
- M4 (end P4): web build + RS language; modern-rival credibility.
- M5 (end P6): native Vulkan; max perf.

Total to "production credible rival": ~12-18 months for P0-P5; +6-12 for native backends.

## Shader Toolchain Track (cross-cutting)

This is an enabling workstream, not a new product direction. It does not
renumber, postpone or replace P0-P8 above: rendering, windowing, input, scene,
material, asset, audio and UI milestones keep their priorities and deliverables.
Statuses describe what is in the tree today; no completion dates are promised.

### S0 - Architecture and dependency boundaries (done)
- Audited actual compiler/runtime dependencies: `rasmara.shader` non-test
  sources import only `os`, `json2` and `time`; no rendering module is involved.
- Separated reusable compiler responsibilities from RasmAra integration in
  SPEC.md; documented dependency direction and public versus internal APIs.
- Preserved existing public APIs (`import rasmara.shader`, `compile_rasm`,
  `SlangCompiler`, `ShaderCache`).
- Removed the second tokenizer: the legacy `lex()` now delegates to the
  authoritative lexer; `transpile()` is documented as a non-compiling helper.

### S1 - Reusable RasmShader compiler interface (in progress)
- `compile_rasm_artifact` exposes parse + type check + emit in one call with a
  versioned interface description, no device and no external tool.
- `tools/rasmc.v` provides a standalone command interface (`--target`,
  `--input`, `--output`, `--version`).
- Improved source diagnostics via `parse_diagnostic` (structured line/column).
- Added independence, artifact and emitter-consistency tests.
- Remaining: richer structured diagnostics from the frontend itself, broader
  independent-consumer coverage.

### S2 - Reflection and artifact contract (partial)
- `ShaderArtifact` schema version 1: entry points, stages, resource names and
  group/binding indices, tool and language versions, diagnostics.
- Slang reflection adapter (`to_artifact`) keeps Slang JSON out of the generic
  API; frontend metadata needs no `slangc`.
- Remaining: struct/constant layout and alignment fields where a producer
  exists, and explicit schema validation only if persistent artifacts are
  introduced (no manifest format today).

### S3 - Compute language profile (spec finalized; implementation partial)
- Normative execution hierarchy, workgroup memory, atomics, barriers,
  uniformity and host boundary are finalized in `LANGUAGE_SPEC.md` §§4 and 6.
- Implemented: `@compute`, `@workgroup_size` with static limits, compute
  builtins with stage checks, `var<workgroup>`, `var<storage, read|read_write>`
  with runtime-sized arrays, relaxed atomics and barriers with guarded WGSL
  emission, Slang `Atomic<T>`/barrier lowering, and conservative uniformity
  rejection (including local-binding and loop propagation); CAS result struct
  for compare-exchange (`atomic_cas_result`/`atomic_compare_exchange_result`
  with `old_value`/`exchanged`; WGSL emits it with an inferred type, Slang
  exposes the old value only); Slang runtime arrays
  (`RWStructuredBuffer<T>` with `_rasm_len` helper for bounds guards); and
  subgroup builtins (`subgroup_*`, `subgroup_barrier`,
  `subgroup_invocation_id`, `subgroup_size`) behind the `subgroup_scope`
  capability. They lower to WGSL `subgroup*` builtins (with `enable
  subgroups;`) and Slang `Wave*` intrinsics; `subgroup_barrier` has no Slang
  equivalent and stays WGSL-only.
- Stronger memory orders are implemented for the Slang target behind the
  `atomic_order_strong` capability (`MemoryOrder::*`); WGSL rejects them instead
  of weakening. Compute execution is verified on the GPU:
  `tools/verify_compute_exec.v` runs a Rasm compute shader (Rasm -> Slang ->
  SPIR-V -> Vulkan dispatch -> readback) using workgroup memory, barriers and
  atomics, and asserts its numerical result.

### S4 - Independent consumer validation (done)
- `examples/independent_shader_consumer.v` and
  `examples/second_shader_consumer.v` each compile a `.rasm` file to WGSL and
  Slang with only the compiler interface; `tools/verify_independent_consumer.v`
  and `tools/verify_second_consumer.v` build them against a copy of ONLY the
  shader sources as external-style consumer checks.
- The release/compatibility model is documented in
  `docs/SHADER_COMPATIBILITY.md`: versioned contracts (package, language tier,
  artifact schema), capability negotiation, deprecation, extraction criteria
  and a release checklist. Extraction into a separate package is deferred
  until an external consumer needs it.

### S5 - Language semantics finalization (decisions done; conformance partial)
- Finalized: bounds/zero-read/discard-write, index overflow interaction,
  matrix convention/constructors/ABI, `bool` ABI exclusion, relaxed portable
  atomics, barrier visibility/uniformity, capability metadata. See
  `LANGUAGE_SPEC.md` and `DECISIONS.md`.
- Implemented: frontend validation for all four areas, explicit WGSL guards,
  matrix scalar/component expansion, capability diagnostics, layout computation
  (`shader/layout.v`), artifact schema 3, and conformance tests with a CPU
  reference using non-symmetric matrices.
- Conformance: WGSL source validation runs in `tools/verify_wgsl.v`, Slang
  output is compiled by slangc, and compute execution runs on the GPU via
  `tools/verify_compute_exec.v`. Remaining: WGSL runtime execution and
  stronger-order capabilities; report those as SKIP or capability-rejected.
