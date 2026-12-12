# RasmShader Language Specification (RasmAra canonical)

- **Language:** RasmShader, abbreviated **Rasm**; source extension `.rasm`.
- **Status:** normative for RasmAra. Compilers MUST report which named subset they implement.
- **Language version reported by the current compiler:** `tier1` (artifact schema 3).
- **Canonical lowering:** Rasm frontend -> typed Rasm AST -> Slang -> target artifact.
- **Restricted lowering:** direct WGSL for the tested common subset only.
- **External proposal kept in sync:** PR #39 companion specification
  `000-rasmshader-language-spec.md` on branch `rfc-heterogeneous-compute`.
- **Not a dependency:** V, the V compiler, V RFC PR #39, RasmAra's host runtime.

Conformance words **MUST**, **MUST NOT**, **SHOULD**, **MAY** are normative. This document
is the normative source for Rasm *semantics* in this repository; `SPEC.md` §4 remains the
RasmAra architecture/roadmap summary and defers semantic questions here. Where a target
cannot implement a required guarantee, the compiler MUST reject that target/profile pair
with a source diagnostic. It MUST NOT emit an approximation that weakens the guarantee.

---

## 1. Evaluation stages

A source is, in order: lexically valid, syntactically valid, semantically valid,
target-compatible, then executable. A compiler MUST NOT claim a later stage from an
earlier one. An artifact describes the compiled interface only; it is not shader IR and
confers no device ownership.

## 2. Numeric rules (unchanged baseline)

- `u32` (and any unsigned integer) arithmetic wraps modulo 2^width. This is normal
  arithmetic and is NOT changed to make indexing safe.
- Signed overflow, division/remainder by zero, and shift counts >= width are **invalid
  program behaviour**; static cases MUST be diagnosed, dynamic cases are erroneous
  execution.
- Floating point follows the target's IEEE-754-like behaviour; no cross-device
  bit-for-bit guarantee. Reassociation/fusion only under explicit `@fast_math`.
- No implicit numeric conversions; `f32(x)`-style explicit constructors only.

An index expression is evaluated with these ordinary rules **first**, then the resulting
value is range-checked. There is no separate checked-integer arithmetic in Portable Core.
Safety comes from performing the range check **before** any byte-offset computation, so a
wrapping multiplication can never turn an out-of-range index into an in-range address. A
checked offset helper is deliberately NOT introduced: it would change general arithmetic
without adding expressive power here (recorded in `DECISIONS.md` D3).

## 3. Indexing and bounds (normative)

### 3.1 Indexable categories

| Category | Length source | Index type | `m[i]` / `a[i]` result |
|---|---|---|---|
| fixed array `array<T,N>` | compile-time `N > 0` | integer (signed or unsigned) | `T` |
| vector `vec2/3/4<T>` | 2/3/4 | integer | scalar `T` |
| matrix `mat2/3/4<f32>` | 2/3/4 columns | integer | column `vecN<f32>` |
| nested array `array<array<T,N>,M>` | outer then inner | integer | inner array / `T` |
| storage runtime array `array<T>` | bound resource length | integer | `T` |
| texture coordinate | **not** an index | `vec2<f32>` (sample) / `vec2<i32>` (load) | texel |

### 3.2 The bounds contract

1. Indexing is zero-based; the valid range is `[0, length)`.
2. A **statically provable** out-of-range access MUST be a compile-time error. Literal
   indices, negative literals, non-integer indices and literal indices >= `N` are always
   diagnosed. A literal of unsigned spelling that wraps to a value outside `[0,N)` is
   diagnosed as out of range, never reinterpreted.
3. A **dynamic** access whose range cannot be proven MUST be guarded by the compiler.
   - Out-of-range **read** yields the zero value of the element type.
   - Out-of-range **write** is discarded.
   - A check MAY be removed only when the compiler proves the access is in range.
   - Validation builds MAY add instrumentation, but instrumentation MUST NOT change
     the result or introduce a barrier-diverging early exit.
4. This is a **program/compiler** contract, not a "shader author must guard" rule.
   User-written guards remain valuable for algorithmic correctness and performance.
   The previous companion-spec wording "dynamic indices MUST be guarded by the program"
   is superseded by this rule (see the discrepancy matrix in `DECISIONS.md`).
5. Runtime-sized arrays are permitted only as a storage resource (top level or final
   struct member). Their length comes from the reflected bound resource (element count
   = bound byte size / element stride); in WGSL the frontend emits `arrayLength`. If a
   resource category provides no queryable length, the access MUST be rejected with
   `RS_BND_UNBOUNDED` rather than silently unchecked. The current `tier1` frontend
   accepts only `array<T,N>` and therefore has no runtime-length path.
