# RasmAra documentation

- [GOAL.md](../GOAL.md) - scope and non-goals.
- [ROADMAP.md](../ROADMAP.md) - phases and milestones.
- [SPEC.md](../SPEC.md) - detailed technical specification.
- [API.md](../API.md) - API reference (filled in as modules land).
- [USAGE.md](../USAGE.md) - build, install, CI.
- [CHANGELOG.md](../CHANGELOG.md) - change log.
- [LANGUAGE_SPEC.md](../LANGUAGE_SPEC.md) - normative Rasm language semantics.
- [DECISIONS.md](../DECISIONS.md) - finalized decisions, discrepancy matrix and
  PR #39 companion-spec synchronization notes.

Architecture overview: RasmAra ships two levels. Level B is a mid-level,
cross-platform graphics abstraction (Device, Queue, CommandBuffer, resources,
pipelines, shaders, sync, render graph, bindless, memory) hiding
Vulkan/Metal/DX12/sokol/wgpu behind one API. Level C is a high-level game
framework (window, input, 2D/3D draw, scene graph, assets, text, audio, UI).
Backends are swappable: sokol (P1), wgpu (P4), native Vulkan/Metal/DX12 (P6/P7).
RasmShader is a reusable shader frontend in `rasmara.shader`; it lowers to Slang
or WGSL without a graphics runtime. The cross-cutting Shader Toolchain track in
ROADMAP.md is separate from the product phases above.