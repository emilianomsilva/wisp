# wisp UI Kit Catalog

One-import path for building polished, token-driven UIs:

```nim
import wisp

let th = defaultDarkTheme()   # or parseThemeFromJson(..., useLightKey = ...)
useKitTheme(th)               # kit components use this automatically

let screen = uiPage(
  title = "Settings",
  sidebar = uiNavList("nav", @["General", "Appearance"], 0),
  content = uiVStack(@[
    uiSection("appearance", "Appearance", @[
      uiCard("card1", @[
        uiSwitch("Dark mode", true),
        uiSelect("Density", @["Comfortable", "Compact"], 1),
        uiTextField("Name", placeholder = "Ada")
      ]),
      uiHStack(@[
        uiButton("Save", variant = bvPrimary),
        uiButton("Cancel", variant = bvGhost)
      ])
    ])
  ])
)
```

No raw colors, no pixel literals: every visual value comes from `ThemeData`
tokens. `Widget`-level escape hatches (`button`, `container`, `text`, style
slots) remain available when a one-off override is genuinely needed.

## Design tokens

Theme JSON (`assets/wisp_themes.json`, strict schema
`spec/ir_schema_v2.json` `$defs.ThemeTokens`) carries:

- Colors: `bgApp`, `bgSurface`, `bgElevated`, surface ramp, `border`,
  `textMain`, `textMuted`, `accent*`, `danger*`, `success*`, `warning*`,
  `info*`, `on*`, `focusRing`, `selectionColor`
- Type: `fontFamily`, `fontSizeXs/Sm/Base/Lg/Title/Display`,
  `lineHeightRatio`, `fontWeightRegular/Medium/SemiBold/Bold/Heavy`
- Spacing/radius: `spacingXs/Sm/Md/Lg/Xl`, `radiusSm/Md/Lg/Xl`
- Strokes: `borderWidth`, `borderWidthFocus`, `focusRingWidth`,
  `focusRingOffset`, `stateHoverAlpha`, `stateActiveAlpha`, `disabledOpacity`
- Controls: `controlHeightXs/Sm/Md`, `iconSizeSm/Md`, `iconButtonSize`
- Elevation: `shadowLow/Mid/High` offsetY/blur/alpha
- Window chrome: `windowControl.width/height/iconSize/borderWidth`

Change tokens in JSON (or a partial theme JSON — missing keys fall back to
the built-in dark/light defaults) to reskin every widget and the window
caption controls at once.

## Kit components (`src/widgets/kit.nim`)

| Component | Purpose |
|---|---|
| `uiPage(title, content, sidebar, footer)` | App shell; draggable header, scrollable content |
| `uiVStack` / `uiHStack` | Token-spaced stacks |
| `uiSection(id, title, children, description)` | Titled section |
| `uiCard(id, children, title)` | Elevated card |
| `uiButton(label, variant, iconKind, onPress)` | Button with state matrix |
| `uiIconButton(iconKind, label, tooltip)` | Accessible icon-only button |
| `uiTextField(label, placeholder, helper, errorText)` | Labeled input |
| `uiSearch(id, placeholder)` | Search input |
| `uiSwitch(label, on)` / `uiCheckbox(label, checked)` | Toggles |
| `uiSelect(label, options, selectedIndex)` | Dropdown |
| `uiSlider(id, value, minValue, maxValue)` | Slider |
| `uiTabs` / `uiSegmented` / `uiNavList` | Navigation strips |
| `uiTable(id, columns, rows)` / `uiList(id, itemCount)` | Data views |
| `uiStatCard(id, label, value, hint)` | KPI tile |
| `uiBanner(id, text, tone)` | Status banner |
| `uiEmptyState(id, title, description, action)` | Empty state |
| `uiDialog(id, title, content)` | Modal dialog |
| `uiSpacer(height)` | Token spacer |

Enums: `KitSpace` (`kspNone/Xs/Sm/Md/Lg/Xl`), `KitRadius`
(`krdNone/Sm/Md/Lg/Xl`), `KitTone` (`ktnNeutral/Primary/Success/Warning/Danger/Info`),
`KitSize` (`kszXs/Sm/Md/Lg`), `ButtonVariant` (`bvDefault/bvPrimary/bvGhost/bvDanger/bvNav`).

Additional modules (all exported by `import wisp`):

