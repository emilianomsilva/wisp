# wisp Architecture

**wisp** is a native compiled GUI library for **Nimony (Nim 3) 6.0.0+** built around strict layer isolation, deterministic headless layout/logic, swappable OS/GPU backends, and a reusable app runtime that gives every app the same polished defaults.

## Layers

```text
src/
├── wisp.nim        # Public umbrella (re-exports contracts + core + widgets)
├── contracts/      # Layer 1 — Pure value types matching spec/*.json
├── core/           # Layer 2 — Headless engine (no OS/GPU/FFI)
├── widgets/        # Layer 2.5 — Declarative widget engine, kit & reconciler
├── backends/       # Layer 3 — OS/GPU/font/FFI adapters
└── app/            # Layer 4 — Runtime, state, tools and desktop applications
```

### Dependency Rules
- `contracts/` imports only pure Nimony stdlib types (zero OS, display, GPU, or C imports).
- `core/` imports `contracts/` and pure stdlib modules.
- `widgets/` imports `contracts/` and `core/`.
- `wisp.nim` re-exports only `contracts/`, `core/`, and `widgets/` so downstream headless consumers never pull in display or GPU libraries.
- `backends/` owns windowing, OpenGL/Vulkan/software rasterization, font rasterization/shaping, PTY/TUI, desktop integration, and accessibility bindings.
- `app/` wires everything together into the runtime (`wisp_runtime`), state store, tools and desktop applications.

## Key Modules

| Area | Modules |
|---|---|
| Contracts | `contracts/geometry, style, events, draw_cmd, nodes, typography_types, widget_types, terminal_types, ...` |
| Core engine | `core/flex_layout, reconciler, text_* , multiline_text, document_view, rich_text, syntax_highlight, scene2d/3d, terminal`, `core/ir_loader*` |
| Widgets / Kit | `widgets/catalog*, flex_*, reconciler*, theme*, theme_presets*, kit*.nim, document_widget, terminal_widget` |
| Backends | `backends/render_gl*, render_vulkan*, render_software*, render_tui*, platform_native, platform_x11*, platform_wayland*, platform_win32*, platform_cocoa*, pty_*, desktop_integration, app_icon_data` |
| App runtime | `app/wisp_runtime, runtime_state, runtime_metrics, native_popup_host, bootstrap, showcase_*` |
| Editor | `app/showcase_editor_panel, editor_typst` |
| Tools | `tools/ui_lint, theme_pack_gen, tui_pty_smoke.py, audit/*, wasm/*` |

## Universal Runtime Architecture (`runWispApp`)

Any app built with wisp supplies a `themeProvider` and `build(rt, theme)` closure to `runWispApp(title, width, height, minW, minH, ...)`. The runtime owns all showcase-grade defaults so apps do not reimplement them:

