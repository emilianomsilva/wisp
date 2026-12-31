# Next Steps / Roadmap (starting point after 0.2.0)

This captures the P2 items intentionally deferred from the 0.2.0 pre-commit pass. Pick these up after committing 0.2.0.

## 9. Real Windows and macOS CI/runners + packaging
- Add a Windows runner doing a real native smoke (window creation, icon via `WM_SETICON`, clipboard, file dialogs, ConPTY terminal, state under `%APPDATA%`), not only cross-target `nimony check --os:windows`.
- Add macOS compile/smoke (Cocoa window, app icon, appearance sync, clipboard) where runners are available.
- Add install/packaging artifacts: install `.desktop` entry + hicolor icons for system installs, Windows `.ico` executable icon + manifest/DPI awareness, macOS `.icns`/bundle metadata.
- Validate the new `${path}` STB implementation packaging in those CI environments.

## 10. Performance and memory budgets in CI
- Automate the benchmark numbers used in `README.md` (generate/markdown table from headless + live + Windows metrics) so docs cannot drift.
- Add CI budget thresholds (with environment tolerances) for `reconcile+layout`, headless RSS/peak and yrc heap, software raster time, binary size and VRAM estimate; fail/warn on regressions.
- Add memory profiling for large/long-running apps (tabs, big lists, editor drafts) and track baseline boot heap (`getTotalMem`/`getOccupiedMem` before/after trim).

## 11. Deeper TUI support
- Full Unicode display-width tables (East Asian Width, emoji/variation selectors, grapheme clustering) instead of range approximations.
- OSC 8 hyperlinks, terminal image protocols/fallbacks, richer event handling (bracketed paste, focus events, mouse motion).
- TUI stress tests for large diffs/flicker and terminal resize; document/validate against common terminals (xterm, kitty, alacritty, GNOME Terminal, Windows Terminal).

## 12. Theme/kit and runtime ergonomics
- Theme pack license metadata validation in `tools/ui_lint.nim` and a small in-app runtime theme editor/export.
- More UI recipes/templates (dashboard, settings, editor, data explorer) generated/validated against `assets/ui_catalog.json`.
- Runtime-level automatic persistence of common widget states by `id` (inputs, switches, selected tab, scroll) while keeping explicit app state as the escape hatch.
- Accessibility audit sweep for kit widgets (roles/labels/focus order) and optional automated screenshot diffs for the kit/showcase.
