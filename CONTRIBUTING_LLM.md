# Contributing Guide (Human & LLM Agents) — wisp

**wisp** is a native compiled GUI library targeting **Nimony (Nim 3) 6.0.0+**.

## Core Directives
1. Always use `codegraph` MCP to understand code before reading files directly.
2. Keep changes memory-safe, simple, fast, and cross-compilable.
3. Document every new feature accordingly.

## Scope
- **Pure native Nimony GUI library**: `src/contracts/`, `src/core/`, `src/widgets/`, `src/backends/`, `src/app/`, `src/wisp.nim`.
- **Native widget JSON schema retained**: Keep `spec/*.json`, `src/core/ir_loader*.nim`, `src/widgets/ir_hydrate.nim`, and `tests/fixtures/*.ssir.json` compatible with external repos.

## Nimony 6.0.0+ Coding Rules
- Config: `nimony.args` (`--mm:yrc`, `--boundchecks:on`) and `nimony.paths`.
- Explicit nilability (`nil T`, `nil pointer`, `nil proc`); bind locals before using fields across checks.
- Explicit `{.raises.}` and `ErrorCode` (never `CatchableError` or `.msg`).
- Use `std/syncio.slurp` (not `staticRead`), `std/syncio` for `echo`/`writeFile`/`File`, `std/dirs` + `std/paths.path(...)` for directory ops, `std/monotimes.getMonoTime` for timing.
- Use `toLowerAscii` and `&` string concatenation (no `std/strformat`).
- Always verify touched modules with `nimony check --fullCheck <module>` and run `nimony c -r tests/test_package_umbrella.nim`.
