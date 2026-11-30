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

## Current status (2026-11-28)
- P4: `WgpuBackend` creates a real wgpu-native adapter/device with
  `-d wgpu_native`; all shaders compile to WGSL/GLES dialects. Browser runtime
  is BLOCKED by V 0.5.2: the C backend rejects `-os browser` and `-os wasi`
  ("unsupported target OS"), while the experimental `-b wasm` SSA backend
  cannot link the C libraries (sokol) the renderer is built on. Emscripten
  7.0.1 is installed locally; revisit when V supports an Emscripten C target.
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
  rejection (including local-binding and loop propagation).
- Not implemented: CAS result struct, subgroup scope, stronger memory orders,
  Slang runtime arrays, and target execution. These remain explicit capabilities
  or postponed work; no executable compute support is claimed.

### S4 - Independent consumer validation (partial)
- `examples/independent_shader_consumer.v` compiles a `.rasm` file to WGSL and
  Slang with only the compiler interface; `tools/verify_independent_consumer.v`
  builds it against a copy of ONLY the shader sources as an external-style
  consumer check.
- Remaining: a second real consumer and a documented release/compatibility
  model before considering a separate package or repository.

### S5 - Language semantics finalization (decisions done; conformance partial)
- Finalized: bounds/zero-read/discard-write, index overflow interaction,
  matrix convention/constructors/ABI, `bool` ABI exclusion, relaxed portable
  atomics, barrier visibility/uniformity, capability metadata. See
  `LANGUAGE_SPEC.md` and `DECISIONS.md`.
- Implemented: frontend validation for all four areas, explicit WGSL guards,
  matrix scalar/component expansion, capability diagnostics, layout computation
  (`shader/layout.v`), artifact schema 2, and conformance tests with a CPU
  reference using non-symmetric matrices.
- Remaining backend conformance: WGSL runtime execution (naga validation now
  runs in `tools/verify_wgsl.v`), software or hardware compute execution, CAS
  result semantics, and stronger-order/subgroup capabilities. Report these as
  SKIP or capability-rejected until actually executed.