# Changelog

## 0.2.0

### Highlights
- **Flagship showcase (12 tabs)**: kit/widgets, forms, layout/data, 2D/3D scenes, TUI preview, 17-pack theme gallery + live token tweaks, motion/overlays, benchmarks with clipboard copy, embedded PTY terminal, and native rich Markdown/Typst editor tab.
- **Rich Markdown/Typst editor tab**: editable text area with IDE themes, live Markdown/Typst preview, literal find/replace all, Typst subset including headings/lists/tasks/quotes/code/rules/inline/`#link`/`#raw`, file Open/Save/New and persistent draft/path/mode/preview/find/replace.
- **Syntax highlighting**: pure-Nimony Markdown/Typst/Nim lexers (`core/syntax_highlight.nim`) with incremental per-line state cache; `textArea(syntax = slMarkdown/slTypst/slNim)` + `uiCodeEditor(language=...)`; six `syntax*` tokens shipped in `ThemeTokens` and all 17 theme packs.
- **Universal runtime defaults**: `runWispApp` now provides state/window persistence, cached `runtimeTheme` + `WISP_THEME` / `WISP_THEME_FILE` live reload, Markdown/document preview hosts, embedded PTY terminal hosts, native OS popups, `rtWindowControls`/`rtMinimize`/`rtToggleMaximize`/`rtClose`, hover-only damage repaint, idle skip + heap reclaim, startup/first-frame memory trim and `WISP_AUTOBENCH=1` live benchmark for every app.
- **State persistence everywhere**: shared `runtime_state.nim` (`stateWindowSize`, `stateTrackWindow`, `maybeAutosaveState`, `saveState`, `WISP_STATE_DIR`); all bundled apps persist window geometry and UI state (tabs, themes, filters, forms, drafts, selections, imports).
- **Desktop icon integration**: Linux auto-installs `wisp.desktop` + hicolor PNG/SVG; X11 sets `WM_CLASS` + `_GTK_APPLICATION_ID` + `_NET_WM_ICON`; Wayland sets `app_id`; Win32 `WM_SETICON`; Cocoa app icon.
- **Compact window controls**: `windowControl` tokens 26×22 / icon 11 / flat border 0; reusable `uiWindowControls`/`uiWindowControlButton`/`rtWindowControls`.

### TUI
- `tcmMono` / `NO_COLOR`, Ratatui-style `TuiStyle`/`TuiModifier` primitives, SGR 1/2/3/4/5/7/8/9 attributes, `cmdText` underline/strikethrough/dim/inverse, `cmdRect.isTextDecoration`, box junctions, Unicode width, diff frames, PTY smoke script.

### Performance & Memory
- Layout: shallow `Widget` layout snapshots + retained prep fast path; reconcile+layout ≈1.6 ms/frame (was ~5 ms).
- Memory: early bootstrap trim reduces headless boot stage to ~5.5 MB and headless current/peak to ~18 MB; live showcase ~41-47 MB RSS (peak ~65-67 MB) with OpenGL 3.3; idle event-driven (0-1 CPU ticks/s).
- Software rasterizer: aligned fills, rounded-rect interior fast paths, glyph gamma coverage LUT, shadow interior early-out; benchmark raster ≈37 ms/frame at 640×480 (was ≈89 ms).
- Windows cross-target checks fixed (Win32 platform/popup/WGL/ConPTY, nullable handle types, Windows `GetProcessMemoryInfo` metrics) and enforced in CI.

### LLM Tooling (dev-time only, zero runtime cost)
- `docs/LLM_UI_GUIDE.md`, compilable `templates/llm_app.nim`, enriched `assets/ui_catalog.json`, `tools/ui_lint.nim` signature/token parity, headless `ui_snapshot_main.nim`, and `test_runtime_universal`/`test_app_state_persistence` coverage.

### Packaging
- STB single-header implementations compiled from `src/vendor/stb_truetype_impl.c` and `src/vendor/stb_image_impl.c` via module-relative `${path}` includes/compiles; removed fragile `-Isrc/vendor`; works with shared `/home/emiliano/github/nimony.paths` without symlinks/copies.
- `wisp.nimble` version bumped to `0.2.0`; showcase brand label `v0.2.0`.

### License / Attribution Notes
- Theme names/palettes are FOSS community palettes (Adwaita, Breeze, Catppuccin, Nord, Dracula, Gruvbox, Tokyo Night, One Dark, Rosé Pine, Solarized, Everforest); see `assets/themes/index.json` for per-pack license notes.
- Syntax highlighting rules are original compact lexers inspired by public FOSS grammar conventions (TextMate grammars, highlight.js, Prism); no third-party runtime/parser code is vendored. Vendored fonts and STB headers retain their own licenses under `src/vendor/`.