6. Compound assignment `a[i] op= rhs` evaluates the index expression, then `rhs`
   (both left-to-right, including any calls), then performs the guarded write. If the
   index is out of range, `rhs` side effects still occur but the write is discarded.
   The index expression is evaluated exactly once; complex index expressions containing
   calls MUST be bound to a `let` first (diagnostic `RS_BND_COMPLEX`) so the guard and
   the access use one value.
7. A simple indexed initializer is lowered to a zero-valued slot plus an `if` around
   the load, so the out-of-bounds load is not executed. An index nested inside a
   larger expression uses a `select` guard: the load is still evaluated (target
   robustness confines it to the bound resource) but its result is discarded when
   out of range. Writes, including compound writes, use an `if` around the single
   memory operation. Guards MUST NOT be lowered to an early `return`, `break`, or
   `continue`. The `select` form is a documented Tier-1 limitation; shader authors
   who need to avoid the load entirely should bind the component to a `let` first.
8. Bounds rules do **not** apply to texture coordinates: sampling, load, mip level and
   out-of-range coordinate behaviour are texture semantics (section 10). WGSL's robust
   buffer access is never relied upon for the *value* of an access — the WGSL spec
   permits an invalid load to return the value of *any* memory location in the bound
   buffer, which would violate rule 3 and can invalidate uniformity analysis near
   `workgroupBarrier`. It is relied upon only for memory *confinement* of the
   documented `select`-guard form; authors who need to avoid the load entirely bind
   the component to a `let` first.

## 4. Memory model (normative)

### 4.1 Spaces

| Space | Access | Shared | Lifetime | Atomics | Sync |
|---|---|---|---|---|---|
| private / function (`let`, `mut`) | R/W | one invocation | invocation | no | none needed |
| `var<workgroup>` | R/W | invocations of **one** workgroup | dispatch of that workgroup | yes (`atomic<...>` declared in workgroup) | `workgroup_barrier()` |
| `var<storage, read>` | R only | all invocations + host buffer | bound resource | no | `storage_barrier()` visibility |
| `var<storage, read_write>` | R/W | all invocations + host buffer | bound resource | yes | `storage_barrier()` visibility |
| `var<uniform>` | R only | all invocations | bound resource | no | none |
| `handle` (texture/sampler) | opaque | all invocations | bound resource | no | `texture_barrier()` (optional) |

Workgroup storage is **not implicitly zero-initialized**. Reading it before a write that
the program can prove happens-before the read is **erroneous execution** (not a zero
value). The compiler MUST NOT invent an initialization. Host initialization of a mapped
buffer is a host/runtime contract, not a Rasm language guarantee.

### 4.2 Data races

A data race is two concurrent accesses to the same memory location from different
invocations where at least one is a non-atomic write and the accesses are not ordered by
a barrier or a happens-before chain through atomics. Cases:

- concurrent reads: not a race.
- concurrent non-atomic writes, or non-atomic read/write: **race -> erroneous execution**;
  no deterministic result is promised.
- atomic operations on an atomic-declared location: not a race.
- mixed atomic and non-atomic access to the same location: **invalid program**; the
  frontend rejects a non-atomic read/write of an `atomic<T>` declaration.
- aliased bindings that overlap writable storage: allowed only when declared access modes
  permit it; overlapping conflicting writes are erroneous execution. The compiler MUST
  preserve declared access modes and MUST NOT introduce write-after-read aliasing.

The compiler cannot detect every runtime race. It MUST NOT claim it can, and MUST NOT
insert synchronization that changes the program's semantics.

### 4.3 Atomic operations (Portable Core)

Types: `atomic<i32>` and `atomic<u32>` only. Operations on `atomic<T>`:

| Rasm op | Result | Portable? |
|---|---|---|
| `atomic_load(p)` | `T`, old value | required |
| `atomic_store(p, v)` | none | required |
| `atomic_exchange(p, v)` | `T`, old value | required |
| `atomic_compare_exchange(p, cmp, v)` | `(old_value: T, exchanged: bool)` | required |
| `atomic_add(p, v)` / `atomic_sub(p, v)` | `T`, old value | required |
| `atomic_min(p, v)` / `atomic_max(p, v)` | `T`, old value | required |
| `atomic_and/or/xor(p, v)` | `T`, old value | required |

- Arguments after the pointer have type `T`; mixed signedness is a compile-time error.
- All operations return the value **before** the operation.
- `compare_exchange` writes `v` only if `old_value == cmp`. It MAY fail spuriously;
  `exchanged == true` guarantees success, `false` means "no store occurred" (not
  necessarily that values differed). Callers needing a guaranteed CAS MUST loop.
