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

## Milestones
- M1 (end P1): "better gg" - textured 3D mesh with lighting, < 40 lines.
- M2 (end P2): render graph + text + 2D; game-jam viable.
- M3 (end P3): scene graph + glTF; engine-grade.
- M4 (end P4): web build + RS language; modern-rival credibility.
- M5 (end P6): native Vulkan; max perf.

Total to "production credible rival": ~12-18 months for P0-P5; +6-12 for native backends.