# SPEC.md - RasmAra detailed specification

See the plan discussion for the full API. Summary of key contracts:

## Level B (mid-level)
- Handles are opaque u64 with generation bits; stale handle -> validation error.
- Backend interface: create_device, create_buffer/texture/sampler/shader_module,
  create_render_pipeline/compute_pipeline, begin_command_buffer, create_fence/semaphore.
- Bindless by default: textures/buffers addressed by index into a global heap.
- Shader source: one language (Slang primary; RasmShader RS as V-flavored front-end).
- Render graph: declare passes + resources; library inserts barriers, layouts, aliasing, async compute.
- Memory: TLSF/buddy allocator + per-frame transient pool.
- Sync: timeline semaphores, fences; barriers hidden behind render graph.
- Validation on by default in debug: lifetime, sync, handle staleness, binding checks.
- GPU markers, shader printf, RenderDoc-friendly names.

## Level C (high-level)
- Window + events + InputState.
- Draw2D immediate API: rect, circle, line, triangle, texture, text, transforms, scissor, blend.
- Scene: Node (tree), Camera3D, Mesh, Material (PBR), Light, Model, Scene, Renderer (forward).
- Mesh generators: cube, plane, sphere, cylinder (ported from gg-3d).
- Assets: image, texture, mesh (glTF via cgltf), font (via harfara), shader.
- Text: TextRenderer over harfara (shape/layout/raster -> GPU atlas). RTL/bidi/complex scripts supported.

## Shader language (RasmShader / RS)
- V-flavored, statically typed, V syntax (fn/struct/let/mut/match).
- Types: f32/f64/i32/u32/bool, vecN<T>, matNxM<T>, array<T,N>, struct, enum, texture2d<T>, sampler.
- Attributes: @vertex/@fragment/@compute, @builtin, @location, @group, @binding.
- No pointers in Tier 1 (bounds-checked arrays); Tier 2 = raw Slang.
- Compilation: RS (V front-end) -> Slang source -> Slang compiler -> SPIR-V/DXIL/MSL/WGSL; reflection -> binding metadata.
- Hot reload in debug builds.

## Backends
P1 sokol, P4 wgpu-native (web), P6 native Vulkan, P7 native Metal + DX12.

## Platform matrix
Windows (DX12/Vulkan/wgpu/sokol), Linux (X11+Wayland), macOS (Metal), Web (WebGPU).