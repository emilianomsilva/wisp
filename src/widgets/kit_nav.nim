## Kit navigation & desktop chrome: toolbar, menu bar, context menu, drawer,
## split pane (draggable handle), responsive helper, shortcut registry,
## tooltip/popover wrappers.
## Layer 2.5 (widgets): imports contracts/* and sibling widget modules ONLY.

import std/strutils
import contracts/[events, geometry, nodes, style]
import core/icon_fallback
import ./[catalog, catalog_chrome, catalog_icons, constraints, gesture_dispatch, kit,
          navigator, theme, widget_types]

type
  KitShortcut* = object
    key*: string        ## single character or action name ("enter","escape","tab")
    ctrl*: bool
    shift*: bool
    action*: string

proc shortcutMatches(ev: TextInputEvent; s: KitShortcut): bool =
  if ev.ctrlDown != s.ctrl: return false
  if s.shift and not ev.shiftDown: return false
  let k = s.key.toLowerAscii()
  if k.len == 1:
    return ev.textInput.len > 0 and ev.textInput.toLowerAscii() == k
  case k
  of "enter", "return": ev.keyAction == kaEnter
  of "escape", "esc": ev.keyAction == kaEscape
  of "tab": ev.keyAction == kaTab
  of "backspace": ev.keyAction == kaBackspace
  of "delete": ev.keyAction == kaDelete
  of "left": ev.keyAction == kaLeft
  of "right": ev.keyAction == kaRight
  of "up": ev.keyAction == kaUp
  of "down": ev.keyAction == kaDown
  else: false

proc matchKitShortcut*(ev: TextInputEvent; shortcuts: openArray[KitShortcut]): string =
  ## Returns the action string for the first matching shortcut, else "".
  for s in shortcuts:
    if shortcutMatches(ev, s): return s.action
  ""

