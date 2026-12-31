# wisp Declarative Widgets

The `src/widgets/` layer provides a Flutter-style declarative widget API built on top of `src/core/`.

## Core Modules
- `widget_types.nim` — `Widget`, `WidgetKind`, sizing/alignment/decoration types.
- `catalog.nim` (+ `catalog_chrome.nim`, `catalog_icons.nim`, `catalog_media.nim`, `catalog_surfaces.nim`) — constructors for layout, text, forms, buttons, cards, navigation, media, overlays, and embedded terminal widgets.
- `flex_layout.nim` (+ `flex_layout_ext.nim`, `flex_leaf.nim`, `flex_leaf_sizing.nim`) — `BoxConstraints` layout solver.
- `reconciler.nim` (+ `reconciler_mount.nim`, `reconciler_state.nim`) — keyed reconciliation preserving scroll position, focus, and UTF-8 text caret across rebuilds.
- `event_router.nim` & `gesture_dispatch.nim` — hit testing, keyboard/mouse routing, and gesture dispatch.
- `theme.nim` — light/dark palettes, typography scale, spacing, and radii tokens.
- `ir_hydrate.nim` — hydrates `Widget` trees from the native JSON schema (`spec/*.json`).

## Minimal Example

```nim
import wisp

let tree = row(id = "toolbar", gap = 8.0'f32, children = @[
  button(id = "saveBtn", text = "Save", variant = bvPrimary),
  button(id = "cancelBtn", text = "Cancel")
])
```

Use `reconcileAndLayout` to lay out a widget tree headlessly into `InteractiveNode`s and `buildFrameDrawCmds` to emit backend-agnostic `DrawCmd`s.

## Icons
The optional companion package under `pkgs/wisp-lucide-icons/` registers 60 Lucide vector icons via `initLucideIcons()`. Without it, `wisp` uses its built-in geometric icon fallbacks.

## Syntax Highlighting

`textArea(..., syntax = slMarkdown | slTypst | slNim)` highlights editable text using `core/syntax_highlight.nim`. Runs are cached per text revision + palette hash and `syntaxHighlightIncremental` caches per-line lexer state/runs so unchanged lines after an edit are reused; plain areas (`slNone`, the default) keep no syntax cache. Theme packs provide six `syntax*` color tokens with safe defaults for partial/custom themes. `uiCodeEditor(id, text, language = "nim" | "markdown" | "typst")` wires this automatically. The showcase editor adds literal find/replace-all and Typst subset tasks/lists/headings/quotes/code/rules/inline/`#link`/`#raw` preview.

## Window Controls
Use `uiWindowControls(isMaximized, onMin, onMax, onClose)` from `kit_nav` for a compact flat caption cluster (min/max/close). Apps using `runWispApp` can call `rtWindowControls(rt, theme)` directly inside `build(rt, theme)`; `rtMinimize(rt)`, `rtToggleMaximize(rt)` and `rtClose(rt)` queue native actions. Geometry comes from `ThemeData.windowControl` tokens (`width=26`, `height=22`, `iconSize=11`, `borderWidth=0` by default; JSON-overridable).

## Window Drag Regions
Set `dragRegion = true` on any `Widget` (or use `appBar(...)`, which marks its node automatically) to make that area draggable as a client-side titlebar. The reconciler copies the flag to `InteractiveNode.dragRegion`; the platform backends turn a press there into an OS window move and ignore clicks on interactive descendants inside it.

## Design Tokens & High-Level Kit
All repeated visual decisions (colors, strokes, focus rings, spacing scale, type scale/weights, control heights, icon sizes, state-layer alphas, elevation shadows, window-control metrics) live in `ThemeData` and are JSON-overridable via `assets/wisp_themes.json` (`spec/ir_schema_v2.json` `$defs.ThemeTokens`). Constructors consume tokens instead of hardcoded literals.

For app UIs, prefer the LLM-friendly kit in `src/widgets/kit.nim` (also exported by `import wisp`): `useKitTheme(th)` then `uiPage`, `uiSection`, `uiCard`, `uiButton`, `uiIconButton`, `uiTextField`, `uiSwitch`, `uiTable`, etc. See `docs/UI_CATALOG.md` and `assets/ui_catalog.json`.

Kit modules (exported by `import wisp`): `kit.nim` (layout/core/text/cards/page), `kit_feedback.nim` (spinner/skeleton/toast/loading/confirm), `kit_forms.nim` (password/number/tags/form/date-range/color/combobox/command palette/drop zone), `kit_data.nim` (data grid/tree/breadcrumbs/pagination/code/diff/markdown/gallery/lightbox/avatars/status/sortable list), `kit_charts.nim` (bar/sparkline/line/gauge/donut), `kit_nav.nim` (toolbar/menu bar/context menu/popover/drawer/split pane/responsive/shortcuts).

Runtime/tooling: `src/app/wisp_runtime.nim` (`runWispApp`: universal state/window persistence, `runtimeTheme` cache + `WISP_THEME_FILE` mtime live reload, `docHosts` previews, `termHosts` embedded terminal, native select/popover/tooltip popups, `rtWindowControls`, hover-only damage, idle skip + heap reclaim, startup/first-frame `trimRuntimeMemory`, desktop icon integration, `WISP_AUTOBENCH`), `src/app/showcase_editor_panel.nim` (rich Markdown/Typst editor tab), `src/app/kit_playground_main.nim`, `src/app/tui_playground_main.nim` + `wisp_tui_runtime.nim`, `src/app/ui_snapshot_main.nim` (headless PPM snapshot), `src/app/showcase_tui_preview.nim` (TUI panel samples), `tools/ui_lint.nim`, `tools/tui_pty_smoke.py`, `tests/test_ui_kit_golden.nim`, `tests/test_theme_gallery.nim`, `tests/test_runtime_state.nim`, `tests/test_runtime_universal.nim`, `tests/test_app_state_persistence.nim`, `tests/test_tui_render.nim`.
