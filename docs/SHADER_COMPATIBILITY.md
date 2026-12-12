# RasmShader compatibility and release model

This document defines what a consumer of `rasmara.shader` may rely on across
releases. It is the prerequisite the ROADMAP (S4) lists before the shader
frontend could become a separate package or repository.

The shader module is runtime-independent: its non-test sources import no
graphics, window, scene or device module (enforced by
`shader/compiler_independence_test.v`). That boundary is what makes the
guarantees below meaningful outside RasmAra.

## Three versioned contracts

The project never conflates these:

| Contract | Constant / field | Current | Meaning |
|---|---|---|---|
| Package | `rasmara.version` | `0.0.35`-era | Semver of the whole library; governs releases |
| Language | `rasm_language_version` | `tier1` | Source-language tier the frontend implements |
| Artifact schema | `artifact_schema_version` | `3` | Shape of `ShaderArtifact` output metadata |

- **Tiers are cumulative.** Source that is valid Tier-1 keeps compiling in
  later tiers; syntax is added, never repurposed. A construct that is parsed
  but not yet emitted is rejected with a named capability or diagnostic, never
  silently ignored.
- **Schema changes are breaking.** Adding, removing or reinterpreting a
  `ShaderArtifact` field bumps `artifact_schema_version`. Consumers must
  reject versions they do not know; `ShaderArtifact.supported()` is the check.
- **Package versions follow semver.** Before 1.0, minor bumps (`0.0.x`) may
  change behaviour, but only with a CHANGELOG entry and, for semantics, a
  `DECISIONS.md` record.

## Compatibility guarantees

1. **Source compatibility.** A `.rasm` file that compiles today either keeps
   compiling or fails with a diagnostic that names the missing capability. It
   never silently changes meaning. Semantic decisions are normative in
   `LANGUAGE_SPEC.md` and recorded in `DECISIONS.md`.
2. **API compatibility.** Removing or renaming a public shader symbol needs a
   package bump and a CHANGELOG entry. Additive changes are preferred and are
   also logged.
3. **Artifact compatibility.** An artifact is self-describing through
   `schema_version`. Consumers must not assume fields beyond the version they
   understand. Emitted text may change without a schema bump when semantics
   are unchanged (for example guard shape or formatting); the language spec,
   not the emitted text, is the authority.
4. **Tool compatibility.** `slangc` and `naga` versions are not part of the
   contract. Artifacts record the producing frontend in `generator`; external
   tool version differences are a verification concern, not a consumer
   guarantee. Verification tools report `SKIP` when a tool is absent.

## Capability negotiation

`required_capabilities` lists optional language features used by a shader
(atomics, subgroup operations, runtime arrays, and so on). A consumer **must**
reject an artifact whose capabilities it does not implement. An empty list
means portable core only. Capabilities are additive; a capability is never
silently widened to mean something else.

## Deprecation

- A deprecated symbol or artifact field stays for at least one minor package
  release, is marked in the CHANGELOG and docs, and is removed only after the
  appropriate version bump (schema bump for artifact fields).
- Patch releases never remove public API or change artifact meaning.

## Extraction criteria (separate package or repository)

The shader frontend stays inside RasmAra until all of the following hold:

- [x] The compiler API is independent of the graphics runtime.
- [x] The artifact contract is versioned and runtime-neutral.
- [x] Two independent consumers compile against copied shader sources
      (`examples/independent_shader_consumer.v`,
      `examples/second_shader_consumer.v`, checked by
      `tools/verify_independent_consumer.v` and
      `tools/verify_second_consumer.v`).
- [x] This release/compatibility model is documented.
- [ ] A consumer outside this repository actually needs a separately
      versioned package.

Until the last item holds, `rasmara.shader` ships inside RasmAra and the
package version governs its releases.

## Release checklist

- `v fmt -l .` is empty; `v test .` is green.
- Consumer verifiers pass: `tools/verify_independent_consumer.v`,
  `tools/verify_second_consumer.v`, `tools/verify_shader_targets.v`,
  `tools/verify_wgsl.v`, and the Slang verifiers when `slangc` is available.
- CHANGELOG entry written; schema or language version bumped if their contract
  changed; DECISIONS.md updated for new semantic decisions.
