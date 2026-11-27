# Changelog

## [0.0.2] - 2026-11-27

### Added
- core.Handle / HandleTable[T] (generation-checked handles) with tests.
- backend.Backend interface, Device, resource descs, SokolBackend (P1 stub) with tests.

## [0.0.1] - 2026-11-27

### Added
- Project skeleton: v.mod, module layout, AGENTS.md, README, GOAL, ROADMAP, SPEC, USAGE, API, CHANGELOG.
- Module stubs for all submodules (math, core, backend, window, input, draw2d, text, mesh, material, scene, asset, audio, ui, debug, shader) plus backend and shader sub-backends.
- Phase 0 tests: version and backend_name.
- CI workflow (fmt, vet, test) on Windows/Linux/macOS.