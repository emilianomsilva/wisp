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
