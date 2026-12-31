# Building a wisp UI fast (LLM guide)

wisp is designed so an LLM can go from an idea to a native, low-memory desktop app in minutes.
The fast path is **Nim code using the `ui*` kit**. All metadata, recipes and checks live in
`assets/`, `docs/` and `tools/` (**never in the app runtime**), so LLM affordances add **zero RSS,
binary size or per-frame cost** to shipped apps.

## 60-second recipe

1. Copy `templates/llm_app.nim` to your app file (or the `src/app/` folder if working in the repo).
2. Replace `buildApp` with your screen using `uiPage` + `uiSection` + `uiCard` + widgets.
3. Wire state with closures over a ref object; call `m.state.stateSet(...)` to persist settings.
4. Verify and view headlessly:

```bash
nimony check --fullCheck templates/llm_app.nim
nimony c -r tools/ui_lint.nim
nimony c -r src/app/ui_snapshot_main.nim build/snapshot.ppm   # CPU render, no GPU/display
nimony c -r src/app/kit_playground_main.nim                   # kit + universal runtime demo
WISP_AUTOBENCH=1 nimony c -r src/app/kit_playground_main.nim  # live 120-frame/2s metric smoke
nimony c -r templates/llm_app.nim                             # your native window
```

If you build outside the repo, put the app under `/home/emiliano/github` and rely on the shared
`/home/emiliano/github/nimony.paths` (`wisp/src`, `wisp/pkgs/wisp-lucide-icons/src`): `import wisp`
and the runtime resolve without `-p:` flags or copied code. STB headers are compiled module-relatively
from `src/vendor/stb_*_impl.c`; do not add `-Isrc/vendor` or copy `vendor/` into your app.
See `docs/TESTING.md` for the complete verification matrix and known legacy test debt.

`runWispApp` gives every app automatic window-size persistence, `AppState` settings autosave,
the default wisp icon (including Ubuntu dock/desktop integration), compact window controls,
idle CPU skip/heap reclaim and live theme reload.

## What to reach for

| Need | Component(s) |
|---|---|
| App shell, navigation, breadcrumbs, footer | `uiPage`, `uiNavList`, `uiBreadcrumbs`, `uiStatusDot` |
| Sections, cards, stats | `uiSection`, `uiCard`, `uiStatCard`, `uiBanner`, `uiToast` |
| Forms | `uiTextField`, `uiPasswordField`, `uiNumberField`, `uiSelect`, `uiSwitch`, `uiCheckbox`, `uiSlider`, `uiTagInput`, `textArea` |
| Buttons & chrome | `uiButton` (`bvDefault`, `bvPrimary`, `bvGhost`, `bvDanger`, `bvNav`), `uiWindowControls`, `uiWindowControlButton` (26×22 flat default) |
| Data & content | `uiDataGrid`, `uiTree`, `uiDiffViewer`, `uiBarChart`, `uiSparkline`, `uiGauge`, `uiTable`, `uiMarkdown`, `documentView` |
| Code / editor | `uiCodeView` (read-only), `uiCodeEditor` (editable, syntax highlighting for `nim`/`markdown`/`typst`), `textArea(syntax = slMarkdown/slTypst/slNim)` |
| Overlays & motion | `uiDialog`, `uiBottomSheet`, `uiPopupMenu`, `uiTooltip`, `uiSpinner`, `uiSkeleton`, `uiAnimatedSwitcher` |

The complete list with signatures, enums and recipes is machine-readable in
`assets/ui_catalog.json` (kept in sync by `tools/ui_lint.nim`). Theme tokens are listed under
`theme.tokens` and live in `assets/wisp_themes.json` + `assets/themes/*.json`.

## Rules that prevent most rework

- **Every component needs a stable `id`** (unique within the screen). Event handlers receive
  `UiEvent(kind, targetId, payload, ...)`; `evChange` on `textInput`/`textArea` carries the new
  full text in `payload`.
- **Layout**: use `uiPage` + `uiVStack`/`uiHStack`, `expanded(child = ...)` to fill available space,
  `uiSpacer(...)` for gaps. Charts/tables/code views need a bounded height (`fixedH` or `expanded`
  inside a bounded parent).
- **Theming**: call `useKitTheme(th)` once per build (the kit helpers default to
  `currentKitTheme()`). Never hardcode raw `Color(r: ...)` in kit/showcase code — `ui_lint` rejects
  it; use `th.bgSurface`, `th.accent`, `th.textMuted`, etc.
