# RasmAra (رسم‌آرا)

**RasmAra** is a modern, modular graphics and game library for the [V language](https://vlang.io).

- **rasm (رسم):** drawing / graphics.
- **ārā (آرا):** adornment / arrangement (from *ārāstan*, to adorn).

RasmAra is to graphics what [HarfAra](https://github.com/harfara/harfara) is to text: one library where each job is a separate part with its own API, measured against the incumbent for that part. It is designed to replace sokol/gg/sdl/glfw ergonomically and to rival bgfx, Diligent, bevy, skia and raylib, while staying small, fast to compile and V-idiomatic.

## Status

Shipped through version 0.0.35 (see [CHANGELOG.md](CHANGELOG.md)): sokol, wgpu
and native Vulkan backends; scene graph, mesh/material, forward PBR, shadowed
PBR and deferred rendering with IBL; audio, immediate-mode UI and profiler;
Metal/DX12 device paths; a playable demo; and the RasmShader compiler
(Tier 1, WGSL + Slang). This session adds input state tracking, glTF loading
(.glb/.gltf), text raster quads, gated DX12/Metal scene renderers, and
RasmShader compute-profile increments. See [ROADMAP.md](ROADMAP.md) and
[GOAL.md](GOAL.md).
Rasm language semantics are normative in [LANGUAGE_SPEC.md](LANGUAGE_SPEC.md),
with decisions and the PR #39 discrepancy matrix in [DECISIONS.md](DECISIONS.md).
RasmShader is a reusable shader frontend: another V project can use
`rasmara.shader` to parse, validate and compile `.rasm` files without a device
or window. Slang remains the advanced compiler infrastructure. The
cross-cutting Shader Toolchain track in ROADMAP.md does not change the product
phases. The shader module's release and compatibility model is in
[docs/SHADER_COMPATIBILITY.md](docs/SHADER_COMPATIBILITY.md).

## Quick start

```v
import rasmara

fn main() {
	println('RasmAra ' + rasmara.version)
}
```

## Playable demo

`examples/game.v` is a small collect-the-coins game built on the shipped API
(window, scene, mesh, material, camera, forward PBR, draw2d, audio and text).
Run it from the repository root:

```sh
v run examples/game.v
```

Controls:

- `WASD` or arrow keys: move the player (relative to the camera).
- Hold the left mouse button and drag: orbit the camera; mouse wheel: zoom.
- `R` or `Enter`: restart at any time.
- Close the window to exit cleanly.

Collect all eight coins before the 75-second timer runs out. Closing the window
releases the audio device, sgl and gfx in the `cleanup` callback.

The shipped `rasmara.input` module tracks frame-aware keyboard and mouse state
(`InputState`), but this demo reads sokol events directly from the
`window.AppCallbacks.event` callback, the same pattern used by the other
examples. `rasmara.text` shapes and measures strings and can rasterise shaped
glyphs to quads (`draw_quads`); the demo uses it for layout and stamps the HUD
glyphs with a small built-in 5x7 bitmap font through `rasmara.draw2d`. Set
`RASMARA_FONT` to a font file path to enable real text metrics; the demo runs
without one.

See [docs/DEMO.md](docs/DEMO.md) for the design and the vpm publish checklist.

## Install

```sh
v install mahdirir.rasmara
```

Optional (text rendering): install harfara from source until it is published on vpm:

```sh
v install --git https://github.com/harfara/harfara
```

## Module map

| Import | Owns |
|---|---|
| `rasmara` | root: version, backend selection |
| `rasmara.maths` | Vec2/3/4, Mat4, Quat, transform |
| `rasmara.core` | Color, Rect, handles, errors |
| `rasmara.backend` | Backend interface; sokol (default), wgpu + Vulkan device paths behind build flags |
| `rasmara.window` | Window + events |
| `rasmara.input` | InputState |
| `rasmara.draw2d` | immediate-mode 2D |
| `rasmara.text` | text rendering over harfara |
| `rasmara.mesh` | Mesh + generators + loaders |
| `rasmara.material` | Material / PBR |
| `rasmara.scene` | Node, Camera, Light, Model, Scene, App/System |
| `rasmara.asset` | image/model/font/shader loaders |
| `rasmara.audio` | audio (P5) |
| `rasmara.ui` | UI (P5+) |
| `rasmara.debug` | validation, markers, capture |
| `rasmara.shader` | RasmShader frontend + Slang toolchain (reusable, no graphics runtime) |

## Build & test

```sh
v fmt -w .
v fmt -l .          # must be empty
v vet .
v test .
```

## License

MIT. See [LICENSE](LICENSE).