- Integer overflow in atomic add/sub follows section 2 (`u32` wraps, signed overflow is
  invalid program behaviour). No atomic op is lowered to a non-atomic sequence.
- Stronger orders, wider atomic types, store-min/store-max, and subgroup atomics are
  optional capabilities, not Portable Core.

### 4.4 Ordering and scopes

**Portable Core exposes relaxed atomics only.** Atomicity (indivisible read-modify-write)
is separate from ordering (when other memory becomes visible) and from execution
synchronization (rendezvous).

- Atomics have no explicit order argument in Portable Core; their guarantee is relaxed.
- `acquire`, `release`, `acq_rel`, `seq_cst` are exposed only behind the named
  `atomic_order_strong` capability. A requested stronger order MUST NOT silently lower
  to relaxed: the Slang target lowers them to `MemoryOrder::*`; the WGSL target has no
  memory-order parameter and rejects any non-relaxed order (explicit `relaxed` is
  accepted and is the default).
- An explicit order must be legal for the operation: a load cannot `release`, a store
  cannot `acquire`.
- `atomic_fence(order?)` is an optional extension: Slang lowers it to
  `AllMemoryBarrier()`, the strongest portable fence, which is never weaker than the
  requested order; WGSL rejects it because WGSL has no fence.
- Scopes are implied by address space: workgroup atomics affect the workgroup; storage
  atomics affect all invocations in the dispatch. There is no explicit scope parameter in
  Portable Core. `subgroup` scope is an optional capability.
- A device-scope atomic does not make arbitrary non-atomic memory visible; visibility is
  provided only by the barriers below.

### 4.5 Barriers

| Rasm intrinsic | Execution scope | Memory space / semantics | Uniformity | WGSL map |
|---|---|---|---|---|
| `workgroup_barrier()` | workgroup | workgroup memory, acquire-release | required | `workgroupBarrier()` |
| `storage_barrier()` | workgroup | storage memory, acquire-release | required | `storageBarrier()` |
| `texture_barrier()` | workgroup | handle memory, acquire-release | required | `textureBarrier()` (capability `texture_barrier`) |

A barrier is an execution rendezvous **and** a memory-visibility operation for its listed
space. It is not an atomic, and an atomic is not a barrier. No portable device-wide
barrier exists inside a dispatch; cross-workgroup phases use separate dispatches and host
dependencies. All three are valid only in compute entry points and functions reachable
from them, and MUST be invoked in uniform control flow (section 6). Slang lowers
`texture_barrier()` to `DeviceMemoryBarrier()`, the closest non-execution memory fence.

## 5. Matrix mathematics, constructors, layout

### 5.1 Logical convention (column-major, column vectors)

A `matN<f32>` is an ordered sequence of N column vectors `c0..c(N-1)`, each `vecN<f32>`.
- `m[i]` returns **column i** (`vecN<f32>`); `m[i][j]` is row j of column i.
- Column-vector convention. For `A` (N×N) and `v = (v0..v(N-1))`:
  `A * v = c0*v0 + c1*v1 + ... + c(N-1)*v(N-1)`.
  Example `A = [[1,2],[3,4]]` (columns `c0=(1,3)`, `c1=(2,4)`), `v=(5,6)`:
  `A*v = (1*5+2*6, 3*5+4*6) = (17, 39)`.
- `v * A` treats `v` as a row vector: `(v*A)[j] = Σ_k v[k]*A[k][j]`.
  With the same `A`, `(5,6)*A = (5*1+6*3, 5*2+6*4) = (23, 34)`.
- `(A*B)[k] = A * (B[k])`; each result column is `A` applied to a column of `B`.
- `A + B`, `A - B` are componentwise; `s * A`, `A * s`, `A / s` scale every component;
  equality is componentwise (no epsilon). `transpose(A)[i][j] = A[j][i]`.
- No implicit transpose, no row-vector default, no "standard matrix multiplication"
  shorthand: the formulas above are normative.

### 5.2 Constructors

- `matN<f32>(s)` -> **diagonal** matrix: diagonal entries `s`, all others `0.0`. Not a
  fill of every component. `mat4<f32>(1.0)` is the identity.
- `matN<f32>(c0, c1, ..., c(N-1))` -> each argument is a `vecN<f32>` column, in order.
- `matN<f32>(a00, a10, ..., a0(N-1), ...)` -> N*N scalars in **column-major** order:
  column 0 first (rows 0..N-1), then column 1, and so on.