proc uiToolbar*(id: string; title = ""; actions: seq[Widget] = @[];
                center: Widget = Widget(visible: false);
                theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  if title.len > 0:
    ch.add(text(id = id & ":title", text = title, fontSize = theme.fontSizeLg,
                fontWeight = theme.fontWeightSemiBold, color = theme.textMain,
                theme = theme))
  if center.visible or center.id.len > 0 or center.children.len > 0:
    ch.add(expanded(child = center))
  else:
    ch.add(expanded(child = sizedBox()))
  for a in actions: ch.add(a)
  var bar = container(id = id, bg = theme.bgElevated, border = theme.border,
    borderWidth = 0.0'f32, padding = padXY(theme.spacingMd, theme.spacingSm),
    theme = theme,
    child = row(id = id & ":row", gap = kitSpace(theme, kspSm),
                crossAlign = caaCenter, children = ch))
  bar.styleNormal.hasEdgeBorders = true
  bar.styleNormal.edgeWidths = EdgeInsets(top: 0.0'f32, right: 0.0'f32,
                                          bottom: theme.borderWidth, left: 0.0'f32)
  bar.styleNormal.edgeColors = EdgeColors(top: theme.border, right: theme.border,
                                          bottom: theme.border, left: theme.border)
  bar

proc uiMenuBar*(id: string; labels: seq[string]; selected = -1'i32;
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i, lab in labels:
    let variant = if int32(i) == selected: bvPrimary else: bvGhost
    ch.add(button(id = id & ":m:" & $i, text = lab, variant = variant,
                  onEvent = onEvent, theme = theme))
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = ch)

proc uiContextMenu*(id: string; items: seq[string]; open = true;
                    triggerId = ""; theme = currentKitTheme()): Widget =
  popupMenu(id = id, items = items, open = open, triggerId = triggerId, theme = theme)

proc uiTooltip*(id: string; child: Widget; text: string; triggerId = "";
                open = false): Widget =
  toolTip(id = id, child = child, text = text, triggerId = triggerId, open = open)

proc uiPopover*(id: string; content: seq[Widget]; theme = currentKitTheme()): Widget =
  ## Anchored elevated surface (place inside an overlay/stack host).
  var cw = uiCard(id = id, children = content, theme = theme)
  cw.styleNormal = withElevation(theme, baseVisualStyle(theme, theme.bgElevated,
    theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32,
    theme.borderWidth, theme.radiusLg), 3'i32)
  cw

proc uiDrawer*(id: string; child: Widget; open = true;
               width = 0.0'f32; theme = currentKitTheme()): Widget =
  if not open: return sizedBox(w = 0.0'f32, h = 0.0'f32)
  let w = if width > 0.0'f32: width else: theme.spacingLg * 12.0'f32
  var d = container(id = id, bg = theme.bgElevated, border = theme.border,
    borderWidth = theme.borderWidth, radius = theme.radiusLg,
    padding = padAll(theme.spacingMd), fixedW = w, theme = theme, child = child)
  d.styleNormal.shadow = shadowForElevation(theme, 2'i32)
  d

proc uiSplitPane*(id: string; first: Widget; second: Widget; ratio = 0.35'f32;
                  onResize: nil proc (delta: float32) {.closure.} = nil;
                  theme = currentKitTheme()): Widget =
  ## Draggable splitter: the handle reports horizontal pan deltas to
  ## `onResize`; the caller updates the ratio and rebuilds.
  var handle = container(id = id & ":grip", bg = theme.border, border = theme.border,
    borderWidth = 0.0'f32, radius = theme.radiusSm, fixedW = theme.spacingSm,
    fixedH = theme.spacingLg * 2.0'f32, theme = theme)
  var grip = handle
  if onResize != nil:
    let cb = onResize
    grip = gestureDetector(id = id & ":handle", child = handle,
      onGesture = proc (ev: UiEvent) {.closure.} =
        if ev.kind == evPanUpdate: cb(ev.deltaX))
  else:
    grip = gestureDetector(id = id & ":handle", child = handle)
  let f1 = max(1'i32, int32(clamp(ratio, 0.05'f32, 0.95'f32) * 100.0'f32))
  let f2 = max(1'i32, 100'i32 - f1)
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = @[
    expanded(flex = f1, child = first),
    grip,
    expanded(flex = f2, child = second)
  ])

proc uiResponsive*(width: float32; narrow: Widget; wide: Widget;
                   threshold = 720.0'f32): Widget =
  ## Simple responsive breakpoint: picks `narrow` below threshold.
  if width < threshold: narrow else: wide

proc uiWindowControlButton*(id: string; kind: IconKind; danger: bool;
                            onPress: nil proc () {.closure.} = nil;
                            theme = currentKitTheme()): Widget =
  ## Compact flat caption button (min/max/close) driven by windowControl tokens.
  let wc = theme.windowControl
  var btn = iconButton(id, fallbackIconSpec(kind), semanticLabel = id,
                       iconSize = wc.iconSize, onPress = onPress, theme = theme)
  btn.fixedW = wc.width
  btn.fixedH = wc.height
  let r = theme.radiusSm
  btn.styleNormal.bgColor = Color()
  btn.styleNormal.borderColor = Color()
  btn.styleNormal.borderWidth = wc.borderWidth
  btn.styleNormal.textColor = theme.textMuted
  btn.styleNormal.radius = r
  btn.styleHover.borderWidth = wc.borderWidth
  btn.styleActive.borderWidth = wc.borderWidth
  btn.styleFocus.borderWidth = wc.borderWidth
  btn.styleNormal.padding = padAll(0.0'f32)
  btn.styleHover.padding = padAll(0.0'f32)
  btn.styleActive.padding = padAll(0.0'f32)
  btn.styleFocus.padding = padAll(0.0'f32)
  btn.styleHover.radius = r
  btn.styleActive.radius = r
  btn.styleFocus.radius = r
  if danger:
    btn.styleHover.bgColor = theme.danger
    btn.styleHover.borderColor = theme.danger
    btn.styleHover.textColor = theme.onDanger
    btn.styleActive.bgColor = theme.dangerActive
    btn.styleActive.textColor = theme.onDanger
  else:
    btn.styleHover.bgColor = theme.surfaceHighest
    btn.styleHover.borderColor = Color()
    btn.styleHover.textColor = theme.textMain
    btn.styleActive.bgColor = theme.surfaceHigh
    btn.styleActive.textColor = theme.textMain
  btn

proc uiWindowControls*(isMaximized = false; onMin, onMax, onClose: nil proc () {.closure.} = nil;
                       minId = "winMin"; maxId = "winMax"; closeId = "winClose";
                       theme = currentKitTheme()): Widget =
  ## Default window caption controls: compact, flat, 2px-spaced cluster.
  row(id = "winCtrls", gap = max(2.0'f32, theme.spacingXs * 0.5'f32),
      crossAlign = caaCenter, children = @[
    uiWindowControlButton(minId, ikRemove, false, onMin, theme),
    uiWindowControlButton(maxId, ikStop, false, onMax, theme),
    uiWindowControlButton(closeId, ikClose, true, onClose, theme)
  ])
