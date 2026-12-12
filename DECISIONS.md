# RasmShader technical decision record

Canonical semantics: `LANGUAGE_SPEC.md`. External proposal: PR #39 companion
specification. This record answers the 15 required questions with rationale, target
mapping, compatibility impact and test coverage. Status labels are deliberate: a
documented decision is not the same as an implemented emitter.

## Discrepancy matrix (audit result)

| # | Topic | Implementation before | RasmAra docs before | PR #39 companion | Resolution |
|---|---|---|---|---|---|
| D1 | Dynamic bounds | `check_index_bounds` only checked literal array indices; dynamic accesses were passed straight to the target | USAGE said "bounds-checked arrays/slices" without defining the result | §10 "dynamic indices MUST be guarded by the program" vs §19 "must be guarded by the frontend" (direct contradiction) | Compiler-enforced guards: zero read / discarded write. §10 wording superseded; synced in RFC patch. Implemented for fixed arrays/vectors/matrices in WGSL (`tier1`). |
| D2 | WGSL robustness relied on | No guards emitted | no claim | §19 proposed guards but did not analyse WGSL's actual guarantee | WGSL §6.5.7 permits invalid loads from *any* buffer location and warns OOB breaks uniformity; explicit Rasm guards are mandatory. Discrepancy recorded here and in RFC patch. |
| D3 | Index overflow / signedness | literal negative index passed to emitter; no signedness check | "no implicit conversions" only | §9.3 numeric rules, §10 index wording | Index evaluated with ordinary arithmetic then range-checked BEFORE offset math; no change to `u32` wrap. Implemented static rejection of negative/non-integer/OOB literals. |
| D4 | Matrix constructor | `mat4<f32>(1.0)` forwarded to target; WGSL rejects it | §4 lists `matN` but defines no constructor semantics | §8.3/§10/§28 open question | Diagonal/scaled identity; explicit column order; column-major component order. WGSL scalar form expanded; Slang passes through with explicit layout flag. Implemented. |
| D5 | Matrix layout | emitter used target defaults; `slangc` invoked with no layout flag | SPEC §4 "Slang lowers" only | §17 "recommended direction", §28 open | WGSL-compatible algorithm normative; `-matrix-layout-column-major` added explicitly. Implemented in `layout.v` + compiler arg. |
| D6 | Atomics | none | SPEC §4 "compute future, not implemented" | §16.4 types + ops, ordering/scope open (§28 Q8) | Portable Core relaxed ops on `atomic<i32/u32>`; WGSL pointer builtins and Slang typed `Atomic<T>` methods both emitted and compiled. CAS result struct is implemented on WGSL with an inferred type; Slang returns the old value and rejects result fields. Implemented with target limits. |
| D7 | Memory order/scope | none | not documented | §16.4 unresolved | Relaxed only, scope from address space, visibility via barriers; stronger order needs named capability. Specified; not emitted. |
| D8 | Barriers/uniformity | none | not documented | §16.3 "must be reached uniformly" but no uniformity model, memory visibility open | Conservative uniform/varying propagation (including local bindings and loop conditions); divergent or early-exit paths rejected; WGSL and Slang barrier semantics mapped exactly. Validation implemented. |
| D9 | `bool` in ABI | struct fields lowered to WGSL `bool` (not host-shareable-safe) | SPEC §4 lists `bool` as a type | §17 "choose one option" | Prohibited in host-shareable structs/interfaces; logical only in private space. Frontend validation implemented for resource structs. |
| D10 | Slang matrix default | `slangc` CLI legacy column-major, API row-major, no explicit flag | none | §17 warns against accidental defaults | Explicit `-matrix-layout-column-major` in every `slangc` invocation. Implemented. |
| D11 | RFC/V boundary | compiler imports only stdlib | SPEC §4 boundary documented | V RFC §3 asks Rasm to define its own compute profile | No shader semantics moved into `039-heterogeneous-compute.md`; only companion spec edited. Maintained. |
| D12 | Artifact metadata | schema 1, no capabilities/layout | API/CHANGELOG describe schema 1 | RFC §24 wants capabilities, workgroup size, layouts | Schema 2 adds `required_capabilities`, `workgroup_size`, `layouts`; documented compatibility note. Implemented. |
| D13 | Workgroup zero-init | unsupported | not documented | §16.2 "must not assume zero" | Erroneous execution on read-before-write; no invented initialization. Specified; validation of workgroup declarations implemented. |
| D14 | Runtime-sized arrays | unsupported (only `array<T,N>`) | USAGE: no runtime arrays | §8.4 permits storage-only | Specified with `arrayLength` guard; explicitly not in `tier1`. No false claim. |
| D15 | Execution verification | render tests exist | USAGE lists Vulkan/WGPU tools | RFC §13 requires tiered reporting | Report tiers separately; WGPU SKIP; no hardware claim for atomics/barriers. Maintained. |

