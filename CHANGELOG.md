# Changelog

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