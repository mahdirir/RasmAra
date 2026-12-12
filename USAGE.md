# USAGE.md - RasmAra

## Build

```sh
v .            # type-check the library
v test .       # run tests
v fmt -w .     # format
v vet .        # vet
```

## Install locally

```sh
v install --local .    # from the repo root
```

## RasmShader (Tier 1)

```v
import rasmara.shader

fn compile(rasm_source string) string {
	wgsl := shader.compile_rasm(rasm_source, .wgsl) or {
		eprintln(err.msg()) // "rasm: line N, col M: ..." for source errors
		return ''
	}
	return wgsl
}
```

The implemented Tier-1 subset is described in SPEC.md §4 and includes structs
with WGSL attributes, `@vertex`/`@fragment` functions, `let`/`mut`, assignment,
`return`, vector constructors, arithmetic with comparisons, braced `if`/`else`,
explicit `f32(x)`-style casts, `for` ranges / `for cond`, `enum` + `match`,
`array<T,N>`, `texture2d<T>`/`sampler` with `@group`/`@binding`, and `import`/
`pub`/`export` module composition. No implicit conversions (except explicit
casts) and no pointers. The implemented compute subset includes
`@workgroup_size` with static limits, compute builtins, `var<workgroup>`,
`var<storage, read|read_write>` (including runtime-sized arrays), relaxed
atomics and barriers with uniformity validation; WGSL and Slang text lowering
are tested but no target execution is claimed. Compare-exchange result structs
and stronger memory orders remain gated capabilities. Use `.slang` for HLSL-like
Slang and verify it
with `v run tools/verify_slang.v` (optional Vulkan SDK `slangc`).

To get generated code and a versioned description of the shader interface in
one call, without a device or external tool:

```v
import rasmara.shader

fn describe(src string) {
	code, artifact := shader.compile_rasm_artifact(src, .wgsl) or {
		eprintln(err.msg())
		return
	}
	println(code.len)
	for e in artifact.entry_points {
		println('${e.name}: ${e.stage}')
	}
}
```

`artifact_schema_version` (3) and `rasm_language_version` (`tier1`) describe the
contract and the implemented language tier. The artifact also reports
`required_capabilities`, compute `workgroup_size` and computed resource layouts;
a consumer must reject capabilities it does not implement. `parse_diagnostic(err.msg())` turns
`rasm: line N, col M: ...` errors into `ShaderDiagnostic` values. Slang users can
adapt `slangc` reflection with `SlangReflection.to_artifact(.spirv)`.

## Reusable compiler without the graphics runtime

`examples/independent_shader_consumer.v` is a standalone program that imports
only `rasmara.shader` and `os`, reads a `.rasm` file and emits both WGSL and
Slang. It creates no device, window, renderer or scene:

```sh
v run examples/independent_shader_consumer.v testdata/simple.rasm
v run tools/verify_independent_consumer.v   # builds it with ONLY shader sources copied
```

`tools/rasmc.v` is the standalone command interface:

```sh
v run tools/rasmc.v --input testdata/simple.rasm --target wgsl --output out.wgsl
v run tools/rasmc.v --version
```

Neither path requires `slangc`; Slang lowering is text generation. Only the
optional binary compilation/reflection tools need an external compiler.

## Language semantics and capabilities

`LANGUAGE_SPEC.md` is normative and `DECISIONS.md` records the finalized
decisions. The implemented Tier-1 subset is conservative:

- Fixed arrays, vectors and matrices use compiler-emitted bounds guards on
  dynamic accesses: out-of-range reads produce the element zero value and writes
  are discarded. Guards never lower to an early return, so barrier participation
  is preserved. Literal out-of-range, negative and non-integer indices are
  compile-time errors. Complex indices containing calls must be bound to a `let`.
- `matN<f32>(s)` is a diagonal (scaled identity) matrix; explicit scalars are
  column-major and explicit columns are accepted in order. WGSL expands both
  forms; the Slang path uses the scalar form with `-matrix-layout-column-major`
  set explicitly. `m[i]` returns column `i`; `m[i][j]` an element.
- `atomic<i32/u32>` supports relaxed load/store/exchange/add/sub/min/max/and/or/xor
  on both WGSL (pointer-taking builtins) and Slang (`Atomic<T>` methods).
  Compare-exchange returns a result struct (`atomic_cas_struct` capability)
  on WGSL; on Slang it yields the old value and result fields are rejected.
  An optional memory order can follow the operands: `relaxed` on both targets,
  stronger orders (`acquire`/`release`/`acq_rel`/`seq_cst`) on Slang behind
  `atomic_order_strong`.
  `workgroup_barrier()`/`storage_barrier()` require uniform control flow;
  divergent barriers and exits before a later barrier are rejected. No
  device-wide barrier exists.