- Wrong argument count, wrong component type, or mixing columns and scalars is a
  compile-time error. Both emitters expand the diagonal form explicitly: WGSL has no
  scalar matrix constructor, and Slang/HLSL splats a lone scalar into *every*
  component (`float2x2(2.0)` lowers to `mat2x2(2.0, 2.0, 2.0, 2.0)`), which is not
  Rasm's diagonal meaning. Explicit scalar components and column-vector arguments are
  passed through because Slang maps their order to columns.

### 5.3 Physical layout / ABI (normative algorithm)

Logical column-major does not by itself define bytes. Rasm uses the WGSL-compatible
host-shareable layout algorithm so `wgpu`/`slangc` targets agree:

- Scalars: `bool`,`i32`,`u32`,`f32`: align 4, size 4. `atomic<T>`: align 4, size 4.
- `vec2<T>`: align 8, size 8. `vec3<T>`: align 16, size 12. `vec4<T>`: align 16, size 16.
- Column stride of `matN<f32>` = `roundUp(align(vecN), size(vecN))`: 8 for `mat2`, 16 for
  `mat3` and `mat4`. Size = N × stride: `mat2` 16 (align 8), `mat3` 48 (align 16),
  `mat4` 64 (align 16).
- Array element stride = `roundUp(align(element), size(element))`; array align = element
  align; array size = stride × N. In `uniform`, array align is `roundUp(16, align)` and
  the element stride MUST already be a multiple of 16 (a WGSL uniform constraint); the
  frontend rejects e.g. `array<f32, N>` there.
- Struct: each member at `roundUp(currentOffset, align(member))`; struct align = max
  member align (rounded up to 16 in `uniform`); struct size = `roundUp(end, align)`.
- Nested structs/arrays compose recursively. Runtime arrays are disallowed in `uniform`.
- `@align(n)` raises (never lowers) a member's alignment; `@size(n)` raises its occupied
  size. Both MUST be validated against the space constraints.
- **`bool` is NOT host-shareable.** Using `bool` in a resource struct or stage interface
  is a compile-time error. It remains a logical shader value in private/function space.
  No fixed-width host representation is promised (`DECISIONS.md` D9).

`shader/layout.v` implements this algorithm and `compile_rasm_artifact` can report
computed sizes/strides; the canonical Slang invocation passes
`-matrix-layout-column-major` explicitly instead of relying on `slangc`'s legacy default.

### 5.4 Numerical behaviour

Element types: `mat2/3/4<f32>` in Portable Core; `f16`/`f64` matrices need capabilities.
Precision and NaN/Inf follow section 2. FMA/reassociation only under `@fast_math`.
No promise of bit-identical matrix results across devices or compilers.

## 6. Compute execution, uniformity, synchronization

### 6.1 Execution hierarchy

- `@workgroup_size(x,y,z)` on a `@compute` entry point: x,y,z positive compile-time
  integers. Each dimension and their product MUST satisfy target limits; static
  violations are compile-time errors, device-limit violations are reported by the host.
- Exact types/formulas (all `u32`):
  - `local_invocation_id in [0, workgroup_size)`
  - `global_invocation_id = workgroup_id * workgroup_size + local_invocation_id`
  - `local_invocation_index = lid.z*wg.x*wg.y + lid.y*wg.x + lid.x`
  - `workgroup_id in [0, num_workgroups)`; `num_workgroups` supplied by the host dispatch.
  - Dispatch dimensions are ordered x, then y, then z; linearization is the formula above.
- Zero-sized dispatches are a host/runtime no-op; Rasm defines no invocation in that case.

### 6.2 Workgroup memory

Module-scope `var<workgroup> name: array<T,N>;` (or another fixed-size type). Visible only
to invocations of one workgroup; lifetime is that workgroup's execution. Not zeroed
(section 4.1). Must be fixed-size, fixed-footprint, host-shareable-layout-compatible;
atomics allowed only through `atomic<T>`. Reads before a proven write are erroneous
execution.

### 6.3 Uniformity analysis (conservative, implementable)

A value/condition is classified as:
- **uniform** when derived only from compile-time constants, `workgroup_id`,
  `num_workgroups`, `workgroup_size`, or other uniform values, or from a uniform resource
  value (e.g. `params.count`).
- **varying** when derived from `local_invocation_id`, `global_invocation_id`,
  `local_invocation_index`, `vertex_index`, `instance_index`, `frag_coord`, or any
  function of a varying value.

