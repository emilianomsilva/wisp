# PROGRESS.md — wisp Session Handoff

- **Project**: `wisp`
- **Compiler**: Nimony `6.0.0 [linux; amd64]` (`nimony.args`: `--mm:yrc`, `--boundchecks:on`; shared `/home/emiliano/github/nimony.paths` works for apps under `/home/emiliano/github`)
- **Release**: **0.2.0** committed on `main`; version in `wisp.nimble` / showcase brand: **0.2.0**.
- **Docs**: `README.md`, `llms.txt`, `AGENTS.md`, `CONTRIBUTING_LLM.md`, `PROGRESS.md`, `CHANGELOG.md`, `docs/{ARCHITECTURE,BACKENDS,JSON_SCHEMA,TESTING,WIDGETS,UI_CATALOG,LLM_UI_GUIDE,ROADMAP}.md`.

## 0.2.0 State
- Showcase 12 tabs incl. rich Markdown/Typst editor tab (incremental syntax highlighting, live preview, find/replace-all, IDE themes, persisted state), 17 FOSS theme packs with `syntax*` tokens, universal `runWispApp` runtime defaults (state/theme hot reload/docHosts/terminal/native popups/rtWindowControls/idle skip/trim/autobench), desktop/dock icon integration, compact 26×22 window controls, TUI modifiers/NO_COLOR/PTY smoke, STB C header packaging (`stb_*_impl.c` + `${path}`), Windows cross-target checks.
- Memory/perf (this machine, final 0.2.0): headless 18 MB RSS (boot stage ~5.5 MB after early trim), live Wayland ~46 MB RSS / 65 MB peak (X11 ~47/67 MB), reconcile+layout ~1.7 ms/frame, software raster ~37 ms/frame (from ~89 ms), binary ~4.17 MB.
- Active tests (all pass): `test_package_umbrella`, `test_ui_kit_golden`, `test_ui_kit_interactions`, `test_theme_gallery`, `test_tui_render`, `test_render_fallback`, `test_app_icon`, `test_desktop_integration`, `test_runtime_metrics`, `test_boot_memory`, `test_runtime_state`, `test_app_state_persistence`, `test_runtime_universal`, `test_text_change_payload`, `test_editor_preview`, `test_editor_typst`, `test_syntax_highlight`, `test_software_raster_fastpath`, `test_benchmark_copy`, `test_media_loaders`; `tools/ui_lint.nim`; `tools/tui_pty_smoke.py`.
- Known pre-existing legacy debt: old pre-Nimony tests/tooling using `staticRead`/missing imports/old mocks (`test_document_widget`, `test_software_render`, `test_phase9_*`, `test_textarea_decorations`, `test_current_line_highlight`, `test_audit_fixes`, `test_motion_and_overlays`, `test_contracts`, `test_conformance`, `tools/audit/*`) are documented in `docs/TESTING.md` and excluded from the active suite; migrate next.
- Note: `test_button_icons.nim` mock closure issue fixed via `tests/mocks/mock_backends.nim`; `test_media_loaders.nim` fixed.

## Next After Commit (P2 9–12)
See `docs/ROADMAP.md`: real Windows/macOS CI runners + packaging, automated perf/memory budgets in CI, deeper TUI, theme/kit/runtime ergonomics.
