# Testing & Verification

**wisp** targets **Nimony 6.0.0+** with the safety profile defined in `nimony.args` (`--mm:yrc`, `--boundchecks:on`) and module search paths in `nimony.paths`. Apps located under `/home/emiliano/github` can also use the shared `/home/emiliano/github/nimony.paths` (`wisp/src`, `wisp/pkgs/wisp-lucide-icons/src`) without `-p:` flags or copying code.

## Core Commands

```bash
# Typecheck the public umbrella (contracts + core + widgets)
nimony check --fullCheck src/wisp.nim

# Typecheck the backend layer
nimony check --fullCheck src/backends/render_backend.nim

# Typecheck the canonical runnable app and LLM template
nimony check --fullCheck src/app/wisp_showcase.nim
nimony check --fullCheck templates/llm_app.nim

# Canonical gate (must pass before commit)
nimony c -r tests/test_package_umbrella.nim

# UI catalog/theme/schema lint
nimony c -r tools/ui_lint.nim
```

## Active Verification Matrix

These are the maintained tests for the current Nimony 6 codebase (all pass on Linux; runtime/template modules also pass Windows cross-checks):

| Area | Command |
|---|---|
| Public umbrella smoke | `nimony c -r tests/test_package_umbrella.nim` |
| UI kit golden render | `nimony c -r tests/test_ui_kit_golden.nim` |
| Kit interactions (motion/scrim/table) | `nimony c -r tests/test_ui_kit_interactions.nim` |
| 17 theme packs gallery | `nimony c -r tests/test_theme_gallery.nim` |
| TUI cell/ANSI/diff/attributes + NO_COLOR | `nimony c -r tests/test_tui_render.nim` |
| Render fallback (GPU/software/lazy 3D/VBO/image cap) | `nimony c -r tests/test_render_fallback.nim` |
| App icon assets/parsing | `nimony c -r tests/test_app_icon.nim` |
| Linux desktop integration (.desktop + icons) | `nimony c -r tests/test_desktop_integration.nim` |
| Runtime memory metrics/trim | `nimony c -r tests/test_runtime_metrics.nim` |
| Boot memory budget | `nimony c -r tests/test_boot_memory.nim` |
| Runtime state store | `nimony c -r tests/test_runtime_state.nim` |
| All app-controller state roundtrips + window helpers | `nimony c -r tests/test_app_state_persistence.nim` |
| Universal runtime (theme cache/file reload/pack priority/window controls) | `nimony c -r tests/test_runtime_universal.nim` |
| Text `evChange` payloads | `nimony c -r tests/test_text_change_payload.nim` |
| Markdown/Typst editor preview + live update | `nimony c -r tests/test_editor_preview.nim` |
| Typst subset transformer | `nimony c -r tests/test_editor_typst.nim` |
| Syntax highlighting lexers + incremental cache | `nimony c -r tests/test_syntax_highlight.nim` |
| Software raster fast-path correctness | `nimony c -r tests/test_software_raster_fastpath.nim` |
| Benchmark copy text | `nimony c -r tests/test_benchmark_copy.nim` |
| Media loaders (glTF/GLB/GIF) | `nimony c -r tests/test_media_loaders.nim` |
| UI lint (schema/parser/assets/catalog) | `nimony c -r tools/ui_lint.nim` |

### TUI PTY smoke

```bash
nimony c src/app/tui_playground_main.nim -o:build/tui_playground
python3 tools/tui_pty_smoke.py build/tui_playground
```

Spawns the real TUI runtime under a PTY, verifies ANSI/kit output, sends navigation input and Ctrl+C, and checks clean exit.

### Headless snapshot loop (LLM-friendly visual iteration)

```bash
nimony c -r src/app/ui_snapshot_main.nim build/ui_snapshot.ppm
# optional: build/ui_snapshot.ppm light
```

### Benchmarks

```bash
# Headless micro-benchmarks (startup, staged RAM, yrc heap, reconcile/layout,
# draw emit, TUI render, software raster, 2D/3D scenes, theme parsing)
WISP_SHOWCASE_BENCH=1 nimony c -r src/app/wisp_showcase.nim

# Live showcase benchmark (2 s / 120 frames; prints startup/RAM/VRAM/fps)
WISP_SHOWCASE_AUTOBENCH=1 nimony c -r src/app/wisp_showcase.nim
WISP_BACKEND=software WISP_SHOWCASE_AUTOBENCH=1 nimony c -r src/app/wisp_showcase.nim

# Universal runtime benchmark for any runWispApp app
WISP_AUTOBENCH=1 nimony c -r src/app/kit_playground_main.nim
```

Metrics are environment-dependent; record the backend, window size and layout/commit when comparing numbers.

### Windows cross-target checks

```bash
for f in \
  src/backends/platform_win32.nim \
  src/backends/platform_native.nim \
  src/backends/render_backend.nim \
  src/backends/win32_gl.nim \
  src/backends/pty_win32.nim \
  src/app/runtime_metrics.nim \
  src/app/runtime_state.nim \
  src/app/wisp_runtime.nim \
  src/app/wisp_showcase.nim \
  templates/llm_app.nim; do
  nimony check --fullCheck --os:windows "$f"
done
```

CI runs the equivalent subset on every push/PR (`.github/workflows/ci.yml`).

## Test Layout
- `tests/test_package_umbrella.nim` — headless end-to-end smoke test (`import wisp`, widget reconciliation, JSON IR parsing, draw command emission).
- `tests/test_conformance.nim` / `tests/test_contracts.nim` — legacy conformance/audit tooling (see known legacy failures below).
- `tests/fixtures/*.ssir.json` — committed JSON screen fixtures.
- `tests/repo_root_helper.nim` — normalizes working directory to the repo root (`wisp.nimble`).

## Known Legacy Test Debt

Several pre-Nimony-6 test/tooling files still use removed stdlib APIs (`staticRead`, old `mock_backends` capture patterns, missing imports, old JSON access) and are **not** part of the active suite or CI. They are tracked as pre-existing debt, unrelated to the 0.2.0 features:
- `tests/test_document_widget.nim`, `tests/test_software_render.nim`, `tests/test_phase9_typography_bidi.nim`, `tests/test_textarea_decorations.nim`, `tests/test_current_line_highlight.nim`, `tests/test_audit_fixes.nim`, `tests/test_motion_and_overlays.nim`, `tests/test_phase9_showcase.nim`, `tests/test_contracts.nim`, `tests/test_conformance.nim` and audit tooling (`tools/audit/module_index.nim`, `drift_checks.nim`) still need migration.
- Fixed during 0.2.0 cleanup: `tests/mocks/mock_backends.nim` closure capture and `tests/test_media_loaders.nim` imports/raises.

## Static Quality Expectations
- Explicit nilability (`nil T`, `nil pointer`, `nil proc`) everywhere.
- Explicit `{.raises.}` and `ErrorCode` error handling.
- Exhaustive enum `case` statements.
- UTF-8 rune safety across text measurement, editing, and layout.
- All new features include documentation under `docs/` and active tests where practical.
