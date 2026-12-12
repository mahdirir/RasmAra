# AGENTS.md - rasmara

Contributor contract for RasmAra (V graphics/game library). Short, actionable.

## Commands
- Test: `v test .`
- Format: `v fmt -w .` then `v fmt -l .` (must print nothing)
- Vet: `v vet .`
- Type-check: `v test .` (compiles every module). `v -shared -check .` only
  checks the root module's files and does not descend into imported submodules.

## Layout
- `rasmara.v` is the module root (public API re-exports + version).
- Each subdirectory is a submodule: `module <shortname>` (e.g. `module backend`),
  imported as `rasmara.backend`. Follow V's one-level convention (no dotted
  module names; flatten deeper backends into files of the parent module).
- Add `*_test.v` files alongside sources or in `tests/`.
- Docs: root `*.md` (GOAL, ROADMAP, SPEC, API, USAGE, CHANGELOG) + `docs/`.

## Conventions
- Tabs for indentation (`.editorconfig`).
- Run `v fmt -w .` before every commit; read the diff for dropped `&`/`mut`/args.
- Run `v test .` before pushing.
- Strip trailing `EOF` (harness artifact) from any file before committing.
- Comments explain *why* or record measurements; no dead code/unused params.
- Modules depend one way (see SPEC.md section 1). No cycles.
- Fallible calls use V's `!T`/`?T`; never swallow errors silently.
- TDD: write the test first, watch it fail, then implement.

## Modules
rasmara, rasmara.maths, rasmara.core, rasmara.backend, rasmara.window, rasmara.input,
rasmara.draw2d, rasmara.text, rasmara.mesh, rasmara.material, rasmara.scene,
rasmara.asset, rasmara.audio, rasmara.ui, rasmara.debug, rasmara.shader.

## Backend phases
sokol (P1) -> wgpu (P4) -> native Vulkan (P6) -> Metal + DX12 (P7).
Windowing follows the same phasing.

## Shader language
RasmShader (RS) is a V-flavored front-end lowering to Slang. Tier 1 = simple
(.rasm), Tier 2 = raw Slang (.slang). Slang is the canonical backend.

## Reuse
Reuse existing V code and C libs first (see SPEC.md section 0). Don't rewrite
what exists (gg-3d, harfara, vsl/vulkan, vlib/math, vlib/image, vlib/fontstash).

## Optional dependency
harfara (text). Not yet on vpm; install from git until published.

## Notes
- Project type: library (vpm module), published under mahdirir org.
- License: MIT.