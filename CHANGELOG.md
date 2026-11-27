# Changelog

## [0.0.5] - 2026-11-27

### Added
- rasmara.audio: AudioDevice wrapping sokol.audio (streaming), with test.

## [0.0.4] - 2026-11-27

### Added
- rasmara.maths: Vec2/3/4, Mat4 (identity, perspective, ortho, look_at, mul, to_slice).
- rasmara.mesh: Mesh + gen_mesh_cube.
- rasmara.scene: Camera3D view/proj, Node, Light, Model, Scene.
- examples/cube3d.v.

## [0.0.3] - 2026-11-27

### Added
- rasmara.window.run_app.
- examples/clear.v, drawing.v.

## [0.0.2] - 2026-11-27

### Added
- core.Handle / HandleTable[T].
- backend.Backend interface, Device, resource descs, SokolBackend.

## [0.0.1] - 2026-11-27

### Added
- Project skeleton, module stubs, docs, CI.