# AGENTS.md - rasmara

Short contract for AI/human contributors to RasmAra.

## Commands
- Test: `v test .`
- Format: `v fmt -w .` then `v fmt -l .` (must be empty)
- Vet: `v vet .`
- Build (lib check): `v -check .`

## Layout
- `rasmara.v` is the module root (public API re-exports + version).
- Each subdirectory is a submodule: `module <shortname>` (e.g. `module backend`), imported as `rasmara.backend`.
- Add `*_test.v` files alongside sources or in `tests/`.
- Docs live in `docs/` and root `*.md` (GOAL.md, ROADMAP.md, SPEC.md, ...).

## Conventions
- Tabs for indentation (see `.editorconfig`).
- Run `v fmt -w .` before every commit; read the diff for dropped `&`/`mut`/args.
- Run `v test .` before pushing.
- Never commit a file with trailing `EOF` (harness artifact) — strip it.
- Comments explain *why* or record measurements; no dead code/unused params.
- Modules depend one way: core <- math <- backend <- (window, draw2d, ...) ; scene <- mesh/material; text <- harfara. No cycles.
- Use V's `!T`/`?T` for fallible calls; never swallow errors silently.

## Modules
rasmara, rasmara.math, rasmara.core, rasmara.backend, rasmara.window, rasmara.input,
rasmara.draw2d, rasmara.text, rasmara.mesh, rasmara.material, rasmara.scene,
rasmara.asset, rasmara.audio, rasmara.ui, rasmara.debug, rasmara.shader.

## Notes
- Project type: library (vpm module).
- Optional dependency: harfara (text). Not yet published on vpm; install from git.
- Backend phases: sokol (P1) -> wgpu (P4) -> native Vulkan/Metal/DX12 (P6/P7).