- **Feedback** (`kit_feedback.nim`): `uiSpinner`, `uiSkeleton`, `uiSkeletonAvatar`, `uiSkeletonText`, `uiToast`, `uiToastStack`, `uiLoadingOverlay`, `uiConfirmDialog`.
- **Forms** (`kit_forms.nim`): `uiPasswordField`, `uiNumberField`, `uiTagInput`, `uiForm`, `uiDateRange`, `uiColorPicker`, `uiCombobox`, `uiAutocomplete`, `uiCommandPalette`, `uiDropZone`.
- **Data/content** (`kit_data.nim`): `uiDataGrid`, `sortRowsByColumn`, `paginateRows`, `uiTree`, `uiBreadcrumbs`, `uiPagination`, `uiCodeEditor(language="nim"|"markdown"|"typst")`, `uiCodeView`, `uiDiffViewer`, `uiMarkdown`, `uiGallery`, `uiLightbox`, `uiAvatarGroup`, `uiStatusDot`, `uiSortableList`, `moveRow`.
- **Charts** (`kit_charts.nim`): `uiBarChart`, `uiSparkline`, `uiLineChart`, `uiGauge`, `uiDonutChart`.
- **Navigation/chrome** (`kit_nav.nim`): `uiToolbar`, `uiMenuBar`, `uiContextMenu`, `uiTooltip`, `uiPopover`, `uiDrawer`, `uiSplitPane`, `uiResponsive`, `matchKitShortcut`/`KitShortcut`.
- **Semantic roles & motion**: `uiText(text, role = ktrBody)`, `KitTextRole`, `kitMotionDuration`, `withDensity(theme, compact = true)`, `kitIconKindByName`, `uiIconByName`.

Machine-readable catalog: `assets/ui_catalog.json`.

## Recipes

- **Settings page**: `uiPage` + `uiNavList` sidebar + `uiSection` + `uiCard` + form controls + `uiHStack` actions.
- **Dashboard**: `uiHStack` of `uiStatCard`s + `uiCard` wrapping `uiSection` and `uiTable`.
- **Form**: `uiSection` of `uiTextField`s with `helper`/`errorText` + primary `uiButton`.

## Guardrails

- `tools/ui_lint.nim` checks schema ↔ parser ↔ theme asset parity and rejects
  raw `Color(r:...)` literals in the kit/showcase.
- `tests/test_package_umbrella.nim` exercises token parsing, kit construction,
  and headless reconcile.
- Theme assets stay strict: unknown JSON keys fail schema validation.

## Runtime & tooling

- `src/app/wisp_runtime.nim`: `runWispApp(...)` owns the platform/renderer/event loop; apps supply `themeProvider` and `build(rt, theme)`, plus optional `stateId`/`appState`. Universal defaults for every app:
  - state persistence: window size restored/saved; `WispRuntime.state` autosaves every 500 ms when dirty and on exit (`runtime_state.nim`, `$XDG_CONFIG_HOME/wisp/<id>.json`, `WISP_STATE_DIR` override). Custom loops share `stateWindowSize`/`stateTrackWindow`/`maybeAutosaveState`; **every bundled app** restores/saves window geometry and UI state, covered by `tests/test_app_state_persistence.nim`.
  - themes: `runtimeTheme(fallbackJson, light)` caches parsing and honors `WISP_THEME` + hot-reloading `WISP_THEME_FILE` (runtime monitors mtime and rebuilds); `themeByName` also caches the last pack. `themeOverrideMtime()`/`readThemeOverride()` remain available for custom loops.
  - previews/terminal/popups: automatic `docHosts` (`collectDocumentHosts`/`stepDocumentWidgets`), embedded PTY `termHosts` (`makeTerminalOps`/`stepTerminalWidgets`), and native OS popups (`syncWidgetNativePopups`).
  - window controls: `rtWindowControls(rt, th)`, `rtMinimize(rt)`, `rtToggleMaximize(rt)`, `rtClose(rt)`.
  - performance: hover-only damage repaint, idle CPU skip + heap reclaim, startup/first-frame `trimRuntimeMemory`, early bootstrap trim, desktop integration, compact window tokens, `WISP_AUTOBENCH=1` live benchmark (`tests/test_runtime_universal.nim` covers theme/cache/window helpers).
