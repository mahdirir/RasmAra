# Changelog

## [0.0.3] - 2026-11-27

### Added
- rasmara.window.run_app: sokol-backed application runner (WindowConfig, AppCallbacks).
- examples/clear.v: animated clear-color window (Phase 1 milestone).

## [0.0.2] - 2026-11-27

### Added
- core.Handle / HandleTable[T] (generation-checked handles) with tests.
- backend.Backend interface, Device, resource descs, SokolBackend (P1 stub) with tests.

## [0.0.1] - 2026-11-27

### Added
- Project skeleton: v.mod, module layout, AGENTS.md, README, GOAL, ROADMAP, SPEC, USAGE, API, CHANGELOG.
- Module stubs for all submodules.
- Phase 0 tests: version and backend_name.
- CI workflow (fmt, vet, test) on Windows/Linux/macOS.