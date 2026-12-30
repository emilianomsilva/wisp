# Testing & Verification

**wisp** targets **Nimony 6.0.0+** with the safety profile defined in `nimony.args` (`--mm:yrc`, `--boundchecks:on`) and module search paths in `nimony.paths`.

## Core Commands

```bash
# Typecheck the public umbrella (contracts + core + widgets)
nimony check --fullCheck src/wisp.nim

# Typecheck the GPU/software backend layer
nimony check --fullCheck src/backends/render_backend.nim

# Compile and run the headless umbrella smoke test
nimony c -r tests/test_package_umbrella.nim
```

## Test Layout
- `tests/test_package_umbrella.nim` — headless end-to-end smoke test (`import wisp`, widget reconciliation, JSON IR parsing, draw command emission).
- `tests/test_conformance.nim` — conformance suites backed by `spec/conformance/*.json`.
- `tests/fixtures/*.ssir.json` — committed JSON screen fixtures.
- `tests/repo_root_helper.nim` — normalizes working directory to the repo root (`wisp.nimble`).

## Static Quality Expectations
- Explicit nilability (`nil T`, `nil pointer`, `nil proc`) everywhere.
- Explicit `{.raises.}` and `ErrorCode` error handling.
- Exhaustive enum `case` statements.
- UTF-8 rune safety across text measurement, editing, and layout.
- All new features include documentation under `docs/`.
