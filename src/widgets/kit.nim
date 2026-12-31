## High-level LLM-friendly UI kit (Phase 4): one import, token-only API.
## Layer 2.5 (widgets): imports contracts/*, core/icon_fallback and sibling
## widget modules ONLY. No raw colors, no pixel literals: every visual value
## comes from the active ThemeData (tokens) and every component has polished
## defaults. Low-level catalog constructors remain available as the escape hatch.

import std/[strutils, tables]
import contracts/[events, geometry, nodes, style, widget_types]
import core/icon_fallback
import ./[catalog, catalog_chrome, catalog_surfaces, catalog_icons,
          catalog_media, constraints, kit_icon_map, navigator, scroll_widgets, theme, theme_ext, widget_types]
export kit_icon_map

type
  KitSpace* = enum
    kspNone, kspXs, kspSm, kspMd, kspLg, kspXl
  KitRadius* = enum
    krdNone, krdSm, krdMd, krdLg, krdXl
  KitTone* = enum
    ktnNeutral, ktnPrimary, ktnSuccess, ktnWarning, ktnDanger, ktnInfo
  KitSize* = enum
    kszXs, kszSm, kszMd, kszLg
  KitTextRole* = enum
    ktrDisplay, ktrHeadline, ktrTitle, ktrSubtitle, ktrBody, ktrLabel, ktrCaption, ktrCode
  KitMotion* = enum
    kmFast, kmNormal, kmSlow

var kitTheme*: ThemeData = defaultDarkTheme()
  ## Active theme for kit defaults. Set with `useKitTheme` (the app's
  ## `buildTree` calls it once per frame) or scope with `withKitTheme`.

proc currentKitTheme*(): ThemeData {.inline.} =
  {.cast(assumeSync).}:
    result = kitTheme

proc useKitTheme*(t: ThemeData) {.inline.} =
  {.cast(assumeSync).}:
    kitTheme = t

proc withKitTheme*(t: ThemeData; body: proc () {.closure.}) =
  {.cast(assumeSync).}:
    let prev = kitTheme
    kitTheme = t
    body()
    kitTheme = prev

proc kitSpace*(t: ThemeData; s: KitSpace): float32 =
  case s
  of kspNone: 0.0'f32
  of kspXs: t.spacingXs
  of kspSm: t.spacingSm
  of kspMd: t.spacingMd
  of kspLg: t.spacingLg
  of kspXl: t.spacingXl

proc kitRadius*(t: ThemeData; r: KitRadius): float32 =
  case r
  of krdNone: 0.0'f32
  of krdSm: t.radiusSm
  of krdMd: t.radiusMd
  of krdLg: t.radiusLg
  of krdXl: t.radiusXl

proc kitFontSize*(t: ThemeData; s: KitSize): float32 =
  case s
  of kszXs: t.fontSizeXs
  of kszSm: t.fontSizeSm
  of kszMd: t.fontSizeBase
  of kszLg: t.fontSizeLg

proc kitId*(prefix, label: string): string =
  ## Deterministic fallback id from a label (only used when caller omits id).
  result = prefix
  for ch in label.toLowerAscii():
    if ch in {'a'..'z', '0'..'9'}: result.add(ch)
    elif result.len == 0 or result[^1] != '_': result.add('_')

proc kitToneColors*(t: ThemeData; tone: KitTone): tuple[bg, border, fg: Color] =
  case tone
  of ktnNeutral: (t.bgElevated, t.border, t.textMain)
  of ktnPrimary: (t.accent, t.accentHover, t.onAccent)
  of ktnSuccess: (t.success, t.successHover, t.onSuccess)
  of ktnWarning: (t.warning, t.warningHover, t.onWarning)
  of ktnDanger: (t.danger, t.dangerHover, t.onDanger)
  of ktnInfo: (t.info, t.infoHover, t.onInfo)

proc kitTextStyle*(t: ThemeData; role: KitTextRole): VisualStyle =
  ## Semantic typography roles backed by defaultTextTheme tokens.
  let tt = defaultTextTheme(t)
  let key = case role
    of ktrDisplay: "displayLarge"
    of ktrHeadline: "headlineMedium"
    of ktrTitle: "titleLarge"
    of ktrSubtitle: "titleMedium"
    of ktrBody: "bodyMedium"
    of ktrLabel: "labelLarge"
    of ktrCaption: "labelSmall"
    of ktrCode: "bodyMedium"
  result = tt.getOrDefault(key, baseVisualStyle(t, Color(), Color(), t.textMain))
  if role == ktrCode: result.monospace = true