## Mandatory decisions

### D1 - Invalid dynamic reads and writes
**Answer:** read -> zero value of element type; write -> discarded. Guards are emitted by
the compiler and cover fixed arrays, vectors, matrices and nested arrays. Compound
`a[i] op= rhs` evaluates index then RHS once, then performs a guarded write; RHS side
effects occur even when the write is discarded. Guards never introduce early exit.
**Rationale:** a single portable contract independent of target robustness; WGSL's
"any buffer location" invalid-load rule would otherwise be a semantic weakening.
**Mapping:** WGSL `select(zero, a[i], in_range)` / `if (in_range) { a[i] = v; }`; Slang
path emits the same guarded source for the common subset.
**Compatibility:** previously OOB behaviour was target-defined; this tightens it. Legacy
`transpile()` is unaffected (not a compilation path).
**Tests:** `shader/semantics_test.v` (static literals, complex index rejection, emitted
guard shape, compound writes, no early return).

### D2 - Dynamic resource lengths
**Answer:** fixed arrays/vectors/matrices use compile-time lengths; storage runtime arrays
use the reflected bound-resource element count (WGSL `arrayLength`); no other category is
indexable with a dynamic length. Unqueryable lengths are rejected, never silently omitted.
**Rationale:** a guard needs a trustworthy bound; "assume a constant" is wrong for
runtime arrays. **Mapping:** `arrayLength(&a)` in WGSL; Slang lowers storage
runtime arrays to `RWStructuredBuffer<T>` with a `_rasm_len` helper for bounds
guards. **Compatibility:** WGSL path implemented; Slang path now implemented
(no longer rejected with the `runtime_array` capability). **Tests:** static-length guards,
`RS_BND_UNBOUNDED` negative case in the spec/conformance corpus.

### D3 - Signed indices and wrapped unsigned arithmetic
**Answer:** evaluate the index with ordinary Rasm arithmetic (including `u32` wrap), then
range-check the resulting value against `[0,N)` before any offset computation. Negative
signed indices are out of range and are never reinterpreted as large unsigned indices.
No checked-offset intrinsic is added. **Rationale:** changing general integer overflow
to solve indexing would break section 2; guarding before multiplication already prevents
wrapped offsets from landing in valid memory. **Mapping:** emitted guard compares the
value, then indexes. **Compatibility:** negative literal indices that previously reached
the emitter are now compile-time errors. **Tests:** negative literal, `u32(-1)` style
cast out of range, in-range dynamic index.

