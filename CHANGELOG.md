# Changelog

## [0.0.4] - 2026-11-27

### Added
- rasmara.maths: Vec2/3/4, Mat4 (identity, perspective, ortho, look_at, mul, to_slice) with stdlib math (renamed from rasmara.math to avoid shadowing).
- rasmara.mesh: Mesh + gen_mesh_cube (ported from gg-3d).
- rasmara.scene: Camera3D view/proj matrices, Node, Light, Model, Scene.
- examples/cube3d.v: rotating 3D cube (Phase 3 milestone).

## [0.0.3] - 2026-11-27

### Added
- rasmara.window.run_app: sokol-backed application runner.
- examples/clear.v, examples/drawing.v.

## [0.0.2] - 2026-11-27

### Added
- core.Handle / HandleTable[T].
- backend.Backend interface, Device, resource descs, SokolBackend (P1 stub).

## [0.0.1] - 2026-11-27

### Added
- Project skeleton, module stubs, docs, CI.