proc uiText*(text: string; role = ktrBody; color = Color(); id = "";
             align = taLeft; wrapText = false; theme = currentKitTheme()): Widget =
  var sty = kitTextStyle(theme, role)
  if color.a > 0'u8: sty.textColor = color
  sty.textAlign = align
  Widget(id: id, kind: wkText, fixedW: -1.0'f32, fixedH: -1.0'f32,
         styleNormal: sty, hasExplicitStyle: true, text: text,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs,
         wrapText: wrapText, visible: true)

proc kitMotionDuration*(t: ThemeData; m: KitMotion): float32 =
  case m
  of kmFast: t.motionFast
  of kmNormal: t.motionNormal
  of kmSlow: t.motionSlow

proc withDensity*(t: ThemeData; compact: bool): ThemeData =
  ## Density preset derived from tokens: compact scales spacing/strokes/radii;
  ## font sizes stay readable. No JSON edits required.
  result = t
  if compact:
    result.spacingXs = t.spacingXs * 0.75'f32
    result.spacingSm = t.spacingSm * 0.75'f32
    result.spacingMd = t.spacingMd * 0.75'f32
    result.spacingLg = t.spacingLg * 0.75'f32
    result.spacingXl = t.spacingXl * 0.75'f32
    result.radiusSm = t.radiusSm * 0.75'f32
    result.radiusMd = t.radiusMd * 0.75'f32
    result.radiusLg = t.radiusLg * 0.75'f32
    result.controlHeightXs = t.controlHeightXs * 0.875'f32
    result.controlHeightSm = t.controlHeightSm * 0.875'f32
    result.controlHeightMd = t.controlHeightMd * 0.875'f32

proc uiVStack*(children: seq[Widget]; gap = kspMd; padding = kspNone;
               mainAlign = maaStart; crossAlign = caaStretch;
               id = ""; theme = currentKitTheme()): Widget =
  column(id = id, gap = kitSpace(theme, gap), padding = padAll(kitSpace(theme, padding)),
         mainAlign = mainAlign, crossAlign = crossAlign, children = children)

proc uiHStack*(children: seq[Widget]; gap = kspSm; padding = kspNone;
               mainAlign = maaStart; crossAlign = caaCenter;
               id = ""; theme = currentKitTheme()): Widget =
  row(id = id, gap = kitSpace(theme, gap), padding = padAll(kitSpace(theme, padding)),
      mainAlign = mainAlign, crossAlign = crossAlign, children = children)

