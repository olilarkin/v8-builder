# Build V8 Monolith Library with GitHub Actions

![Build Status](https://github.com/kuoruan/libv8/actions/workflows/v8-build-test.yml/badge.svg)
![Release Status](https://github.com/kuoruan/libv8/actions/workflows/v8-release.yml/badge.svg)
![Version Check Status](https://github.com/kuoruan/libv8/actions/workflows/v8-version-check.yml/badge.svg)


## File Structure

```
.
├── VERSION           # Current V8 version
├── archive.bat       # Archive V8 library for Windows
├── archive.sh        # Archive V8 library for Linux and macOS
├── args
│   ├── Linux.gn      # GN args for Linux
│   ├── Windows.gn    # GN args for Windows
│   └── macOS.gn      # GN args for macOS
├── v8_compile.bat    # Compile V8 library for Windows
├── v8_compile.sh     # Compile V8 library for Linux and macOS
├── v8_deconflict.ps1 # Keep the Windows library's abseil apart from Skia's and Dawn's
├── v8_deconflict.sh  # The same for Linux and macOS, and zlib
├── v8_download.bat   # Download V8 source code for Windows
├── v8_download.sh    # Download V8 source code for Linux and macOS
├── v8_test.bat       # Test V8 library for Windows
└── v8_test.sh        # Test V8 library for Linux and macOS
```

## Build Configuration

The libraries for all platforms are built with pointer compression, which is V8's default for 64-bit targets, and without the sandbox (`v8_enable_sandbox=false`). A program that uses them defines `V8_COMPRESS_POINTERS` and does not define `V8_ENABLE_SANDBOX`.

The sandbox is off because of what it does to `ArrayBuffer`: with it, a buffer's memory has to be inside the sandbox, so a program cannot give a script its own memory (audio samples, an image, a mapped GPU buffer) without copying it. `v8::ArrayBuffer::NewBackingStore(data, ...)` with memory from elsewhere is a fatal error in a sandboxed V8.

The macOS libraries are built for macOS 12 and later, which is V8's own setting (`mac_deployment_target`).

## Using the Windows Library

`v8_Windows_x64.7z` and `v8_Windows_arm64.7z` hold V8's headers, `v8_monolith.lib` and the GN arguments it was built with (`gn-args_Windows.txt`).

V8 is built with clang-cl, but against Microsoft's C++ standard library (`use_custom_libcxx=false`) and not the libc++ that Chromium bundles. Parts of V8's API take and return standard library types (`v8::platform::NewDefaultPlatform()` returns a `std::unique_ptr`), and those only link when the program uses the same standard library as V8. So the library can be used from MSVC as well as from clang-cl. It is built with Visual Studio 2022 and needs that version or a later one.

A program that links it has to:

- use the static release C runtime: `/MT`, or `CMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded` in CMake. That goes for its debug configuration too, since the linker refuses to mix runtimes.
- define `V8_COMPRESS_POINTERS`, and not `V8_ENABLE_SANDBOX`: see below. V8 stops at startup when the program and the library disagree.
- be compiled as C++20, with `/Zc:__cplusplus` for MSVC.
- link `advapi32.lib`, `dbghelp.lib`, `winmm.lib` and `ws2_32.lib`.

`v8_test.bat` builds V8's hello-world sample this way with `cl.exe`, and the workflows run it for x64.

### Next to Skia and Dawn

Skia and Dawn have their own copies of abseil and zlib, and two copies with the same symbol names cannot be linked into one program. The Windows library is built so that there are none in common:

- without zlib (`v8_use_zlib=false`). V8 only uses it for an experimental flag.
- with its abseil in a namespace of its own, `absl::v8_monolith` (`v8_deconflict.ps1 apply`, before the build). `v8_deconflict.ps1 check` fails a build whose library has an abseil symbol outside that namespace, or a zlib symbol.

The Linux and macOS libraries get there another way: `v8_deconflict.sh` hides those symbols in the finished library, which the Windows object format has no means for.

## Custom Version Build

- Fork this repository.
- Modify the `VERSION` file to change the V8 version. (All versions can be found [here](https://chromium.googlesource.com/v8/v8.git/+refs))
- Commit and push to GitHub.
- Wait for the test build to complete.
- Tag the commit with the version number(prefixed with `v`) and push to GitHub.
- Wait for the release to complete.

### Build Old Versions

**Note**: Usually, we can only build the versions within the last year.

 - The old versions may not be compatible with the latest tools.
 - The old versions may require old version of toolchains, which may not be available in the latest systems.

If you want to build an old version, you may need to modify the build scripts and use the old version of `depot_tools` and other tools.

### Find the Match `depot_tools` Version

You can find the match `depot_tools` version for the V8 version in the `DEPS` file in the V8 source code.

For example, the `depot_tools` version for V8 version `10.6.1` is git revision: `0ba2fd429dd6db431fcbee6995c1278d2a3657a0`.

If there is no `depot_tools` version in the `DEPS` file, you can find the `depot_tools` version by the release date of V8 version.

For example, the V8 version `10.6.1` was released on `2022-07-22`, so you can find the `depot_tools` version around this date.

Check the `depot_tools` git log to find the match version. [commit log](https://chromium.googlesource.com/chromium/tools/depot_tools.git/+log/refs/heads/main)

Find the commit that is close to the release date of the target V8 version.

Once you find the match `depot_tools` version, you can checkout the version by the following command:

```bash
# make sure you have `git` installed
git submodule update --init

cd depot_tools
git checkout 0ba2fd429dd6db431fcbee6995c1278d2a3657a0
```

### Find the Match `python` Version

The `depot_tools` may require a specific version of `python`. You can find the required version in the `depot_tools` README file.

### Modify the Build Scripts

The `gclient`, `gn`, `ninja` and other tools may have different arguments or behaviors in the old versions.

The `v8_download`, `v8_compile` as well as other scripts may need to be modified.
