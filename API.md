# API.md - RasmAra API reference

Detailed signatures will be filled in as modules are implemented (Phases 1+).
See SPEC.md for the contract and ROADMAP.md for status.

## rasmara (root)
- `version string`
- `backend_name() string`

## rasmara.maths
- `Vec2`, `Vec3`, `Vec4`, `Mat4`
- `identity() Mat4`

## rasmara.core
- `Color`, `Rect`
- constants: white, black, red, green, blue, transparent

## rasmara.backend
- `BackendKind` enum
- `Backend` interface

## rasmara.window
- `WindowConfig`, `Window`, `new_window(cfg) !Window`

## rasmara.scene
- `Node`, `new_node(name) &Node`
- `Camera3D`, `default_camera3d()`
- `Light`, `Model`, `Scene`, `new_scene()`

## rasmara.mesh
- `Mesh`, `gen_mesh_cube(size) Mesh`

## rasmara.material
- `Material`

## rasmara.shader
- `ShaderLang`, `ShaderSource`

## rasmara.backend (concrete)
- `SokolBackend`, `WgpuBackend`, `VulkanBackend`, `MetalBackend`, `Dx12Backend`

## rasmara.debug
- `push_marker(name)`