- `bool` is not host-shareable; workgroup memory is not zero-initialized and has
  no initializer. Runtime-sized storage arrays are guarded with `arrayLength` on
  WGSL and lowered to structured buffers on Slang. Explicit-component matrix
  constructors lower on Slang too, column-major matching WGSL.

```sh
v test shader/semantics_test.v       # bounds, atomics, barriers, uniformity
v test shader/matrix_conformance_test.v  # non-symmetric CPU reference + goldens
v test shader/layout_test.v          # matrix/array/struct ABI
```

## Optional toolchain dependencies

- `slangc` (Vulkan SDK or scoop Vulkan): only for compiling emitted Slang to
  SPIR-V/WGSL/DXIL and for reflection. `shader.slangc_available()` reports it;
  verification tools skip with exit 0 when it is absent.
- `sokol-shdc`: only for `tools/verify_shader_targets.v` (GLSL/WGSL/HLSL/MSL
  dialect checks of the checked-in `.glsl` shaders).
- WGSL validators: not required; none is installed by default.

Ordinary builds, tests and examples need none of these.

## Optional dependency: harfara

Text rendering requires harfara. Until it is published on vpm, install from git:

```sh
v install --git https://github.com/harfara/harfara
```

## Running examples

```sh
v run examples/lit3d.v            # forward PBR
v run examples/shadow3d.v         # shadowed PBR (light 0 casts shadows)
v run examples/deferred.v         # deferred shading + texture-based IBL
v run examples/game.v             # playable coin-chase demo (controls in README)
```

Set `RASMARA_ENV_HDR=<file.hdr>` to replace the generated IBL environment with
a Radiance RGBE equirectangular image.

The game demo accepts `RASMARA_FONT=<file.ttf>` for text metrics; no font file
is needed to run it. Its HUD glyphs use a built-in bitmap font because the
shipped text module has no draw primitive. CI currently runs `v fmt -l`, `v vet`
and `v test` only; it does not build examples.

Each example opens a window; closing it exits cleanly. If an assertion dialog
appears, sokol rejected a call — build a diagnostic with a file logger to see
the validation message (GUI apps have no stderr on Windows).

## Native backends (optional build flags)

```sh
# wgpu-native: set WGPU_NATIVE_DIR to a release dir (include/, lib/)
v -d wgpu_native \
  -cflags "-D RASMARA_WGPU_NATIVE -I<$WGPU_NATIVE_DIR/include> -L<$WGPU_NATIVE_DIR/lib> -lwgpu_native" \
  examples/wgpu_device.v

# native Vulkan (vsl.vulkan + Vulkan SDK)
v -d vulkan_native -cflags "-I<$VULKAN_SDK/Include>" examples/vulkan_backend_device.v
```

`wgpu_native.dll` must be on `PATH` for the wgpu build. Without the flags the
same APIs remain available and report that native support was not linked in.

## Verification

```sh
v run tools/verify_shader_targets.v        # WGSL/GLES/HLSL/MSL dialects compile
v run tools/verify_slang.v                 # emitted Slang compiles with slangc
v run tools/verify_slang_compile.v         # Slang targets + reflection JSON
v run tools/verify_independent_consumer.v  # compiler reuse with no graphics runtime
v run tools/rasmc.v --version              # standalone compiler CLI
v run tools/verify_wgpu.v                  # wgpu-native adapter/device
v run tools/verify_wgpu_backend.v          # RasmAra WgpuBackend
v run tools/verify_vulkan.v                # standalone offscreen render + readback + pixel assert
v run tools/verify_vulkan_render.v        # the same path through rasmara.backend
v run tools/verify_vulkan_backend.v        # RasmAra VulkanBackend
```

Tools skip with exit 0 when their optional SDK/library is unavailable.

Web builds are currently blocked by V 0.5.2: `v -cc emcc -os browser` and
`v -cc emcc -os wasi` both report "unsupported target OS", and `-b wasm` uses
the SSA backend which cannot link sokol C code. Shader dialects (WGSL/GLES)
still compile and are checked by `verify_shader_targets`.

## CI

GitHub Actions runs `v fmt -l`, `v vet`, `v test` and the shader verifiers on
Windows/Linux/macOS. See `.github/workflows/ci.yml`.