- **State persistence** (`runtime_state.nim`): restores/saves `window.width`/`window.height`; `WispRuntime.state: AppState` autosaves dirty settings every 500 ms and on exit (`WISP_STATE_DIR` overrides `$XDG_CONFIG_HOME/wisp/<id>.json`). Custom loops can call `stateWindowSize`, `stateTrackWindow`, `maybeAutosaveState`.
- **Themes** (`widgets/theme_presets.nim` + `wisp_runtime.runtimeTheme`): 17 embedded FOSS-style packs with a one-entry `themeByName` parse cache and a `runtimeTheme(fallbackJson, light)` resolver that caches JSON parsing, honors `WISP_THEME` pack overrides, and hot-reloads `WISP_THEME_FILE` when its mtime changes (the runtime triggers a rebuild).
- **Document previews**: after reconcile, `collectDocumentHosts` snapshots document nodes; each frame `stepDocumentWidgets` handles wheel/hover/link/task input and updates the table passed to `buildFrameDrawCmds` as `docHosts`. `uiMarkdown` uses a content-hash `blocksVersion` so same-block-count edits refresh the preview.
- **Embedded terminal**: `makeTerminalOps()` + `stepTerminalWidgets` produce `termHosts` for `buildFrameDrawCmds`, with active-frame pacing while a PTY is attached.
- **Native OS popups**: `NativePopupHost` + `syncWidgetNativePopups` promote open select/popover/tooltip widgets to native OS surfaces where the backend supports it.
- **Window chrome**: `rtWindowControls(rt, theme)` returns the compact `uiWindowControls` cluster; `rtMinimize`/`rtToggleMaximize`/`rtClose` queue native window actions handled by the loop. Tokens live in `ThemeData.windowControl` (26×22, icon 11, flat border 0) and are JSON-overridable.
- **Low CPU / low RAM**: hover-only damage repaint (tight rect from old/new hovered nodes), idle skip of `stepCoreFrame`/present, idle `reclaimHeapMemory`, startup/first-frame `trimRuntimeMemory`, minimal font bootstrap, cached theme parsing, lazy 3D renderer and grow-only VBOs.
- **Desktop integration**: on Linux, `initNativePlatform` calls `ensureDesktopIntegration` to install `$XDG_DATA_HOME/applications/wisp.desktop` + hicolor PNG/SVG; X11 sets `WM_CLASS` + `_GTK_APPLICATION_ID` + `_NET_WM_ICON`; Wayland sets `xdg_toplevel.app_id`; Win32 uses `WM_SETICON`; Cocoa uses `setApplicationIconImage:`.
- **Benchmark hook**: `WISP_AUTOBENCH=1` runs a generic 120-frame/2 s live benchmark printing startup breakdown, binary size, RSS/peak, estimated VRAM and frame stats (used for smoke testing any runtime app).

### TUI Runtime (`runWispTuiApp`)

`app/wisp_tui_runtime.nim` mirrors the same `build(rt, theme)` closure API for terminal cells: document hosts, first-frame trim, `NO_COLOR`/`tcmMono`, truecolor/256/16 SGR, Ratatui-style `TuiStyle`/modifiers, box-drawing junctions, Unicode width, stateful diff frames and `appState` autosave. `backends/platform_tui.nim` handles raw termios mode, UTF-8 key decoding and SGR mouse.

## Layout / Reconciliation Fast Paths

`buildFrameDrawCmds` consumes a `ScreenIR` of `InteractiveNode`s produced by `reconcileAndLayout`. Two optimizations keep interactions cheap:
- `needsRetainedWidgetPrep` skips tree rebuilding when only retained-only state changes.
- `Widget` has a shallow-children copy mode (`beginShallowWidgetCopy`) used by `makeLayoutNode` so layout snapshots store a widget header instead of recursively copying child subtrees, eliminating O(n²) copies. Reconcile+layout dropped from ~5 ms to ~1.6 ms/frame and headless peak memory from 43 MB to ~18 MB.

## Text, Syntax & Preview Pipeline

- `textInput`/`textArea` `evChange` events carry the new full text in `payload`; text areas keep wrap/syntax caches keyed by revision/palette.
- `core/syntax_highlight.nim` implements pure-Nimony lexers for Markdown/Typst/Nim with a per-line state cache (`syntaxHighlightIncremental`) so localized edits reuse unchanged lines; runs feed `DecorationRun` colors into `emitTextAreaDrawCmds`.
- `rich_text` underline spans emit `cmdText.underline` plus a `cmdRect.isTextDecoration`; native renderers draw the rect, TUI skips it and applies SGR 4.
- `core/draw_cmd`/`spec/draw_cmd_schema_v2.json` carry text modifiers (`underline`, `strikethrough`, `dim`, `inverse`) and `isTextDecoration`.

## Design Principles
1. **Memory safety**: `--mm:yrc` (thread-safe reference counting with cycle collection), explicit nilability (`nil T`, `nil pointer`, `nil proc`), and `--boundchecks:on`.
2. **Simplicity & speed**: flat value types, deterministic frame stepping, zero runtime browser/WebView overhead.
3. **Cross-platform**: pure-Nim core/widgets with native Linux (Wayland/X11), Windows (Win32/WGL/ConPTY), macOS (Cocoa), software and TUI backends.
4. **Explicit errors**: `{.raises.}` and `ErrorCode` throughout (no bare `except:` or string-heavy exceptions).
5. **Zero-cost dev tooling**: catalogs, linters, templates and snapshots live in `assets/`, `docs/`, `tools/`, `templates/` and are never imported by the runtime.
