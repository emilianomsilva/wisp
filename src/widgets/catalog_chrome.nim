## Chrome constructors: app/navigation bars, tabs, switch, chip, progress.
## Layer 2.5 (widgets): imports contracts/*, ./[theme, widget_types, catalog] ONLY.

import contracts/[events, geometry, style]
import ./[catalog, theme, widget_types]

proc appBar*(id: string; title = ""; leading: Widget = Widget(visible: false);
             actions: seq[Widget] = @[]; bottom: Widget = Widget(visible: false);
             theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "appBar")
  var rowCh: seq[Widget] = @[]
  if visW(leading): rowCh.add(leading)
  ## AUDIT §5.2: title uses the fontSizeTitle ramp (was body size).
  var titleW = text(id = id & ":title", text = title, theme = theme)
  titleW.styleNormal.fontSize = theme.fontSizeTitle
  titleW.styleNormal.lineHeight = theme.fontSizeTitle * theme.lineHeightRatio
  titleW.styleNormal.fontWeight = theme.fontWeightSemiBold
  rowCh.add(titleW)
  rowCh.add(expanded(child = sizedBox()))
  for a in actions:
    if visW(a): rowCh.add(a)
  let barRow = row(id = id & ":bar", gap = theme.spacingSm,
                   padding = padXY(theme.spacingSm + theme.spacingXs, theme.spacingSm),
                   children = rowCh)
  var ch: seq[Widget] = @[barRow]
  if visW(bottom):
    ch = @[column(id = id & ":col", gap = 0.0'f32, children = @[barRow, bottom])]
  var sty = baseVisualStyle(theme, theme.bgElevated, theme.border, theme.textMain,
                            theme.fontWeightSemiBold, 0.0'f32, theme.borderWidth, 0.0'f32)
  ## AUDIT §5.2: bottom hairline only (was a 4-sided border box).
  sty.hasEdgeBorders = true
  sty.edgeWidths = EdgeInsets(top: 0.0'f32, right: 0.0'f32,
                              bottom: theme.borderWidth, left: 0.0'f32)
  sty.edgeColors = EdgeColors(top: theme.border, right: theme.border,
                              bottom: theme.border, left: theme.border)
  sty.borderWidth = 0.0'f32
  Widget(id: id, kind: wkAppBar, fixedW: -1.0'f32, fixedH: -1.0'f32,
         styleNormal: sty, hasExplicitStyle: true, text: title, visible: true, children: ch)

proc makeTabGroup(id: string; labels: seq[string]; selectedIndex: int32;
                  style: TabGroupStyle; theme: ThemeData; fixedW = -1.0'f32;
                  onEvent: nil proc (ev: UiEvent) {.closure.} = nil): Widget =
  ## Single implementation for every tab/navigation strip preset: the buttons
  ## share role="tab" and retained selection; TabGroupStyle only chooses layout
  ## orientation (row/column) and joined-corner styling.
  let baseVariant = if style == tgNavRail: bvNav else: bvDefault
  let prefix = if style == tgSegmented: ":opt:" else: ":tab:"
  var btns: seq[Widget] = @[]
  for i, lab in labels:
    var tb = button(id & prefix & $i, lab, "",
                    (if int32(i) == selectedIndex: bvPrimary else: baseVariant),
                    onEvent = onEvent, theme = theme)
    tb.semRole = "tab"
    if style == tgSegmented:
      applyJoinedTabStyle(tb.styleNormal, i, labels.len, theme)
      applyJoinedTabStyle(tb.styleHover, i, labels.len, theme)
      applyJoinedTabStyle(tb.styleActive, i, labels.len, theme)
      applyJoinedTabStyle(tb.styleFocus, i, labels.len, theme)
    btns.add(tb)
  let bg = if style == tgSegmented: theme.bgSurface else: theme.bgElevated
  let radius = if style == tgSegmented: theme.radiusMd else: 0.0'f32
  let sty = baseVisualStyle(theme, bg, theme.border, theme.textMain,
                            theme.fontWeightRegular, 0.0'f32, theme.borderWidth, radius)
  var ch: seq[Widget] = @[]
  case style
  of tgNavRail:
    ch = @[column(id = id & ":col", gap = theme.spacingSm - theme.spacingXs / 2.0'f32,
                  padding = padAll(theme.spacingSm), children = btns)]
  of tgSegmented:
    ch = btns
  of tgTabs, tgNavBar:
    ch = @[row(id = id & ":row", gap = theme.spacingXs,
               padding = padAll(theme.spacingSm - theme.spacingXs / 2.0'f32), children = btns)]
  Widget(id: id, kind: wkTabBar, fixedW: fixedW, fixedH: -1.0'f32,
         styleNormal: sty, hasExplicitStyle: true, onEvent: onEvent,
         hasTabSel: true, tabSel: selectedIndex, tabStyle: style, visible: true,
         children: ch)

proc navigationBar*(id: string; labels: seq[string]; selectedIndex = 0'i32;
                    theme = defaultDarkTheme();
                    onEvent: nil proc (ev: UiEvent) {.closure.} = nil): Widget =
  requireWidgetId(id, "navigationBar")
  makeTabGroup(id, labels, selectedIndex, tgNavBar, theme, onEvent = onEvent)

proc navigationRail*(id: string; labels: seq[string]; selectedIndex = 0'i32;
                     fixedW = -1.0'f32; theme = defaultDarkTheme();
                     onEvent: nil proc (ev: UiEvent) {.closure.} = nil): Widget =
  requireWidgetId(id, "navigationRail")
  makeTabGroup(id, labels, selectedIndex, tgNavRail, theme, fixedW = fixedW,
               onEvent = onEvent)

proc tabBar*(id: string; labels: seq[string]; selectedIndex = 0'i32;
             onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
             theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "tabBar")
  makeTabGroup(id, labels, selectedIndex, tgTabs, theme, onEvent = onEvent)

proc tabView*(id: string; selectedIndex: int32; pages: seq[Widget];
              onEvent: nil proc (ev: UiEvent) {.closure.} = nil): Widget =
  requireWidgetId(id, "tabView")
  var ch: seq[Widget] = @[]
  if selectedIndex >= 0'i32 and int(selectedIndex) < pages.len:
    ch = @[pages[int(selectedIndex)]]
  Widget(id: id, kind: wkTabView, fixedW: -1.0'f32, fixedH: -1.0'f32,
         hasTabSel: true, tabSel: selectedIndex, pages: pages, onEvent: onEvent,
         visible: true, children: ch)

proc switchCtl*(id: string; on: bool; label = ""; disabled = false;
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "switchCtl")
  let pad = EdgeInsets(top: theme.spacingXs, right: theme.spacingSm, bottom: theme.spacingXs, left: theme.spacingXs)
  let med = theme.fontWeightMedium
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  let sh = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  Widget(id: id, kind: wkSwitch, fixedW: -1.0'f32, fixedH: theme.controlHeightXs,
         styleNormal: sn, styleHover: sh, styleActive: sh, styleFocus: sh,
         hasExplicitStyle: true, cursor: ckPointer, text: label,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs, disabled: disabled,
         checked: on, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc chip*(id: string; label: string; selected = false;
           onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
           theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "chip")
  ## AUDIT §5.2: distinct hover/active/focus state layers (was one style
  ## for every state); selected fg is the AA onAccent token.
  let bg = if selected: theme.accent else: theme.bgElevated
  let fg = if selected: theme.onAccent else: theme.textMain
  let pad = EdgeInsets(top: theme.spacingXs,
                       right: theme.spacingSm + theme.spacingXs / 2.0'f32,
                       bottom: theme.spacingXs,
                       left: theme.spacingSm + theme.spacingXs / 2.0'f32)
  let med = theme.fontWeightMedium
  let bw = theme.borderWidth
  let sn = baseVisualStyle(theme, bg, theme.border, fg, med, 0.0'f32, bw, theme.radiusLg, pad)
  let hovBg = if selected: theme.accentHover else: stateLayer(theme.bgElevated, theme.textMain, theme.stateHoverAlpha)
  let actBg = if selected: theme.accentActive else: stateLayer(theme.bgElevated, theme.textMain, theme.stateActiveAlpha)
  let sh = baseVisualStyle(theme, hovBg, theme.accent, fg, med, 0.0'f32, bw, theme.radiusLg, pad)
  var sa = baseVisualStyle(theme, actBg, theme.accentActive, fg, med, 0.0'f32, bw, theme.radiusLg, pad)
  applyPressFeedback(sa)
  var sf = sh
  applyFocusRing(sf, theme)
  Widget(id: id, kind: wkChip, fixedW: -1.0'f32, fixedH: -1.0'f32,
         styleNormal: sn, styleHover: sh, styleActive: sa, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckPointer, text: label,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs,
         checked: selected, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc progressLinear*(id: string; value: float32; indeterminate = false;
                     fixedW = -1.0'f32; theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "progressLinear")
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, theme.radiusSm)
  Widget(id: id, kind: wkProgress, fixedW: fixedW, fixedH: 16.0'f32,
         styleNormal: sn, hasExplicitStyle: true, cursor: ckDefault,
         progValue: clamp(value, 0.0'f32, 1.0'f32), progIndeterminate: indeterminate,
         accentColor: theme.accent, visible: true)

proc progressCircular*(id: string; value: float32; indeterminate = false;
                       size = 40.0'f32; theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "progressCircular")
  let d = max(8.0'f32, size)
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, d * 0.5'f32)
  Widget(id: id, kind: wkProgress, fixedW: d, fixedH: d,
         styleNormal: sn, hasExplicitStyle: true, cursor: ckDefault,
         progValue: clamp(value, 0.0'f32, 1.0'f32), progIndeterminate: indeterminate,
         circular: true, accentColor: theme.accent, visible: true)

proc badge*(id: string; label: string; theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "badge")
  # Pill-ish badge: half of the 20px height; font uses the Xs token.
  let sn = baseVisualStyle(theme, theme.danger, Color(), theme.onDanger,
                           theme.fontWeightSemiBold, theme.fontSizeXs, 0.0'f32, 10.0'f32)
  Widget(id: id, kind: wkBadge, fixedW: -1.0'f32, fixedH: 20.0'f32,
         styleNormal: sn, hasExplicitStyle: true, text: label,
         overflowPolicy: opClip, minFontSize: theme.fontSizeXs, visible: true)

proc badgeOn*(id: string; child: Widget; label: string;
              theme = defaultDarkTheme()): Widget =
  ## AUDIT §5.2: badge anchored to a child's top-right corner via wkStack +
  ## wkPositioned (the standalone badge() pill could not overlay anything).
  requireWidgetId(id, "badgeOn")
  let posBadge = Widget(id: id & ":pos", kind: wkPositioned, posR: 0.0'f32, posT: 0.0'f32,
                        visible: true, children: @[badge(id & ":badge", label, theme)])
  stack(id = id, children = @[child, posBadge])

proc avatar*(id: string; imgId = ""; initials = ""; radius = 20.0'f32;
             theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "avatar")
  let d = max(4.0'f32, radius * 2.0'f32)
  let sn = baseVisualStyle(theme, theme.bgElevated, theme.border, theme.textMain,
                           theme.fontWeightSemiBold, 0.0'f32, theme.borderWidth, radius, EdgeInsets(), taCenter)
  Widget(id: id, kind: wkAvatar, fixedW: d, fixedH: d,
         styleNormal: sn, hasExplicitStyle: true, text: initials, imgId: imgId,
         accentColor: theme.accent, visible: true)

proc searchBar*(id: string; hint = "";
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = defaultDarkTheme()): Widget =
  ## Alias for `textInput` with a search hint placeholder (same wkTextInput
  ## host, styling, focus/selection and events).
  requireWidgetId(id, "searchBar")
  textInput(id = id, placeholder = hint, onEvent = onEvent, theme = theme)

proc segmented*(id: string; options: seq[string]; selectedIndex = 0'i32;
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = defaultDarkTheme()): Widget =
  ## Joined segmented button strip: preset of wkTabBar (tgSegmented).
  requireWidgetId(id, "segmented")
  makeTabGroup(id, options, selectedIndex, tgSegmented, theme, onEvent = onEvent)

proc rangeSlider*(id: string; minValue: float32; maxValue: float32; lo: float32; hi: float32;
                  step = 0.0'f32; disabled = false;
                  onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                  theme = defaultDarkTheme()): Widget =
  ## Dual-thumb mode of `slider` (same wkSlider kind, events and drawing).
  requireWidgetId(id, "rangeSlider")
  let effMax = max(minValue + 0.0001'f32, maxValue)
  var loV = clamp(lo, minValue, effMax)
  var hiV = clamp(hi, minValue, effMax)
  if loV > hiV:
    let tmp = loV; loV = hiV; hiV = tmp
  result = slider(id = id, minValue = minValue, maxValue = effMax, step = step,
                  value = hiV, disabled = disabled, onEvent = onEvent, theme = theme)
  result.isRange = true
  result.rangeLo = loV
  result.rangeHi = hiV