### D4 - Matrix constructor argument order
**Answer:** `matN(c0,...,c(N-1))` takes columns in order; scalar-component form is
column-major (column 0's rows first); `m[i]` selects column i. **Rationale:** matches
column-major representation without implicit transpose on either emitter. **Mapping:**
WGSL `matNxN<f32>(vecN..., ...)`; Slang `floatNxN(...)`. **Compatibility:** previously
unspecified; existing shaders using vector columns keep their meaning. **Tests:**
`shader/semantics_test.v`, `shader/matrix_conformance_test.v`.

### D5 - Scalar matrix construction
**Answer:** `matN<f32>(s)` is a diagonal (scaled identity) matrix, not a fill.
**Rationale:** matches Slang/HLSL scalar-matrix semantics; identity is the common case and
the fully-filled alternative has no useful linear-algebra meaning. **Mapping:** both emitters expand the diagonal form explicitly (Slang/HLSL
splats a lone scalar into all components, verified by lowering `float2x2(2.0)` to
`mat2x2(2.0, 2.0, 2.0, 2.0)`), with `-matrix-layout-column-major` on Slang. **Compatibility:** previously accepted WGSL output was
invalid; now it is valid. **Tests:** golden output for all N=2,3,4 plus non-identity `s`.

### D6 - `m[index]` meaning
**Answer:** returns column `index` as `vecN<f32>`; element access is `m[col][row]`.
**Rationale:** consistent with column-major intent and both targets' indexing rules.
**Mapping:** direct `m[i]` on WGSL and Slang. **Compatibility:** unchanged spelling, now
normative. **Tests:** column/element golden and CPU-reference comparison.

### D7 - Multiplication convention
**Answer:** column-vector: `A*v = Σ_k c_k*v[k]`; `v*A[j] = Σ_k v[k]*A[k][j]`;
`(A*B)[k] = A*B[k]`. Explicit examples in `LANGUAGE_SPEC.md` §5.1. **Rationale:** avoids
the row/column ambiguity that makes identity-only tests useless. **Mapping:** `*` on both
targets already implements these conventions for square matrices; validated with
non-symmetric CPU reference values. **Compatibility:** previously implicit backend
behaviour; now specified. **Tests:** `shader/matrix_conformance_test.v`.

### D8 - Matrix stride/alignment/size
**Answer:** align `mat2`=8/`mat3`=16/`mat4`=16; column stride 8/16/16; size 16/48/64.
Array stride `roundUp(align,size)`, uniform arrays aligned to 16; struct offsets rounded
up per member, struct aligned to max member (16 in uniform). **Rationale:** WGSL
host-shareable layout gives one algorithm both targets can satisfy. **Mapping:** WGSL native
layout; Slang with explicit column-major flag and reflection validation.
**Compatibility:** host structs must use the Rasm layout, not the V default.
**Tests:** `shader/layout_test.v` for scalars, vec2/3/4, mat2/3/4, arrays, structs, uniform
vs storage.

### D9 - Host-shareable values including `bool`
**Answer:** `i32`,`u32`,`f32`, vectors, square f32 matrices, fixed arrays of those, and
structs/enums of those are host-shareable. `bool` is NOT host-shareable; using it in a
resource struct or stage interface is a compile-time error. **Rationale:** WGSL defines no
portable fixed-width host representation for `bool`; promising one would be a false ABI
guarantee. **Mapping:** frontend diagnostic; no target emitted. **Compatibility:** shaders
that used `bool` fields in resources are rejected (new diagnostic), preserving ABI safety.
**Tests:** negative frontend test.

### D10 - Portable atomic types and operations
**Answer:** `atomic<i32>` and `atomic<u32>`; load, store, exchange, compare-exchange,
add, sub, min, max, and, or, xor. All return the old value except store. Compare-exchange
may fail spuriously and reports `exchanged`. **Rationale:** narrow set with a clean
WGSL mapping; no non-atomic lowering. **Mapping:** `atomicLoad/Store/Exchange/
CompareExchangeWeak/Add/Sub/Min/Max/And/Or/Xor` (all take a pointer to the atomic
location); Slang lowers through the typed `Atomic<T>` API (`.add()`, `.load()`,
`.store()`, …), which compiles to real atomics on both WGSL and SPIR-V.
**Compatibility:** new feature; cannot affect existing shaders. Compare-exchange now
returns an `atomic_cas_result<T>` carrying `old_value` and `exchanged`; no longer
a subset limitation.
**Tests:** `shader/semantics_test.v` (emission on both targets, stage/type rejection).

### D11 - Portable memory orders and scopes
**Answer:** relaxed in Portable Core; `acquire`/`release`/`acq_rel`/`seq_cst` behind the
`atomic_order_strong` capability; scope implied by address space (workgroup or storage);
no subgroup scope. **Rationale:** WGSL §14.5.4 specifies Relaxed for all atomics, so
stronger orders cannot be claimed there; Slang/SPIR-V do implement them.
**Mapping:** WGSL atomics directly (explicit relaxed dropped, stronger rejected);
Slang `Atomic<T>` methods with `MemoryOrder::*`; `atomic_fence` lowers to
`AllMemoryBarrier()` on Slang only. **Compatibility:** stronger-order programs compile
for Slang (previously they emitted invalid code) and are rejected for WGSL with
`RS_ATOM_ORDER`, never weakened. **Tests:** `shader/semantics_test.v` (order lowering,
WGSL rejection, order/operation rules, capability reporting) and
`tools/verify_slang_compute.v` (slangc compiles the ordered output).

### D12 - Barrier visibility
**Answer:** `workgroup_barrier()` = workgroup execution rendezvous + acquire-release
visibility for workgroup memory; `storage_barrier()` = same rendezvous scope + acquire-
release visibility for storage memory; `texture_barrier()` for handle memory (optional).
No device-wide barrier. **Rationale:** matches WGSL §14.5.4/§17.11 exactly. **Mapping:**
WGSL `workgroupBarrier()`/`storageBarrier()`; Slang `GroupMemoryBarrierWithGroupSync()`
and `DeviceMemoryBarrierWithGroupSync()`, both verified to emit matching WGSL/SPIR-V
barriers. **Compatibility:** new feature. **Tests:** golden emission + uniform analysis tests.

### D13 - Barrier uniformity rules
**Answer:** constants, workgroup_id, num_workgroups, workgroup_size and uniform resource
values are uniform; invocation builtins are varying; operations are uniform only if all
operands are; bindings and function calls propagate; uncertain => varying => rejected.
Barriers in divergent branches and early exits before a later barrier are rejected.
**Rationale:** conservative analysis cannot deadlock; WGSL requires uniform control flow
for barriers. **Mapping:** frontend validation independent of target. **Compatibility:**
previously no compute code existed. **Tests:** positive/negative uniformity tests.

### D14 - Host/runtime-only synchronization
**Answer:** queue order, command-buffer dependencies, render graph, pipeline/resource
barriers, semaphores and host fences are host API concerns. A workgroup barrier never
synchronizes other workgroups or dispatches; a shader barrier never makes host reads safe.
**Rationale:** keeps V RFC #39 semantics in the V integration document. **Mapping:** none
in Rasm; documented boundary. **Compatibility:** none. **Tests:** documentation review.

### D15 - Optional capabilities and metadata
**Answer:** named capabilities (`atomic_cas_struct`, `atomic_order_strong`,
`subgroup_scope`, `slang_matrix_components`, `f16_matrix`, `f64_matrix`,
`texture_storage`, `texture_barrier`, `runtime_array`) are
recorded in `ShaderArtifact.required_capabilities`; schema version 3. Missing capability
=> diagnostic naming it, never silent weakening. **Rationale:** "where supported" wording
is banned from portable guarantees. **Mapping:** WGSL path reports no capability for Core
features; Slang atomics/sync use the two named capabilities. **Compatibility:** schema bump
from 1 to 2; consumers should reject unknown versions. **Tests:** artifact test.

## PR #39 companion-spec synchronization

The RFC branch is available locally at `C:\Users\MR\Projects\rfcs-work` on
`rfc-heterogeneous-compute`. Only `rfcs/000-rasmshader-language-spec.md` was
edited; the V-side `039-heterogeneous-compute.md` and the language RFC
`000-rasmshader-language.md` were left untouched. Commit (pushed to
`origin/rfc-heterogeneous-compute` with user approval, updating PR #39):
`1ad613648540bf4ea9c7983a92b0ce74a18546a3` —
"Sync RasmShader companion spec with RasmAra finalized semantics".
The exact diff is saved as `docs/rfc39-companion-sync.patch`. It resolves the
§10/§19 guard contradiction, adds matrix constructors/multiplication, barrier
visibility and uniformity, atomic ordering/scopes, the layout algorithm,
`bool` ABI exclusion, updated conformance requirements, and marks resolved
open questions in §28. The PR #39 companion specification is therefore updated; the V-side integration
RFC was not changed.

## Verification tiers actually reached

Frontend parse/type/semantic: yes. Emitter/golden: yes. `slangc` compile: yes for graphics
and for compute lowering through typed atomics/barriers (`tools/verify_slang_compute.v`).
WGSL validation: yes via naga (`tools/verify_wgsl.v`). WGSL runtime / software emulation:
not performed -> SKIP. Real hardware: existing Vulkan pixel-assert only; no compute hardware
claim.