proc uiSpacer*(height = kspMd; theme = currentKitTheme()): Widget =
  sizedBox(w = 1.0'f32, h = kitSpace(theme, height))

proc uiSection*(id: string; title: string; children: seq[Widget]; description = "";
                gap = kspSm; theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  if title.len > 0:
    ch.add(text(id = id & ":title", text = title, fontSize = theme.fontSizeLg,
                fontWeight = theme.fontWeightSemiBold, color = theme.textMain, theme = theme))
  if description.len > 0:
    ch.add(text(id = id & ":desc", text = description, fontSize = theme.fontSizeSm,
                color = theme.textMuted, theme = theme))
  for c in children: ch.add(c)
  column(id = id, gap = kitSpace(theme, gap), crossAlign = caaStretch, children = ch)

proc uiCard*(id: string; children: seq[Widget]; title = ""; subtitle = "";
             actions: seq[Widget] = @[]; footer: Widget = Widget(visible: false);
             hoverable = false; gap = kspSm; theme = currentKitTheme()): Widget =
  var body: seq[Widget] = @[]
  if title.len > 0 or subtitle.len > 0 or actions.len > 0:
    var head: seq[Widget] = @[]
    if title.len > 0:
      head.add(text(id = id & ":title", text = title, fontSize = theme.fontSizeLg,
                    fontWeight = theme.fontWeightSemiBold, theme = theme))
    if subtitle.len > 0:
      head.add(text(id = id & ":sub", text = subtitle, fontSize = theme.fontSizeSm,
                    color = theme.textMuted, theme = theme))
    var hdrCh: seq[Widget] = @[]
    if head.len > 0:
      hdrCh.add(expanded(child = column(id = id & ":head", gap = kitSpace(theme, kspXs), children = head)))
    for a in actions: hdrCh.add(a)
    body.add(row(id = id & ":hdr", gap = kitSpace(theme, kspSm), crossAlign = caaCenter, children = hdrCh))
  for c in children: body.add(c)
  if footer.visible or footer.id.len > 0 or footer.children.len > 0:
    body.add(divider(id = id & ":fdiv", color = theme.border, theme = theme))
    body.add(footer)
  var cw = card(id = id, child = column(id = id & ":body", gap = kitSpace(theme, gap), children = body),
                theme = theme)
  if hoverable:
    cw.styleHover = withElevation(theme, baseVisualStyle(theme, theme.bgElevated, theme.border,
      theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, theme.radiusLg), 2'i32)
    cw.cursor = ckPointer
  cw

proc uiButton*(label: string; id = ""; variant = bvDefault; iconKind = ikNone;
               iconName = ""; loading = false; disabled = false;
               onPress: nil proc () {.closure.} = nil;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = currentKitTheme()): Widget =
  let bid = if id.len > 0: id else: kitId("btn_", label)
  let ik = if iconKind != ikNone: iconKind elif iconName.len > 0: kitIconKindByName(iconName) else: ikNone
  let txt = if loading: label & " …" else: label
  let dis = disabled or loading
  if ik != ikNone:
    buttonWithIcon(bid, fallbackIconSpec(ik), text = txt, variant = variant,
                   disabled = dis, onPress = onPress, onEvent = onEvent, theme = theme)
  else:
    button(id = bid, text = txt, variant = variant, disabled = dis,
           onPress = onPress, onEvent = onEvent, theme = theme)

proc uiIconButton*(iconKind: IconKind; label: string; id = ""; tooltip = "";
                   disabled = false; onPress: nil proc () {.closure.} = nil;
                   onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                   theme = currentKitTheme()): Widget =
  let bid = if id.len > 0: id else: kitId("icon_", label)
  let sem = if label.len > 0: label else: "Icon"
  fallbackIconButton(bid, iconKind, semanticLabel = sem, tooltip = tooltip,
                     onPress = onPress, onEvent = onEvent, disabled = disabled,
                     iconSize = theme.iconSizeMd, theme = theme)


proc uiIconByName*(name: string; size = 0.0'f32; label = ""; id = "";
                   tooltip = ""; onPress: nil proc () {.closure.} = nil;
                   theme = currentKitTheme()): Widget =
  let kind = kitIconKindByName(name)
  let iid = if id.len > 0: id else: kitId("icon_", name)
  if onPress != nil or label.len > 0:
    uiIconButton(kind, label, iid, tooltip, onPress = onPress, theme = theme)
  else:
    fallbackIcon(iid, kind, size, label, theme)

proc uiTextField*(label: string; placeholder = ""; id = ""; helper = "";
                  errorText = ""; disabled = false;
                  onChange: nil proc (ev: UiEvent) {.closure.} = nil;
                  onSubmit: nil proc () {.closure.} = nil;
                  onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                  theme = currentKitTheme()): Widget =
  let fid = if id.len > 0: id else: kitId("field_", label)
  let oldEv = onEvent
  let chCb = onChange
  let subCb = onSubmit
  let eff: nil proc (ev: UiEvent) {.closure.} =
    if oldEv != nil or chCb != nil or subCb != nil:
      proc (ev: UiEvent) {.closure.} =
        if oldEv != nil: oldEv(ev)
        if chCb != nil and ev.kind == evChange: chCb(ev)
        if subCb != nil and ev.kind == evSubmit: subCb()
    else: nil
  textField(id = fid, label = label, placeholder = placeholder, helper = helper,
            errorText = errorText, disabled = disabled, onEvent = eff, theme = theme)

proc uiSearch*(id: string; placeholder = "Search";
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = currentKitTheme()): Widget =
  searchBar(id = id, hint = placeholder, onEvent = onEvent, theme = theme)

proc uiSwitch*(label: string; on: bool; id = ""; disabled = false;
               onChange: nil proc (on: bool) {.closure.} = nil;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = currentKitTheme()): Widget =
  let sid = if id.len > 0: id else: kitId("switch_", label)
  let oldEv = onEvent
  let chCb = onChange
  let eff: nil proc (ev: UiEvent) {.closure.} =
    if oldEv != nil or chCb != nil:
      proc (ev: UiEvent) {.closure.} =
        if oldEv != nil: oldEv(ev)
        if chCb != nil and ev.kind == evChange: chCb(ev.rowIndex != 0'i32)
    else: nil
  switchCtl(id = sid, on = on, label = label, disabled = disabled,
            onEvent = eff, theme = theme)

proc uiCheckbox*(label: string; checked = false; id = ""; disabled = false;
                 onChange: nil proc (on: bool) {.closure.} = nil;
                 onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                 theme = currentKitTheme()): Widget =
  let cid = if id.len > 0: id else: kitId("check_", label)
  let oldEv = onEvent
  let chCb = onChange
  let eff: nil proc (ev: UiEvent) {.closure.} =
    if oldEv != nil or chCb != nil:
      proc (ev: UiEvent) {.closure.} =
        if oldEv != nil: oldEv(ev)
        if chCb != nil and ev.kind == evChange: chCb(ev.rowIndex != 0'i32)
    else: nil
  checkbox(id = cid, checked = checked, label = label, disabled = disabled,
           onEvent = eff, theme = theme)

proc uiSelect*(label: string; options: seq[string]; selectedIndex = 0'i32;
               id = ""; disabled = false;
               onChange: nil proc (index: int32) {.closure.} = nil;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = currentKitTheme()): Widget =
  let sid = if id.len > 0: id else: kitId("select_", label)
  let oldEv = onEvent
  let chCb = onChange
  let eff: nil proc (ev: UiEvent) {.closure.} =
    if oldEv != nil or chCb != nil:
      proc (ev: UiEvent) {.closure.} =
        if oldEv != nil: oldEv(ev)
        if chCb != nil and ev.kind == evChange: chCb(ev.rowIndex)
    else: nil
  let sel = select(id = sid, options = options, selectedIndex = selectedIndex,
                   disabled = disabled, onEvent = eff, theme = theme)
  if label.len > 0:
    column(id = sid & ":wrap", gap = kitSpace(theme, kspXs), children = @[
      text(id = sid & ":label", text = label, fontSize = theme.fontSizeSm,
           color = theme.textMuted, theme = theme), sel])
  else: sel

proc uiSlider*(id: string; value: float32; minValue = 0.0'f32; maxValue = 100.0'f32,
               step = 0.0'f32; disabled = false;
               onChange: nil proc (ratio: float32) {.closure.} = nil;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = currentKitTheme()): Widget =
  let oldEv = onEvent
  let chCb = onChange
  let eff: nil proc (ev: UiEvent) {.closure.} =
    if oldEv != nil or chCb != nil:
      proc (ev: UiEvent) {.closure.} =
        if oldEv != nil: oldEv(ev)
        if chCb != nil and ev.kind == evChange: chCb(float32(ev.rowIndex) / 1000.0'f32)
    else: nil
  slider(id = id, minValue = minValue, maxValue = maxValue, step = step,
         value = value, disabled = disabled, onEvent = eff, theme = theme)

proc uiTabs*(id: string; labels: seq[string]; selectedIndex = 0'i32;
             onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
             theme = currentKitTheme()): Widget =
  tabBar(id = id, labels = labels, selectedIndex = selectedIndex,
         onEvent = onEvent, theme = theme)

proc uiSegmented*(id: string; options: seq[string]; selectedIndex = 0'i32;
                  onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                  theme = currentKitTheme()): Widget =
  segmented(id = id, options = options, selectedIndex = selectedIndex,
            onEvent = onEvent, theme = theme)

proc uiNavList*(id: string; items: seq[string]; selectedIndex = 0'i32;
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = currentKitTheme()): Widget =
  navigationRail(id = id, labels = items, selectedIndex = selectedIndex,
                 onEvent = onEvent, theme = theme)

proc uiTable*(id: string; columns: seq[TableColSpec]; rows: seq[seq[string]];
              theme = currentKitTheme()): Widget =
  table(id = id, columns = columns, rows = rows, theme = theme)

proc uiList*(id: string; itemCount: int32; theme = currentKitTheme()): Widget =
  virtualList(id = id, itemCount = itemCount, theme = theme)

proc uiStatCard*(id: string; label: string; value: string; hint = "";
                 theme = currentKitTheme()): Widget =
  uiCard(id = id, title = "", theme = theme, children = @[
    text(id = id & ":label", text = label, fontSize = theme.fontSizeSm,
         fontWeight = theme.fontWeightMedium, color = theme.textMuted, theme = theme),
    text(id = id & ":value", text = value, fontSize = theme.fontSizeDisplay,
         fontWeight = theme.fontWeightBold, color = theme.textMain, theme = theme),
    text(id = id & ":hint", text = hint, fontSize = theme.fontSizeXs,
         color = theme.textMuted, theme = theme)
  ])

proc uiBanner*(id: string; text: string; tone = ktnNeutral;
               theme = currentKitTheme()): Widget =
  let (bg, brd, fg) = kitToneColors(theme, tone)
  container(id = id, bg = bg, border = brd, borderWidth = theme.borderWidth,
            radius = theme.radiusMd, padding = padXY(theme.spacingMd, theme.spacingSm),
            theme = theme,
            child = text(id = id & ":txt", text = text, fontSize = theme.fontSizeBase,
                         color = fg, theme = theme))

proc uiEmptyState*(id: string; title: string; description = "";
                   action: Widget = Widget(visible: false);
                   theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[
    text(id = id & ":title", text = title, fontSize = theme.fontSizeLg,
         fontWeight = theme.fontWeightSemiBold, color = theme.textMain,
         align = taCenter, theme = theme)
  ]
  if description.len > 0:
    ch.add(text(id = id & ":desc", text = description, fontSize = theme.fontSizeSm,
                color = theme.textMuted, align = taCenter, theme = theme))
  if action.visible or action.id.len > 0:
    ch.add(action)
  column(id = id, gap = kitSpace(theme, kspSm), crossAlign = caaCenter,
         padding = padAll(theme.spacingLg), children = ch)

proc uiDialog*(id: string; title: string; content: Widget; open = true;
               triggerId = ""; theme = currentKitTheme()): Widget =
  dialog(id = id, child = content, title = title, theme = theme,
         open = open, triggerId = triggerId)

proc uiPage*(id = "page"; title: string; content: Widget;
             sidebar: Widget = Widget(visible: false);
             footer: Widget = Widget(visible: false);
             topActions: seq[Widget] = @[]; breadcrumbs: seq[string] = @[];
             width = -1.0'f32; collapseBelow = 720.0'f32;
             theme = currentKitTheme()): Widget =
  ## App shell: draggable header (CSD titlebar), optional breadcrumbs, header
  ## actions, sidebar/footer, and a scrollable content area.
  var headCh: seq[Widget] = @[]
  var titleCol: seq[Widget] = @[]
  if breadcrumbs.len > 0:
    var crumbCh: seq[Widget] = @[]
    for i, c in breadcrumbs:
      if i > 0: crumbCh.add(uiText("/", ktrCaption, theme.textMuted, theme = theme))
      crumbCh.add(uiText(c, ktrCaption, if i == breadcrumbs.high: theme.textMain else: theme.textMuted, theme = theme))
    titleCol.add(row(id = id & ":crumbs", gap = kitSpace(theme, kspXs), children = crumbCh))
  titleCol.add(text(id = id & ":title", text = title, fontSize = theme.fontSizeTitle,
                    fontWeight = theme.fontWeightBold, color = theme.textMain, theme = theme))
  headCh.add(expanded(child = column(id = id & ":titles", gap = kitSpace(theme, kspXs), children = titleCol)))
  for a in topActions: headCh.add(a)
  var header = container(id = id & ":top", bg = theme.bgApp,
    padding = padXY(theme.spacingLg, theme.spacingMd), theme = theme,
    child = row(id = id & ":toprow", gap = kitSpace(theme, kspSm), crossAlign = caaCenter, children = headCh))
  header.dragRegion = true
  var mainCh: seq[Widget] = @[]
  let showSidebar = sidebar.visible or sidebar.id.len > 0 or sidebar.children.len > 0
  if showSidebar and (width < 0.0'f32 or width >= collapseBelow):
    mainCh.add(sidebar)
  mainCh.add(expanded(child = singleChildScroll(id = id & ":scroll", theme = theme,
    child = padding(padAll(theme.spacingLg), content))))
  var rootCh: seq[Widget] = @[
    header,
    divider(id = id & ":topDiv", theme = theme),
    expanded(child = row(id = id & ":body", children = mainCh))
  ]
  if footer.visible or footer.id.len > 0 or footer.children.len > 0:
    rootCh.add(divider(id = id & ":ftrDiv", theme = theme))
    rootCh.add(footer)
  container(id = id, bg = theme.bgApp, theme = theme,
            child = column(id = id & ":col", children = rootCh))
