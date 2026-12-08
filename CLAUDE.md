# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Automated V8 JavaScript engine builder that compiles V8 into a monolithic static library (`libv8_monolith.a` / `v8_monolith.lib`) for Linux, macOS, and Windows across multiple architectures (x64, ARM64). Uses GitHub Actions for CI/CD and tracks the latest stable Chromium V8 version automatically.

The current V8 version is stored in the `VERSION` file (currently 14.5.201.7).

## Build Pipeline

The build follows four sequential steps, each with `.sh` (Unix) and `.bat` (Windows) variants:

1. **`v8_download`** - Runs `gclient sync` to fetch V8 source at the version in `VERSION`
2. **`v8_compile`** - Generates build files with `gn gen` using platform args from `args/*.gn`, then builds with `ninja -C ./out/release v8_monolith`
3. **`v8_test`** - Compiles and runs V8's hello-world sample against the built library. On Windows it is built with MSVC's `cl.exe` (not the clang-cl that builds V8), and the workflows run it after the archive is uploaded
4. **`archive`** - Packages headers + library into `v8_<OS>_<ARCH>.tar.xz` (Unix) or `.7z` (Windows)

The libraries are made to link next to Skia and Dawn, which have their own abseil and zlib. On Unix `archive.sh` runs `v8_deconflict.sh`, which hides those symbols in the finished library. On Windows that cannot be done to a finished library, so it is done before the build: `args/Windows.gn` has `v8_use_zlib=false`, and `v8_compile.bat` runs `v8_deconflict.ps1 apply`, which puts V8's abseil in the namespace `absl::v8_monolith`. `v8_deconflict.ps1 check` (a workflow step) fails if the library still has a symbol that would clash.

`depot_tools` (git submodule) provides `gclient`, `gn`, and `ninja`.

## CI/CD Workflows

- **`v8-build-test.yml`** - Run by hand (`workflow_dispatch`), with a `platforms` input: `linux`, `macos`, `macos-intel`, `windows`, `windows-arm`. Builds on ubuntu-24.04, macos-latest, macos-15-intel and windows-2022. Uses composite actions in `.github/actions/build-{linux,macos,windows}/`.
- **`v8-release.yml`** - Triggers on `v*` tags. Same build matrix, then uploads the archives to a GitHub release, if every platform built. A tag can have a suffix for a rebuild of the same V8 version (`v14.5.201.7-1`): `VERSION` is read up to the `-`.
- The Windows jobs are pinned to `windows-2022`. `windows-latest` has Visual Studio 2026, which the build action and this V8's `vs_toolchain.py` do not find.
- The Linux job is pinned to `ubuntu-24.04`. The GCC of `ubuntu-latest` (26.04) does not compile this V8: highway asks for a target, `avx10.2-512`, that it no longer has.
- **`v8-version-check.yml`** - Daily cron (1:00 UTC). Queries chromiumdash.appspot.com for latest stable Chromium, extracts V8 version. If new: updates `depot_tools` submodule, writes `VERSION`, commits, tags, and pushes (triggering release).

Use `gh run list` to check CI status after modifying workflow files.

## GN Build Configuration

All platforms share the same core args in `args/{Linux,macOS,Windows}.gn`:
- Release build, monolithic (not component), no i18n, no test features
- Embedded startup data, stripped symbols
- Pointer compression on (V8's default for 64-bit targets), sandbox off (`v8_enable_sandbox=false`), so that an `ArrayBuffer` can use memory the embedder owns. Embedders define `V8_COMPRESS_POINTERS` and not `V8_ENABLE_SANDBOX`
- `cc_wrapper` is set dynamically (ccache on Unix, sccache on Windows)
- `target_cpu` and `v8_target_cpu` are set from detected architecture

## Commit Conventions

Commits follow this pattern (no co-author sign-off):
- `chore(v8): bump to v<version>`
- `chore(depot_tools): update to latest`