- `src/app/showcase_editor_panel.nim` + `editor_typst.nim`: rich Markdown/Typst editor is **tab 11 of the showcase** (editable `textArea` with live incremental syntax highlighting, live Markdown/Typst preview via `docHosts`, literal find/replace-all, IDE theme cycle, file Open/Save/New, persistent mode/path/draft/preview/find/replace state); showcase state persistence stores the editor draft too. `textInput`/`textArea` `evChange` events carry the new text in `payload` for stateful editors.
- Syntax highlighting: `core/syntax_highlight.nim` provides pure-Nimony lexers for Markdown/Typst/Nim (TextMate/highlight.js-inspired compact rules) with `syntaxHighlightIncremental` per-line state/run cache; `textArea(syntax = slMarkdown/slTypst/slNim)` caches colored `DecorationRun`s by text revision/palette (no allocation on steady frames; `slNone` keeps zero syntax cache), and `uiCodeEditor(language=...)` enables it for editable code. Colors come from the `syntaxKeyword`/`syntaxString`/`syntaxComment`/`syntaxNumber`/`syntaxHeading`/`syntaxLink` theme tokens (defaults exist + all 17 packs customized). Tests: `tests/test_syntax_highlight.nim` (full vs incremental + fence propagation).
- Preview wiring: `runWispApp` and `wisp_showcase` call `collectDocumentHosts` after layout and `stepDocumentWidgets` per frame, passing `docHosts` to `buildFrameDrawCmds`, so `uiMarkdown`/`documentView` render and scroll for every app. `uiMarkdown` uses a content hash cache key (`markdownContentHash`) so edits with the same block count refresh the preview.
- Linux desktop integration: `src/backends/desktop_integration.nim` auto-installs `$XDG_DATA_HOME/applications/wisp.desktop` + hicolor 64px PNG/scalable SVG icons on Linux platform init; X11 sets `WM_CLASS`/`_GTK_APPLICATION_ID`, Wayland sets `app_id` (default `wisp`; `WISP_APP_ID`, `WISP_NO_DESKTOP_INTEGRATION=1`).
- `src/widgets/kit_nav.nim`: `uiWindowControls` / `uiWindowControlButton` provide the compact flat caption cluster (26×22 px, 11 px icon, 0 border defaults in `windowControl` tokens) for any app; `runWispApp` apps can use `rtWindowControls(rt, th)`; showcase uses them in its draggable topbar.
- `src/app/kit_playground_main.nim`: runnable showcase of the kit + runtime.
- `src/app/ui_snapshot_main.nim`: headless CPU snapshot to `build/ui_snapshot.ppm` (`light`/`dark` args) for visual verification/LLM iteration.
- `tools/ui_lint.nim`: schema/parser/assets parity + kit token-cleanliness + catalog coverage guard.
- Golden check: `tests/test_ui_kit_golden.nim` renders a kit sample twice and asserts deterministic non-empty pixels.

## Motion, tooltip & interaction upgrades

- Motion tokens are wired: widget state transitions use `theme.motionNormal`; overlay entrances (dialog/sheet/popup) use `theme.motionSlow`; pressed buttons/chips/icon buttons animate a subtle `applyPressFeedback` scale via `tpTransform`; overlay scrims use `theme.overlayScrim`.
- Tooltip timing tokens `tooltipDelay` / `tooltipDismiss` flow into `initOverlays` (`wisp_runtime`, `wisp_showcase`, snapshot/golden harnesses); `OverlayState.tooltipDelay/tooltipDismiss` drive hover open/close delays.
- `kit_state.nim`: `KitState` + `initKitState`, `kitValue/kitSetValue`, `kitFlag/kitSetFlag`, `kitToast`, `stepKitState`, `reduceKitEvent`, `applyKitReducer` — a reducer/state helper layer beyond closures.
- Combobox/autocomplete/command palette: get `query` filtering via `filterOptions`, `selectedIndex` clamping, plus `nextListIndex` / `handlePopupKey` keyboard helpers (select popup already supports arrow/enter/escape).
- Data grid/table: interactive sorting (header click), row selection (`evListSelect`), header-boundary column resize (`TableState.resizingCol`), loading/empty states, `sortable` forcing, `selectedRow` initial selection, and `onEvent` pass-through.
- Sortable list: pointer-drag reorder via gesture pan deltas (`dragReorderStep` helper + drag wrappers) alongside up/down buttons.
- Color picker: `colorToHex`, `hexToColor`, `uiColorField` (swatch + `#RRGGBB/#RRGGBBAA` input + alpha slider), and `uiColorPicker(showHex=true, showAlpha=true)`.
- Code/markdown: `uiCodeView` read-only syntax highlighting (keywords/strings/comments/numbers), `uiCodeEditor(readOnly=true)`; markdown supports ordered lists, task items, horizontal rules, and inline **bold**, `code`, and [links](url).
- Form API polish: `onChange` on `uiSwitch`/`uiCheckbox`/`uiSelect`/`uiSlider`/`uiTextField`, `onSubmit` on `uiTextField`.
- Tests: `tests/test_ui_kit_interactions.nim` covers motion durations, scrim, table sort/select/column resize; umbrella covers helpers/state/color/code widgets; `tests/test_software_raster_fastpath.nim` guards raster fill/border/shadow correctness.

