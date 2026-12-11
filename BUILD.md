# Building LARPDEV

LARPDEV is a Rust workspace. The pinned toolchain is in `rust-toolchain.toml`.

## Requirements

- Windows 10 or 11, x64.
- Rust 1.98.1 with the `x86_64-pc-windows-msvc` target.
- Visual Studio 2022 Build Tools with the MSVC toolchain and a Windows SDK.
- A DirectX Shader Compiler (`dxc.exe`) if you rebuild shader translations.
  The release package uses the shader replacement files shipped with the
  upstream runtime package for parity; a source build can use its own.

## Build

From an x64 Native Tools shell, or after importing `vcvars64.bat`:

```powershell
cargo build --release -p larp -j 4
```

The program is `target\release\larp.exe`. It needs the title's runtime folder
and the proprietary components you supply (DLSS/FSR/Streamline, Agility SDK).

## Reproducible release build

Set the build name and the exact source commit before building:

```powershell
$env:LARP_BUILD = 'larpdev-v1.0.0-nv'
$env:LARP_COMMIT = (git rev-parse HEAD)
cargo build --release -p larp -j 4
```

`LARP_BUILD` appears in the log header, the window caption, and the log's
build line. `LARP_COMMIT` is embedded as the source commit; the build script
falls back to `git rev-parse --short=12 HEAD` when the variable is unset.

## Verify

```powershell
.\target\release\larp.exe --version
Get-FileHash .\target\release\larp.exe -Algorithm SHA256
```

The first lines of the run log also print the build name, the source commit,
and the executable's SHA-256.

## License

LARPDEV is licensed under GPL-3.0. See `LICENSE`. It is based on
[LarpCity](https://github.com/larpcity/larp); upstream copyright notices are
preserved. No game files or proprietary DLLs are part of this repository.
