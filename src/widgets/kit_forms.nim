## Kit form controls: password, number stepper, tags, form validation,
## date range, color picker, combobox/command palette, drop zone.
## Layer 2.5 (widgets): imports contracts/* and sibling widget modules ONLY.

import std/strutils
import contracts/[events, geometry, nodes, style]
import ./[catalog, catalog_chrome, catalog_icons, catalog_media, catalog_surfaces,
          constraints, kit, navigator, theme, widget_types]

proc makeBoolChange(cb: nil proc (on: bool) {.closure.};
                    oldEv: nil proc (ev: UiEvent) {.closure.}): nil proc (ev: UiEvent) {.closure.} =
  if cb == nil: return oldEv
  let cbref = cb
  let prev = oldEv
  result = proc (ev: UiEvent) {.closure.} =
    if prev != nil: prev(ev)
    if ev.kind == evChange: cbref(ev.rowIndex != 0'i32)

proc makeIndexChange(cb: nil proc (index: int32) {.closure.};
                     oldEv: nil proc (ev: UiEvent) {.closure.}): nil proc (ev: UiEvent) {.closure.} =
  if cb == nil: return oldEv
  let cbref = cb
  let prev = oldEv
  result = proc (ev: UiEvent) {.closure.} =
    if prev != nil: prev(ev)
    if ev.kind == evChange: cbref(ev.rowIndex)

proc makeRatioChange(cb: nil proc (ratio: float32) {.closure.};
                     oldEv: nil proc (ev: UiEvent) {.closure.}): nil proc (ev: UiEvent) {.closure.} =
  if cb == nil: return oldEv
  let cbref = cb
  let prev = oldEv
  result = proc (ev: UiEvent) {.closure.} =
    if prev != nil: prev(ev)
    if ev.kind == evChange: cbref(float32(ev.rowIndex) / 1000.0'f32)

proc uiPasswordField*(label: string; placeholder = ""; id = ""; revealed = false;
                      helper = ""; errorText = ""; disabled = false;
                      onToggle: nil proc () {.closure.} = nil;
                      onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                      theme = currentKitTheme()): Widget =
  let fid = if id.len > 0: id else: kitId("pwd_", label)
  let ph = if placeholder.len > 0: placeholder else: "••••••••"
  let eye = uiIconButton(if revealed: ikVisibilityOff else: ikVisibility,
                         "Toggle password visibility", fid & ":eye",
                         onPress = onToggle, theme = theme)
  textField(id = fid, label = label, placeholder = ph, helper = helper,
            errorText = errorText, trailing = eye, disabled = disabled,
            onEvent = onEvent, theme = theme)

proc uiNumberField*(id: string; label = ""; value = 0.0'f32;
                    onStep: nil proc (delta: int32) {.closure.} = nil;
                    disabled = false; theme = currentKitTheme()): Widget =
  let decCb: nil proc () {.closure.} =
    if onStep != nil:
      let cb = onStep
      proc () {.closure.} = cb(-1'i32)
    else: nil
  let incCb: nil proc () {.closure.} =
    if onStep != nil:
      let cb = onStep
      proc () {.closure.} = cb(1'i32)
    else: nil
  let decBtn = uiIconButton(ikRemove, "Decrease", id & ":dec", onPress = decCb,
                            disabled = disabled, theme = theme)
  let incBtn = uiIconButton(ikAdd, "Increase", id & ":inc", onPress = incCb,
                            disabled = disabled, theme = theme)
  let field = textInput(id = id & ":value", text = $value, disabled = disabled,
                        theme = theme)
  let rowW = row(id = id, gap = kitSpace(theme, kspSm), crossAlign = caaCenter,
                 children = @[decBtn, expanded(child = field), incBtn])
  if label.len > 0:
    column(id = id & ":wrap", gap = kitSpace(theme, kspXs), children = @[
      text(id = id & ":label", text = label, fontSize = theme.fontSizeSm,
           color = theme.textMuted, theme = theme), rowW])
  else: rowW

proc uiTagInput*(id: string; tags: seq[string]; placeholder = "Add tag";
                 onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                 theme = currentKitTheme()): Widget =
  var chips: seq[Widget] = @[]
  for i, t in tags:
    var c = chip(id = id & ":tag:" & $i, label = t, selected = true,
                 onEvent = onEvent, theme = theme)
    chips.add(c)
  var colCh: seq[Widget] = @[]
  if chips.len > 0:
    colCh.add(wrap(id = id & ":tags", gap = kitSpace(theme, kspXs), children = chips))
  colCh.add(textInput(id = id & ":input", placeholder = placeholder,
                      onEvent = onEvent, theme = theme))
  container(id = id, bg = theme.bgSurface, border = theme.border,
            borderWidth = theme.borderWidth, radius = theme.radiusMd,
            padding = padAll(theme.spacingSm), theme = theme,
            child = column(id = id & ":col", gap = kitSpace(theme, kspXs), children = colCh))

proc uiForm*(id: string; children: seq[Widget]; errors: seq[string] = @[];
             gap = kspSm; theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for e in errors:
    ch.add(uiBanner(id = id & ":err:" & $ch.len, text = e, tone = ktnDanger, theme = theme))
  for c in children: ch.add(c)
  uiSection(id = id, title = "", children = ch, gap = gap, theme = theme)

proc uiDateRange*(id: string; y1, m1, d1, y2, m2, d2: int32;
                  theme = currentKitTheme()): Widget =
  row(id = id, gap = kitSpace(theme, kspMd), crossAlign = caaStart, children = @[
    datePicker(id = id & ":from", year = y1, month = m1, day = d1, theme = theme),
    datePicker(id = id & ":to", year = y2, month = m2, day = d2, theme = theme)
  ])

proc hexDigit(v: int): char {.inline.} =
  const digits = "0123456789ABCDEF"
  digits[v and 0xF]

proc colorToHex*(c: Color; includeAlpha = true): string =
  ## #RRGGBB or #RRGGBBAA (uppercase) from a Color.
  result = "#"
  result.add(hexDigit(int(c.r shr 4))); result.add(hexDigit(int(c.r and 0xF)))
  result.add(hexDigit(int(c.g shr 4))); result.add(hexDigit(int(c.g and 0xF)))
  result.add(hexDigit(int(c.b shr 4))); result.add(hexDigit(int(c.b and 0xF)))
  if includeAlpha:
    result.add(hexDigit(int(c.a shr 4))); result.add(hexDigit(int(c.a and 0xF)))

proc hexVal(ch: char): int {.inline.} =
  if ch in {'0'..'9'}: ord(ch) - ord('0')
  elif ch in {'a'..'f'}: ord(ch) - ord('a') + 10
  elif ch in {'A'..'F'}: ord(ch) - ord('A') + 10
  else: -1

proc hexToColor*(hex: string; fallback = Color()): Color =
  ## Parses #RGB, #RRGGBB and #RRGGBBAA; invalid input returns fallback.
  var h = hex.strip()
  if h.len > 0 and h[0] == '#': h = h[1 .. ^1]
  result = fallback
  if h.len == 3:
    let r = hexVal(h[0]); let g = hexVal(h[1]); let b = hexVal(h[2])
    if r >= 0 and g >= 0 and b >= 0:
      return Color(r: uint8(r * 17), g: uint8(g * 17), b: uint8(b * 17), a: 255'u8) # ui-lint-allow-color
  elif h.len == 6 or h.len == 8:
    let r1 = hexVal(h[0]); let r2 = hexVal(h[1]); let g1 = hexVal(h[2])
    let g2 = hexVal(h[3]); let b1 = hexVal(h[4]); let b2 = hexVal(h[5])
    if r1 >= 0 and r2 >= 0 and g1 >= 0 and g2 >= 0 and b1 >= 0 and b2 >= 0:
      var a = 255'u8
      if h.len == 8:
        let a1 = hexVal(h[6]); let a2 = hexVal(h[7])
        if a1 < 0 or a2 < 0: return fallback
        a = uint8(a1 * 16 + a2)
      return Color(r: uint8(r1 * 16 + r2), g: uint8(g1 * 16 + g2), # ui-lint-allow-color
                   b: uint8(b1 * 16 + b2), a: a)

proc uiColorField*(id: string; value: Color; label = ""; showAlpha = true;
                   onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                   theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  if label.len > 0:
    ch.add(text(id = id & ":label", text = label, fontSize = theme.fontSizeSm,
                color = theme.textMuted, theme = theme))
  let swatch = container(id = id & ":swatch", bg = value, border = theme.border,
                         borderWidth = theme.borderWidth, radius = theme.radiusSm,
                         fixedW = theme.controlHeightMd, fixedH = theme.controlHeightMd,
                         theme = theme)
  let hexIn = textInput(id = id & ":hex", text = colorToHex(value, showAlpha),
                        placeholder = "#RRGGBB", onEvent = onEvent, theme = theme)
  ch.add(row(id = id & ":row", gap = kitSpace(theme, kspSm), crossAlign = caaCenter,
             children = @[swatch, expanded(child = hexIn)]))
  if showAlpha:
    let pct = int32(float32(value.a) / 255.0'f32 * 100.0'f32)
    ch.add(uiSlider(id = id & ":alpha", value = float32(pct), minValue = 0.0'f32,
                    maxValue = 100.0'f32, onEvent = onEvent, theme = theme))
  column(id = id, gap = kitSpace(theme, kspXs), children = ch)

proc makeSwatchCb(cb: nil proc (index: int32) {.closure.}; idx: int32): nil proc () {.closure.} =
  if cb == nil: return nil
  let cbref = cb
  let i = idx
  result = proc () {.closure.} = cbref(i)

proc uiColorPicker*(id: string; palette: seq[Color]; selected = 0'i32;
                    showHex = false; showAlpha = false;
                    onSelect: nil proc (index: int32) {.closure.} = nil;
                    onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                    theme = currentKitTheme()): Widget =
  var swatches: seq[Widget] = @[]
  for i, col in palette:
    var sw = button(id = id & ":sw:" & $i, text = "", variant = bvDefault,
                    fixedW = theme.spacingLg, fixedH = theme.spacingLg,
                    onPress = makeSwatchCb(onSelect, int32(i)), theme = theme)
    sw.styleNormal.bgColor = col
    sw.styleNormal.borderColor = if int32(i) == selected: theme.focusRing else: theme.border
    sw.styleNormal.borderWidth = if int32(i) == selected: theme.borderWidthFocus else: theme.borderWidth
    sw.styleHover.bgColor = col
    swatches.add(sw)
  var ch: seq[Widget] = @[wrap(id = id & ":swatches", gap = kitSpace(theme, kspSm), children = swatches)]
  if showHex or showAlpha:
    let selIdx = int(clamp(selected, 0'i32, int32(max(0, palette.len - 1))))
    let cur = if palette.len > 0: palette[selIdx] else: theme.accent
    ch.add(uiColorField(id = id & ":field", value = cur, showAlpha = showAlpha,
                        onEvent = onEvent, theme = theme))
  column(id = id, gap = kitSpace(theme, kspXs), children = ch)

proc filterOptions*(options: seq[string]; query: string): seq[string] =
  ## Case-insensitive substring filter used by combobox/command palette.
  let q = query.toLowerAscii().strip()
  if q.len == 0: return options
  result = @[]
  for o in options:
    if o.toLowerAscii().find(q) >= 0: result.add(o)

proc nextListIndex*(current, count: int32; delta: int32): int32 =
  ## Clamped keyboard navigation index for popup lists.
  if count <= 0'i32: return 0'i32
  max(0'i32, min(count - 1'i32, current + delta))

proc handlePopupKey*(ev: TextInputEvent; selected: var int32; count: int32): bool {.raises.} =
  ## Applies ArrowUp/ArrowDown/Enter keyboard behavior to a popup list index.
  if count <= 0'i32: return false
  case ev.keyAction
  of kaDown: selected = nextListIndex(selected, count, 1'i32); true
  of kaUp: selected = nextListIndex(selected, count, -1'i32); true
  of kaEnter: true
  of kaEscape: true
  else: false

proc uiCombobox*(id: string; label = ""; options: seq[string];
                 selectedIndex = 0'i32; query = ""; placeholder = "Type to filter...";
                 onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                 theme = currentKitTheme()): Widget =
  let filtered = filterOptions(options, query)
  let search = textInput(id = id & ":query", text = query, placeholder = placeholder,
                         onEvent = onEvent, theme = theme)
  let list = select(id = id & ":list", options = filtered,
                    selectedIndex = clamp(selectedIndex, 0'i32, max(0'i32, int32(filtered.len - 1))),
                    onEvent = onEvent, theme = theme)
  var ch: seq[Widget] = @[]
  if label.len > 0:
    ch.add(text(id = id & ":label", text = label, fontSize = theme.fontSizeSm,
                color = theme.textMuted, theme = theme))
  ch.add(search)
  ch.add(list)
  column(id = id, gap = kitSpace(theme, kspXs), children = ch)

proc uiAutocomplete*(id: string; options: seq[string]; query = ""; label = "";
                     selectedIndex = 0'i32;
                     onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                     theme = currentKitTheme()): Widget =
  let filtered = filterOptions(options, query)
  let field = textInput(id = id & ":query", text = query,
                        placeholder = "Start typing...", onEvent = onEvent, theme = theme)
  let suggestions = select(id = id & ":suggestions", options = filtered,
                           selectedIndex = clamp(selectedIndex, 0'i32, max(0'i32, int32(filtered.len - 1))),
                           onEvent = onEvent, theme = theme)
  var ch: seq[Widget] = @[]
  if label.len > 0:
    ch.add(text(id = id & ":label", text = label, fontSize = theme.fontSizeSm,
                color = theme.textMuted, theme = theme))
  ch.add(field)
  ch.add(suggestions)
  column(id = id, gap = kitSpace(theme, kspXs), children = ch)

proc uiCommandPalette*(id: string; items: seq[string]; selectedIndex = 0'i32;
                       query = ""; placeholder = "Search commands...";
                       onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                       theme = currentKitTheme()): Widget =
  let filtered = filterOptions(items, query)
  let sel = clamp(selectedIndex, 0'i32, max(0'i32, int32(filtered.len - 1)))
  let body = column(id = id & ":col", gap = kitSpace(theme, kspSm), children = @[
    searchBar(id = id & ":search", hint = placeholder, onEvent = onEvent, theme = theme),
    select(id = id & ":items", options = filtered, selectedIndex = sel,
           onEvent = onEvent, theme = theme)
  ])
  uiCard(id = id, children = @[body], theme = theme)

proc uiDropZone*(id: string; label = "Drop files here"; hint = "";
                 height = 0.0'f32; theme = currentKitTheme()): Widget =
  let h = if height > 0.0'f32: height else: theme.spacingLg * 4.0'f32
  var ch: seq[Widget] = @[
    fallbackIcon(id = id & ":ic", kind = ikUpload, size = theme.iconSizeMd, theme = theme),
    text(id = id & ":label", text = label, color = theme.textMain, theme = theme)
  ]
  if hint.len > 0:
    ch.add(text(id = id & ":hint", text = hint, fontSize = theme.fontSizeSm,
                color = theme.textMuted, theme = theme))
  container(id = id, bg = theme.bgSurface, border = theme.border,
            borderWidth = theme.borderWidth, radius = theme.radiusLg,
            fixedH = h, padding = padAll(theme.spacingMd), theme = theme,
            child = align(0.5'f32, 0.5'f32,
              column(id = id & ":col", gap = kitSpace(theme, kspXs),
                     crossAlign = caaCenter, children = ch)))