## Built-in theme packs

`assets/themes/*.json` + `assets/themes/index.json` bundle **17 FOSS-style palettes**:
Adwaita Dark/Light, Breeze Dark/Light, Catppuccin Mocha/Latte, Nord + Nord Light,
Dracula, Gruvbox Dark/Light, Tokyo Night, One Dark, Rosé Pine, Solarized Dark/Light,
Everforest Dark. All validate against `$defs.ThemeTokens`; `tools/theme_pack_gen.nim`
embeds them into `src/widgets/theme_presets_data.nim` (widgets stay pure/no I/O).

```nim
let th = themeByName("catppuccin-mocha")       # exact pack id
let light = themeByName("adwaita", light = true) # family + appearance
availableThemeIds(); availableThemeFamilies()
```

`WISP_THEME=catppuccin-mocha` overrides `runWispApp` / `kit_playground` / `wisp_showcase`
via `envThemeName()` + `themeByName(...)`; `WISP_THEME_FILE` still live-reloads a JSON file.
The showcase Themes tab renders a live preview card for all 17 packs (swatch strip + pack id +
appearance + per-pack Apply button; closures capture each pack id in its own frame) plus
Default (Obsidian/Porcelain), radius/spacing/border/density tweaks; tests:
`tests/test_theme_gallery.nim` verifies all 17 packs apply independently and resolve distinct
backgrounds, and `showcase_bench.nim` times all-pack parsing.

## TUI runtime (terminal apps)

- `src/backends/render_tui_types.nim`: `TuiCell`/`TuiBuffer`/`TuiDiffState`/`TuiColorMode`
  (`tcmTruecolor`, `tcm256`, `tcm16`, `tcmMono` for `NO_COLOR`), `TuiStyle`/`TuiModifier` bitset + `withMods`/`patchStyle`/`putStyledRune`/`writeStyledText`/`fillStyledRect`, `runeWidth()` (combining/zero-width, CJK/emoji wide).
- `src/backends/render_tui.nim`: pure `DrawCmd` → cell grid renderer with merged box-drawing
  junctions (`┌┐└┘├┤┬┴┼`, shared borders OR masks), wide-rune continuation cells, clipping,
  text attributes (bold/dim/italic/underline/blink/reverse/hidden/strikethrough via `cmdText`),
  `cmdRect.isTextDecoration` skip (rich-text underline uses SGR 4), images and reusable buffers.
- `src/backends/render_tui_ansi.nim`: full frames and stateful diff frames with truecolor
  `38;2;r;g;b`, 256-color `38;5;n` (grayscale-aware), 16-color `30..37/90..97` and mono mode
  (attributes only, no color SGR).
- `src/backends/platform_tui.nim`: POSIX termios raw mode, alternate screen, pending-sequence
  UTF-8/escape decoder, arrows/Home/End/PageUp/PageDown/Delete/Insert/Tab/Shift+Tab/modifiers,
  Alt+char, Ctrl shortcuts, SGR mouse (press/release/wheel, cell→logical px) and `WISP_TUI_COLOR`.
- `src/app/wisp_tui_runtime.nim`: `runWispTuiApp` mirrors `runWispApp` with the same
  `build(rt, theme)` closure API, `docHosts` previews, first-frame trim, diff-frame presents,
  color-mode detection (`NO_COLOR`/`WISP_TUI_COLOR`), optional `appState` autosave and runtime stats;
  `src/app/tui_playground_main.nim` is a 3-page live demo (`tools/tui_pty_smoke.py` smoke test).
- `src/app/showcase_tui_preview.nim` + `showcase_kit_panels.nim` TUI tab: 3 sample screens
  (Dashboard / Forms / Data), ANSI byte counts for all palette modes, idle diff stat, theme
  palette strip and `tuiBufferLines` preview.
- Tests: `tests/test_tui_render.nim` covers cells, box junctions, wide runes, color modes,
  `TuiStyle` modifiers, `NO_COLOR`/mono, decoration rect skip, rich-text underline bridge,
  diff frames and platform key/mouse parsing; `tools/tui_pty_smoke.py` runs the real demo under a PTY.

