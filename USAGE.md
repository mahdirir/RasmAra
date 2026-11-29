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

wgsl := shader.compile_rasm(rasm_source, .wgsl) or {
	eprintln(err.msg()) // "rasm: line N, col M: ..." for source errors
	return
}
```

The supported subset is SPEC.md §4: structs with WGSL attributes,
`@vertex`/`@fragment` functions, `let`/`mut`, assignment, `return`, vector
constructors, arithmetic with comparisons, braced `if`/`else`, and explicit
`f32(x)`-style casts. Use `.slang` as the target for HLSL-like Slang; verify
it with `v run tools/verify_slang.v` (Vulkan SDK `slangc`). No implicit
conversions (except explicit casts), pointers, loops or textures yet.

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
v -d wgpu_native -cflags "-D RASMARA_WGPU_NATIVE -I<$WGPU_NATIVE_DIR/include> -L<$WGPU_NATIVE_DIR/lib> -lwgpu_native" examples/wgpu_device.v

# native Vulkan (vsl.vulkan + Vulkan SDK)
v -d vulkan_native -cflags "-I<$VULKAN_SDK/Include>" examples/vulkan_backend_device.v
```

`wgpu_native.dll` must be on `PATH` for the wgpu build. Without the flags the
same APIs remain available and report that native support was not linked in.

## Verification

```sh
v run tools/verify_shader_targets.v   # WGSL/GLES/HLSL/MSL dialects compile
v run tools/verify_wgpu.v             # wgpu-native adapter/device
v run tools/verify_wgpu_backend.v     # RasmAra WgpuBackend
v run tools/verify_vulkan.v           # standalone offscreen render + readback + pixel assert
v run tools/verify_vulkan_render.v   # the same path through rasmara.backend
v run tools/verify_vulkan_backend.v   # RasmAra VulkanBackend
```

Tools skip with exit 0 when their optional SDK/library is unavailable.

Web builds are currently blocked by V 0.5.2: `v -cc emcc -os browser` and
`v -cc emcc -os wasi` both report "unsupported target OS", and `-b wasm` uses
the SSA backend which cannot link sokol C code. Shader dialects (WGSL/GLES)
still compile and are checked by `verify_shader_targets`.

## CI

GitHub Actions runs `v fmt -l`, `v vet`, `v test` on Windows/Linux/macOS. See `.github/workflows/ci.yml`.