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