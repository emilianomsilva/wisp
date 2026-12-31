# AGENTS.md — wisp (Nimony 6.0.0+)

**wisp** is a native compiled GUI library targeting **Nimony (Nim 3) 6.0.0+**.

## Core Directives (mirrored from `.agents/AGENTS.md`)
1. Use `codegraph` MCP to understand the codebase before reading files directly.
2. Ensure memory safety, code simplicity, fast execution, and cross-compilation.
3. Document every new feature accordingly.

## Scope & Architecture
- **Target**: Nimony `6.0.0+` only (`nimony.args`: `--mm:yrc --boundchecks:on`; paths in `nimony.paths`; downstream apps under `/home/emiliano/github` resolve Wisp via the shared `/home/emiliano/github/nimony.paths` without `-p:` flags or copies).
- **C headers**: keep STB implementations compiled from `src/vendor/stb_truetype_impl.c` / `src/vendor/stb_image_impl.c` using module-relative `${path}` compile/header directives; do not reintroduce `{.passC: "-Isrc/vendor".}` or require app-local `vendor/` symlinks.
- **Native widget JSON schema retained**: `spec/*.json`, `src/core/ir_loader*.nim`, `src/widgets/ir_hydrate.nim`, and `tests/fixtures/*.ssir.json` stay maintained for external repository integration.
- **Universal app defaults**: new apps should use `runWispApp` (or `runWispTuiApp`) from `src/app/wisp_runtime.nim` so state persistence, `runtimeTheme` cache/hot reload, `docHosts`, `termHosts`, native popups, `rtWindowControls`, idle skip/reclaim and trim are inherited automatically.
- **Layer isolation**:
  - `src/contracts/` — pure value types (zero OS/C imports)
  - `src/core/` — deterministic headless engine (no display/GPU/FFI)
  - `src/widgets/` — declarative widget engine (imports contracts + core)
  - `src/backends/` — OS/GPU/font/FFI adapters only
  - `src/app/` — demo applications
  - `src/wisp.nim` — public umbrella (contracts + core + widgets only)

## Nimony 6.0.0+ Rules
- Explicit nilability (`nil T`, `nil pointer`, `nil proc`); bind locals before using fields across checks.
- Explicit `{.raises.}` and `ErrorCode` (never `CatchableError` or `.msg`).
- Use `std/syncio.slurp` for compile-time file reads (not `staticRead`).
- Use `std/syncio` for `echo`/`writeFile`/`File`; `std/dirs` + `std/paths.path(...)` for `createDir`/`setCurrentDir`; `std/monotimes.getMonoTime` for timing.
- Use `toLowerAscii` and `&` string concatenation (no `std/strformat`).
- Never leave `TODO`s, stubs, or unverified code.
- Always run `nimony check --fullCheck` on touched modules and `nimony c -r tests/test_package_umbrella.nim` after changes; keep docs in `docs/` (including `TESTING.md` matrix and `CHANGELOG.md`) in sync.
