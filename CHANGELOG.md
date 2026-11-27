# Changelog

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