## Performance & fallback

- `RuntimeStats` (`WispRuntime.stats`): frames, rebuilds, presents, drawCmds;
  set `WISP_STATS=1` to print a summary on exit.
- Universal runtime features in `runWispApp` (showcase parity for every app):
  `runtimeTheme` cached resolver + `WISP_THEME_FILE` mtime live reload, `docHosts` document previews, `termHosts`/`makeTerminalOps` embedded terminals, `syncWidgetNativePopups` native select/popover/tooltip surfaces, `rtWindowControls`/`rtMinimize`/`rtToggleMaximize`/`rtClose` window chrome helpers, hover-only damage repaint, idle skip + heap reclaim, startup memory trim and desktop icon/dock integration. TUI runtime (`runWispTuiApp`) also wires document previews, memory trim on first frame, NO_COLOR/mono and state autosave.
- Layout fast path: `needsRetainedWidgetPrep` skips tree rebuilding when only
  retained-only state changes; `Widget` has a shallow-children copy mode
  (`beginShallowWidgetCopy`) used by `makeLayoutNode` so `LaidOutNode` stores a
  widget header instead of recursively cloning child subtrees (O(n²) eliminated;
  reconcile+layout 5.1 → 1.7 ms/frame, headless peak 43 → 23 MB). Generic
  `runWispApp` also skips idle `stepCoreFrame` work and reclaims heap pages after
  idle rebuilds (0-1 idle CPU ticks/s).
- `runWispApp` skips full widget tree rebuilds on pure pointer motion (only hover repaint).
- Renderer selection: GPU-first (`WISP_BACKEND=auto|gl` OpenGL 3.3; `vulkan` attempts
  Vulkan then falls back to GL), `software|cpu|sw` selects the deterministic CPU rasterizer
  (`initSoftwareRenderBackend`), and GL backend init failure falls back to CPU; if no GPU
  window/context can be created, `runWispApp` automatically falls back to the TUI runtime.
- `tools/theme_pack_gen.nim`, `tools/ui_lint.nim` validate pack/assets/schema/parser parity.

### Software-window present & GPU/memory optimizations
- X11 software window path (`initX11Platform(..., softwareOnly=true)` + `presentSoftwareFrameX11`) creates a window without GL/colormap and blits RGBA frames via XPutImage (BGRX conversion), so `WISP_BACKEND=software` can present on native X11/XWayland.
- `RenderBackend` initializes the 3D renderer lazily on the first `Scene3DFrame`; destroy is guarded.
- `GlRenderer` reuses grow-only VBO capacities (`nextVboCapacity`, `vboCaps`) instead of reallocating storage per batch; image texture cache bounded at `MaxCachedImages=512` with eviction order (`trimImageOrder`, `imageOrder`).
- Software/CPU presents accept a damage `Rect` (X11 XPutImage blits only the dirty region); `runWispApp` computes hover-only damage rects from old/new hovered node bounds and presents only that region, and full frame on structural rebuilds.
- Tests: `tests/test_render_fallback.nim` covers backend selection, grow-only VBO capacity policy, and bounded image eviction order.


## Runtime resource metrics

`src/app/runtime_metrics.nim` provides startup timing (`StartupMetrics`,
`msBetween`, `formatStartup`), binary size (`binarySizeBytes`, `formatBytes`),
live memory (`currentRssKb`, `peakRssKb` from `/proc/self/status`), and
`trimRuntimeMemory()` (yrc GC + `releaseFreePages` + Linux clean shared-lib
page trimming; see BACKENDS.md). Calls occur after platform init, renderer init
and first frame to keep both peak and steady-state RSS low; theme resolution is
cached in `wisp_showcase` and idle loops skip stepFrame/repaint (0 CPU ticks/s).
`showcase_bench.nim` reports bootstrap startup, binary size, RSS/peak, a
staged RAM breakdown (`boot` → `+themes` → `+layout+draw` → `after_loops` →
`after_reclaim`) with yrc heap total/occupied/free, and software-frame VRAM estimate.
The Benchmarks tab includes a **Copy benchmark text** button (`benchCopy`) that
copies the benchmark report plus live runtime stats through `ClipboardOps`; `wisp_showcase` live Benchmarks panel shows
startup breakdown, binary size, live RAM, estimated VRAM, frames/rebuilds/
presents/drawCmds. `WISP_SHOWCASE_AUTOBENCH=1` runs a 2s live window benchmark
and prints real startup/GPU frame/RAM/VRAM metrics.
