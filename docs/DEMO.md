# DEMO.md - Coin Chase reference demo

## What it is

`examples/game.v` is a single-file, playable collect-the-coins game written
against the API that RasmAra ships today. It is a reference for the high-level
(Level C) modules: window and events, scene graph, mesh generators, materials,
camera, forward PBR, Draw2D, audio and text metrics. It does not add a new
module or change library code.

## Run

From the repository root:

```sh
v run examples/game.v
```

Controls:

| Input | Action |
|---|---|
| `WASD` / arrow keys | Move the player, camera-relative |
| Left mouse drag | Orbit the camera |
| Mouse wheel | Zoom the follow camera |
| `R` / `Enter` | Restart |
| Close window | Clean shutdown |

Goal: collect all eight coins before the 75-second timer expires. Score and
time are shown in the HUD; the win panel appears when all coins are collected
and the lose panel appears when time reaches zero. `R` or `Enter` restarts from
either panel.

## Design

- **World:** a 16x16 ground plane, one player cube, eight sphere coins and three
  rotating cube spinners. Meshes come from `rasmara.mesh` generators; each model
  has a `rasmara.material` PBR description (albedo, roughness, metallic,
  emissive).
- **Movement:** key state is accumulated from `window.AppCallbacks.event` into
  boolean flags. Movement is camera-relative on the XZ plane and clamped to the
  arena. The player cube spins while moving.
- **Camera:** `scene.Camera3D.orbit` places the camera on a sphere around a
  target that tracks the player each frame; mouse drag changes yaw/pitch and
  the wheel changes distance. No separate camera system is required.
- **Animation:** coins rotate and bob (sine on their base height), spinners
  rotate at different speeds, and the player rotates while moving.
- **Pickup / scoring:** a distance test between player and coin deactivates the
  coin and hides its node. Collection increments score and plays a tone; the
  last coin switches the phase to won, and an expired timer switches it to lost.
- **HUD:** score, remaining time and collected count are drawn over the 3D
  scene inside the same render pass. `draw2d.Draw2D.begin` resets sgl and sets
  an orthographic projection; `sgl.draw` submits without opening a second pass,
  so the 3D image is not cleared.
- **Audio:** `audio.new_audio_device` opens a streaming device at startup. Short
  envelopes are synthesised in memory and pushed through `AudioDevice.push` for
  pickup, win and lose. The device is shut down in the `cleanup` callback along
  with sgl and gfx.

## API used

| Need | Shipped API |
|---|---|
| Window, lifecycle, events | `rasmara.window` (`WindowConfig`, `AppCallbacks`), `sapp.Event` |
| Keyboard/mouse | `window.AppCallbacks.event` (see limitation below) |
| Scene, nodes, camera, light | `rasmara.scene` |
| Geometry | `rasmara.mesh` (`gen_mesh_plane`, `gen_mesh_cube`, `gen_mesh_sphere`) |
| Surface parameters | `rasmara.material.Material` |
| 3D render | `rasmara.render.render_scene_pbr` inside a sokol default pass |
| HUD shapes | `rasmara.draw2d` (`rect`, `rect_lines`) and `rasmara.core.Color` |
| HUD text layout | `rasmara.text` (`new_text_renderer`, `measure`, `shape_paragraph`) |
| HUD glyph pixels | Built-in 5x7 bitmap font stamped through `draw2d.rect` |
| Audio cues | `rasmara.audio.AudioDevice` |
| Colours / vectors | `rasmara.core`, `rasmara.maths` |

## Limitations (current API, not platform claims)

- `rasmara.input.InputState` is a placeholder with no key or mouse queries. The
  demo keeps an instance in its app state for the eventual API, but reads real
  input from the event callback, as the other shipped examples do.
- `rasmara.text` shapes and measures text but exposes no raster-to-quad draw
  function. HUD strings go through `shape_paragraph`/`measure` when a font is
  set; their glyphs are drawn with a small built-in bitmap font. No font file is
  required to run the demo.
- Text metrics need `RASMARA_FONT=<file.ttf>` (harfara is an optional install,
  see README). Without it the HUD falls back to fixed-width metrics.
- No physics, networking or asset-loading code is used; collisions are simple
  distance tests and all sound is synthesised at runtime.
- Verification performed for this change was a type-check and a full native
  compile on the Windows host at commit `80bcefc`. The game was not run as
  gameplay by this change. Linux, macOS, browser and mobile builds have not been
  verified here. CI now compiles `examples/game.v` on Windows, Linux and macOS
  (see `.github/workflows/ci.yml`), but does not run it.

## vpm publish checklist

All of the following must be true before `v pm publish`:

1. **Stable API** - the public surface used here (`window`, `scene`, `mesh`,
   `material`, `camera`, `render`, `core`, `maths`, `draw2d`, `text`, `audio`,
   `input`) is settled, or breaking changes are recorded with a migration note
   in `CHANGELOG.md`. `API.md` must describe what is actually shipped.
2. **Tests green** - `v test .` passes on Windows, Linux and macOS (the three
   OSes in `.github/workflows/ci.yml`), together with `v fmt -l .` and `v vet .`.
3. **Docs complete** - `README.md`, `GOAL.md`, `USAGE.md`, `API.md`, `SPEC.md`,
   `ROADMAP.md`, `CHANGELOG.md` and this file match the shipped behaviour and
   version.
4. **License** - `LICENSE` is present (MIT) and the `license` field of `v.mod`
   agrees with it.
5. **Version tag** - `v.mod` has the intended version and the matching git tag
   exists on the release commit. This change did not create or verify a tag.
6. **Example builds on all three CI OSes** - a CI step compiles
   `examples/game.v` on `windows-latest`, `ubuntu-latest` and `macos-latest`
   (see `.github/workflows/ci.yml`, "Build example game.v"). Confirm it passes
   on all three. The Windows host compile was also checked for this change.
7. **Dependency story** - decide how the optional harfara dependency is handled
   by vpm (it is installed from git today and is not on vpm), so a user who
   installs RasmAra from vpm can build the text module and this example.

## Publishing status

Publishing is **NOT done**. No `v pm publish` command was run, no version tag was
created, and no package was uploaded by this change. The checklist above is a
list of gates to satisfy, not a statement that they are already met.

Local install check (2026-12-12): the module tree was copied into a clean
`VMODULES` directory and a consumer outside the repository compiled and ran
against it, importing `rasmara`, `rasmara.maths` and `rasmara.shader` and
printing the version plus generated WGSL. `v.mod` now reports `0.0.35`,
matching `rasmara.version` and the CHANGELOG (it previously said `0.0.1`). No
version tag was created or verified.