- **State**: keep a `ref object` model and mutate it in `onPress`/`onEvent` closures; the runtime
  rebuilds on the next frame. Persist via `AppState` (`stateSet`, `stateSetBool`, `stateSetInt`,
  `stateSetFloat`, `saveState`; override directory with `WISP_STATE_DIR`). `runWispApp` restores/saves
  window size and autosaves the passed `appState`; custom loops use `stateWindowSize`,
  `stateTrackWindow` and `maybeAutosaveState` from `runtime_state.nim` (all bundled apps do).
- **Themes**: prefer `runtimeTheme(slurp("../assets/wisp_themes.json"), light)` in `themeProvider` — it caches parsing, supports `WISP_THEME=<pack-id>`, and hot-reloads `WISP_THEME_FILE` automatically (the runtime watches mtime and rebuilds). `themeByName("one-dark")` / `themeByName("dracula", light = true)` resolve embedded packs (also cached); `parseThemeFromJson` is the low-level parser. All 17 packs carry `syntax*` tokens for the editor/code highlighting; `windowControl` tokens default to 26×22 flat buttons.
- **Custom window chrome**: inside `build(rt, th)`, call `rtWindowControls(rt, th)` for the compact min/max/close cluster; `rtMinimize(rt)`, `rtToggleMaximize(rt)`, `rtClose(rt)` queue native window actions handled by the runtime loop.
- **Runtime defaults**: `runWispApp` also wires document previews (`uiMarkdown`/`documentView`), embedded PTY terminals (`terminalView`), native OS popups for `select`/popover/tooltips, hover-only repaint, idle CPU skip/reclaim, early bootstrap + first-frame memory trimming, desktop icon/dock integration and `WISP_AUTOBENCH=1` live metrics for every app automatically.
- **Editor/syntax**: `textArea(syntax = slMarkdown/slTypst/slNim)` caches per-line incremental highlighting; `uiCodeEditor(language=...)` enables it for editable code; the showcase tab 11 rich editor persists draft/path/mode/preview/find/replace and supports literal replace-all plus Typst subset preview (headings, lists/tasks, quotes, code fences, rules, inline emphasis/code/math, `#link`, `#raw`).
- **Pitfalls**: keep `id`s stable/unique; give charts/tables/code/textArea bounded height (`fixedH` or `expanded` under bounded parent); use `AppState.stateSet*` and `WISP_STATE_DIR` for isolated tests; never hardcode raw `Color(r: ...)` (ui_lint rejects). `tests/test_runtime_universal.nim` + `tests/test_app_state_persistence.nim` are the reference examples for runtime theme/state/window-control integration.
- **Markdown/Typst previews** need no wiring in `runWispApp` (document hosts are stepped
  automatically); if you write a custom loop, call `collectDocumentHosts` after layout and
  `stepDocumentWidgets` per frame and pass `docHosts` to `buildFrameDrawCmds`.
- **Syntax highlighting** is built into `textArea`: pass `syntax = slMarkdown`/`slTypst`/`slNim`;
  palette colors come from the `syntax*` theme tokens (fallback defaults exist for custom themes).
- **Desktop icon**: `ensureDesktopIntegration()` runs automatically on Linux (installs
  `$XDG_DATA_HOME/applications/wisp.desktop` + hicolor PNG/SVG; opt out with
  `WISP_NO_DESKTOP_INTEGRATION=1`; custom id via `WISP_APP_ID`). X11 sets `WM_CLASS` and
  `_NET_WM_ICON`; Wayland sets `xdg_toplevel.app_id`; Win32 sets `WM_SETICON`; Cocoa sets the app icon.

## Available widgets and contract checks

- `assets/ui_catalog.json`: components (name, signature, purpose), enums, theme tokens, recipes.
- `docs/UI_CATALOG.md`: human-readable catalog and layer rules.
- `tools/ui_lint.nim`: verifies schema/parser/assets parity, catalog coverage of every exported
  `ui*` proc, signature/purpose presence and token-clean kit/showcase code.
- `src/app/ui_snapshot_main.nim`: headless CPU snapshot (PPM) for fast visual iteration without a
  display or GPU.

## Low-memory guarantees

The LLM tools (`ui_lint`, catalog JSON, docs, template, snapshot CLI) are **dev-time only** and are
not imported by `wisp`, `wisp_runtime` or generated apps. The editor's syntax highlighter caches
runs per text revision and allocates nothing on steady-state frames; plain text areas (`slNone`) keep
no syntax cache. `documentHosts` tables are empty when an app has no document widgets.
