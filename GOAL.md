# GOAL.md - RasmAra

## One paragraph that decides scope arguments

RasmAra is a **V-native graphics and game library** that lets a developer build
a game or game engine without touching sokol, SDL or glfw directly, and that can
grow from "a better gg" into a real rival of bgfx, Diligent, bevy, skia and
raylib. It ships two levels: a mid-level cross-platform graphics abstraction
(Level B) and a high-level game framework (Level C). Every part is measured
against the incumbent for that part; a part with no baseline is a part with no
claim, and every remaining difference is recorded with its reason. The
engineering ends at a correct, portable, debuggable graphics API; rendering
quality, performance and ergonomics are the claims, and they are backed by tests
and demos, not by aspiration.

## Reference demo

`examples/game.v` is the Level C reference game: one player-controlled entity,
camera follow, animated props, a scoring/timer HUD, win/lose and restart, audio
cues and clean shutdown, all through shipped modules. It is a way to exercise
the API, not a claim that every platform is validated. It also makes two current
gaps concrete: `rasmara.input` has no key queries yet, so input arrives through
`window.AppCallbacks.event`; and `rasmara.text` shapes/measures but has no draw
call, so the HUD glyphs are stamped through `rasmara.draw2d`. See
[docs/DEMO.md](docs/DEMO.md).

## Product independence

RasmAra is an independent graphics/game library. Its phase ordering, milestones
and user-facing rendering goals are unchanged by the shader-toolchain work.
RasmShader is a reusable shader language frontend that RasmAra consumes through
a clean compiler interface; RasmAra does not own the compiler's whole lifecycle
and RasmShader does not depend on RasmAra's renderer, windowing, scene, assets,
materials or runtime. Slang remains the advanced compilation infrastructure:
RasmShader lowers to Slang rather than growing its own collection of hardware
backends. Generic GPU compute infrastructure is not a primary RasmAra objective;
a future Compute profile of RasmShader is an optional extension that RasmAra
will adopt only where it improves rendering, simulation or game capabilities.

## Scope

In scope:
- Windowing, input, events (replacing sokol app / SDL / glfw).
- Mid-level graphics: Device, Queue, CommandBuffer, resources, pipelines,
  shaders, sync, render graph, bindless, memory.
- High-level: 2D draw, 3D scene (camera, mesh, material, light), assets, text, audio, UI.
- Shader language: RasmShader (RS), a V-flavored front-end lowering to Slang.
- Backends: sokol (P1), wgpu (P4), native Vulkan/Metal/DX12 (P6/P7).

Out of scope (separate modules / not this library):
- ECS, physics, networking, a full editor.
- A new driver-level API (Vulkan/Metal/DX12 are fixed by vendors).
- A generic GPU compute framework, V's heterogeneous-compute RFC, or a mandatory
  `.vcompute` project format.

## Non-goals
- Boiling the ocean: ship P0-P2 ("better gg") first; everything after is additive.
- Inventing a shader backend: RS lowers to Slang, which already targets everything.
- Making ordinary RasmAra builds depend on Slang, Vulkan SDK or other optional
  shader tools, or delaying core rendering milestones for compiler work.