# RasmAra (رسم‌آرا)

**RasmAra** is a modern, modular graphics and game library for the [V language](https://vlang.io).

- **rasm (رسم):** drawing / graphics.
- **ārā (آرا):** adornment / arrangement (from *ārāstan*, to adorn).

RasmAra is to graphics what [HarfAra](https://github.com/harfara/harfara) is to text: one library where each job is a separate part with its own API, measured against the incumbent for that part. It is designed to replace sokol/gg/sdl/glfw ergonomically and to rival bgfx, Diligent, bevy, skia and raylib, while staying small, fast to compile and V-idiomatic.

## Status

Phase 0 (skeleton). See [ROADMAP.md](ROADMAP.md) and [GOAL.md](GOAL.md).

## Quick start

```v
import rasmara

fn main() {
	println('RasmAra ' + rasmara.version)
}
```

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
| `rasmara.shader` | Slang + RasmShader (RS) compiler |

## Build & test

```sh
v fmt -w .
v fmt -l .          # must be empty
v vet .
v test .
```

## License

MIT. See [LICENSE](LICENSE).