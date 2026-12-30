# AGENTS.md — wisp (Nimony 6.0.0+)

**wisp** is a native compiled GUI library targeting **Nimony (Nim 3) 6.0.0+**.

## Core Directives (mirrored from `.agents/AGENTS.md`)
1. Use `codegraph` MCP to understand the codebase before reading files directly.
2. Ensure memory safety, code simplicity, fast execution, and cross-compilation.
3. Document every new feature accordingly.

## Scope & Architecture
- **Target**: Nimony `6.0.0+` only (`nimony.args`: `--mm:yrc --boundchecks:on`; paths in `nimony.paths`).
- **Native widget JSON schema retained**: `spec/*.json`, `src/core/ir_loader*.nim`, `src/widgets/ir_hydrate.nim`, and `tests/fixtures/*.ssir.json` stay maintained for external repository integration.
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
- Always run `nimony check --fullCheck` on touched modules and `nimony c -r tests/test_package_umbrella.nim` after changes.
