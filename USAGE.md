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

## Optional dependency: harfara

Text rendering requires harfara. Until it is published on vpm, install from git:

```sh
v install --git https://github.com/harfara/harfara
```

## CI

GitHub Actions runs `v fmt -l`, `v vet`, `v test` on Windows/Linux/macOS. See `.github/workflows/ci.yml`.