Propagation: arithmetic/comparisons are uniform only if all operands are uniform; a
`let`/`mut` binding takes the class of the assigned expression; a branch/loop condition
is uniform only if its expression is uniform; a function parameter/result carries its
caller's class. A helper containing a barrier is treated as if the barrier were at the
call site. If the analysis cannot prove uniformity, the construct is classified varying
and a barrier in it is **rejected**. This is deliberately conservative: rejecting a
provably-uniform-but-unrecognised pattern is preferred over accepting a possible deadlock.

Barrier legality:
- A barrier MUST be reached by every active invocation of its workgroup. A barrier in a
  branch whose condition is varying is rejected (`RS_UNIF_DIVERGENT`).
- A `return`, `break`, or `continue` on a path that can skip a later barrier in the same
  function/workgroup is rejected (`RS_UNIF_EARLY_EXIT`). A guard generated for bounds
  checking never introduces such an exit (section 3.2 rule 7).
- `discard` is fragment-only and cannot occur in a compute entry point.

### 6.4 Host/runtime boundary (not Rasm language semantics)

Workgroup barriers and shader atomics order execution **inside one dispatch**. Queue
ordering, command-buffer dependencies, render-graph passes, resource/pipeline barriers,
queue semaphores and host fences/events/readback are host API concerns (RasmAra/V RFC #39
integration), never Rasm language constructs. A host fence is not an in-kernel barrier; a
workgroup barrier does not synchronize other workgroups or dispatches; a shader memory
barrier does not make results safe for arbitrary host reads.

## 7. Portable Core and capabilities

Every feature is exactly one of: (1) Portable Core, (2) named optional capability,
(3) explicitly non-portable target extension, (4) unsupported.

| Feature | Class | WGSL path | Slang path (current) |
|---|---|---|---|
| scalars/vectors/arrays/structs, fixed indexing guards | Core | emitted + guarded | emitted |
| column-major mat2/3/4, constructors, mul, transpose | Core | expanded explicitly | `-matrix-layout-column-major` + pass-through |
| `atomic<i32/u32>` relaxed ops | Core | `atomic*` builtins (pointer argument) | `Atomic<T>` methods → real atomics on WGSL and SPIR-V |
| `workgroup_barrier` / `storage_barrier` | Core | `workgroupBarrier()` / `storageBarrier()` | `GroupMemoryBarrierWithGroupSync()` / `DeviceMemoryBarrierWithGroupSync()` |
| runtime-sized storage arrays with `arrayLength` | Core | `arrayLength` guard | `RWStructuredBuffer` + `_rasm_len` helper |
| CAS result struct | Capability | `atomicCompareExchangeWeak` result (inferred) | old value only; result fields rejected |
| strong memory orders (`atomic_order_strong`) | Capability | rejected (`RS_ATOM_ORDER`) | `MemoryOrder::*` |
| `atomic_fence` | Capability | rejected (no WGSL fence) | `AllMemoryBarrier()` |
| subgroup scope | Capability | `subgroup*` builtins + `enable subgroups;` | `Wave*` intrinsics; no `subgroup_barrier` |
| `f16` matrices | Capability | `matNxN<f16>` + `enable f16;` | `halfNxN` |
| `f64` matrices | Capability | not emitted | not emitted |
| storage textures + `texture_store` | Capability | `textureStore` | `RWTexture2D.Store` |
| `bool` in ABI | Prohibited | rejected | rejected |

A target advertising Portable Core MUST implement every Core guarantee. A valid Rasm
program requiring an unavailable capability MUST be rejected with a source-level
diagnostic naming the missing capability; the requirement is recorded in
`ShaderArtifact.required_capabilities` (schema 3). The compiler MUST NOT silently drop,
emulate, or weaken an operation. Direct WGSL is a subset path: features absent from its
tested subset are routed through Slang or rejected for `.wgsl` with an explicit diagnostic.

## 8. Compiler phases and diagnostics

Lex -> parse -> name/resolution -> type check -> stage/resource check -> capability check
-> typed AST -> emitter -> artifact. Diagnostics use `rasm: line N, col M: ...` with a
stable `RSxxxx` code where feasible. Errors from Slang are mapped back when source
locations survive lowering. `compile_rasm`, `compile_rasm_artifact`, `compile_rasm_modules`
and `rasmc` all use the same AST and validation path. Legacy `lex()`/`transpile()` remain
compatibility helpers and are not compilation paths.

## 9. Conformance tiers (report separately; never conflate)

1. frontend parse/type/semantic tests, 2. emitter/golden tests, 3. `slangc` compile
validation, 4. WGSL validator/runtime, 5. software/emulated execution, 6. real hardware.
This repository currently provides tiers 1-3; WGSL validator and hardware tiers are
reported as SKIP unless a tool/device is actually executed.
