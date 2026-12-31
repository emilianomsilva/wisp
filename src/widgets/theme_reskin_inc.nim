proc getFieldJ(j: JsonNode; key: string): JsonNode =
  var t = parseJson("null")
  result = t.root
  if kind(j) != JObject: return
  for (k, v) in pairs(j):
    if k == key:
      result = v
      return
proc hasFieldJ(j: JsonNode; key: string): bool =
  kind(getFieldJ(j, key)) != JNull
proc parseJsonColorObj(j: JsonNode; fallback: Color): Color =
  if kind(j) != JObject: return fallback
  Color(
    r: uint8(clamp(getInt(getFieldJ(j, "r"), int(fallback.r)), 0, 255)),
    g: uint8(clamp(getInt(getFieldJ(j, "g"), int(fallback.g)), 0, 255)),
    b: uint8(clamp(getInt(getFieldJ(j, "b"), int(fallback.b)), 0, 255)),
    a: uint8(clamp(getInt(getFieldJ(j, "a"), int(fallback.a)), 0, 255))
  )
proc readColorToken(obj: JsonNode; key: string; dst: var Color) =
  if hasFieldJ(obj, key): dst = parseJsonColorObj(getFieldJ(obj, key), dst)

proc readFloatToken(obj: JsonNode; key: string; lo, hi: float32; dst: var float32) =
  if hasFieldJ(obj, key) and getFieldJ(obj, key).kind in {JInt, JFloat}:
    dst = clamp(float32(getFieldJ(obj, key).getFloat()), lo, hi)

proc readWeightToken(obj: JsonNode; key: string; dst: var int32) =
  if hasFieldJ(obj, key) and getFieldJ(obj, key).kind in {JInt, JFloat}:
    let v = int(getInt(getFieldJ(obj, key), int(dst)))
    dst = int32(max(100, min(900, v)))

proc readAlphaToken(obj: JsonNode; key: string; dst: var uint8) =
  if hasFieldJ(obj, key) and getFieldJ(obj, key).kind in {JInt, JFloat}:
    let v = int(getInt(getFieldJ(obj, key), int(dst)))
    dst = uint8(max(0, min(255, v)))

proc parseThemeTokensNode*(obj: JsonNode; base = defaultDarkTheme()): ThemeData =
  result = base
  if kind(obj) != JObject: return
  if hasFieldJ(obj, "bgApp"): result.bgApp = parseJsonColorObj(getFieldJ(obj, "bgApp"), result.bgApp)
  if hasFieldJ(obj, "bgSurface"): result.bgSurface = parseJsonColorObj(getFieldJ(obj, "bgSurface"), result.bgSurface)
  if hasFieldJ(obj, "bgElevated"): result.bgElevated = parseJsonColorObj(getFieldJ(obj, "bgElevated"), result.bgElevated)
  if hasFieldJ(obj, "border"): result.border = parseJsonColorObj(getFieldJ(obj, "border"), result.border)
  if hasFieldJ(obj, "textMain"): result.textMain = parseJsonColorObj(getFieldJ(obj, "textMain"), result.textMain)
  if hasFieldJ(obj, "textMuted"): result.textMuted = parseJsonColorObj(getFieldJ(obj, "textMuted"), result.textMuted)
  if hasFieldJ(obj, "accent"): result.accent = parseJsonColorObj(getFieldJ(obj, "accent"), result.accent)
  if hasFieldJ(obj, "accentHover"): result.accentHover = parseJsonColorObj(getFieldJ(obj, "accentHover"), result.accentHover)
  if hasFieldJ(obj, "accentActive"): result.accentActive = parseJsonColorObj(getFieldJ(obj, "accentActive"), result.accentActive)
  if hasFieldJ(obj, "accentFg"): result.accentFg = parseJsonColorObj(getFieldJ(obj, "accentFg"), result.accentFg)
  elif hasFieldJ(obj, "accent"):
    result.accentFg = if isLightColor(result.bgApp): result.accentActive else: result.accentHover
  if hasFieldJ(obj, "selectionColor"): result.selectionColor = parseJsonColorObj(getFieldJ(obj, "selectionColor"), result.selectionColor)
  if hasFieldJ(obj, "danger"): result.danger = parseJsonColorObj(getFieldJ(obj, "danger"), result.danger)
  if hasFieldJ(obj, "dangerHover"): result.dangerHover = parseJsonColorObj(getFieldJ(obj, "dangerHover"), result.dangerHover)
  if hasFieldJ(obj, "dangerActive"): result.dangerActive = parseJsonColorObj(getFieldJ(obj, "dangerActive"), result.dangerActive)
  if hasFieldJ(obj, "onAccent"): result.onAccent = parseJsonColorObj(getFieldJ(obj, "onAccent"), result.onAccent)
  if hasFieldJ(obj, "onDanger"): result.onDanger = parseJsonColorObj(getFieldJ(obj, "onDanger"), result.onDanger)
  if hasFieldJ(obj, "onSuccess"): result.onSuccess = parseJsonColorObj(getFieldJ(obj, "onSuccess"), result.onSuccess)
  if hasFieldJ(obj, "onWarning"): result.onWarning = parseJsonColorObj(getFieldJ(obj, "onWarning"), result.onWarning)
  if hasFieldJ(obj, "onInfo"): result.onInfo = parseJsonColorObj(getFieldJ(obj, "onInfo"), result.onInfo)
  if hasFieldJ(obj, "focusRing"): result.focusRing = parseJsonColorObj(getFieldJ(obj, "focusRing"), result.focusRing)
  ## AUDIT §4.1: tonal elevation ramp tokens were dead (never parsed).
  if hasFieldJ(obj, "surfaceLow"): result.surfaceLow = parseJsonColorObj(getFieldJ(obj, "surfaceLow"), result.surfaceLow)
  if hasFieldJ(obj, "surfaceBase"): result.surfaceBase = parseJsonColorObj(getFieldJ(obj, "surfaceBase"), result.surfaceBase)
  if hasFieldJ(obj, "surfaceHigh"): result.surfaceHigh = parseJsonColorObj(getFieldJ(obj, "surfaceHigh"), result.surfaceHigh)
  if hasFieldJ(obj, "surfaceHighest"): result.surfaceHighest = parseJsonColorObj(getFieldJ(obj, "surfaceHighest"), result.surfaceHighest)
  if hasFieldJ(obj, "success"): result.success = parseJsonColorObj(getFieldJ(obj, "success"), result.success)
  if hasFieldJ(obj, "successHover"): result.successHover = parseJsonColorObj(getFieldJ(obj, "successHover"), result.successHover)
  if hasFieldJ(obj, "warning"): result.warning = parseJsonColorObj(getFieldJ(obj, "warning"), result.warning)
  if hasFieldJ(obj, "warningHover"): result.warningHover = parseJsonColorObj(getFieldJ(obj, "warningHover"), result.warningHover)
  if hasFieldJ(obj, "info"): result.info = parseJsonColorObj(getFieldJ(obj, "info"), result.info)
  if hasFieldJ(obj, "infoHover"): result.infoHover = parseJsonColorObj(getFieldJ(obj, "infoHover"), result.infoHover)
  if hasFieldJ(obj, "fontFamily"):
    let f = strutils.strip(getFieldJ(obj, "fontFamily").getStr(""))
    if f.len > 0: result.fontFamily = f
  if hasFieldJ(obj, "fontSizeBase") and getFieldJ(obj, "fontSizeBase").kind in {JInt, JFloat}:
    result.fontSizeBase = clamp(float32(getFieldJ(obj, "fontSizeBase").getFloat()), 10.0'f32, 32.0'f32)
  if hasFieldJ(obj, "fontSizeTitle") and getFieldJ(obj, "fontSizeTitle").kind in {JInt, JFloat}:
    result.fontSizeTitle = clamp(float32(getFieldJ(obj, "fontSizeTitle").getFloat()), 12.0'f32, 48.0'f32)
  if hasFieldJ(obj, "radiusSm") and getFieldJ(obj, "radiusSm").kind in {JInt, JFloat}:
    result.radiusSm = clamp(float32(getFieldJ(obj, "radiusSm").getFloat()), 0.0'f32, 24.0'f32)
  if hasFieldJ(obj, "spacingMd") and getFieldJ(obj, "spacingMd").kind in {JInt, JFloat}:
    result.spacingMd = clamp(float32(getFieldJ(obj, "spacingMd").getFloat()), 0.0'f32, 64.0'f32)
  if hasFieldJ(obj, "radiusMd") and getFieldJ(obj, "radiusMd").kind in {JInt, JFloat}:
    result.radiusMd = clamp(float32(getFieldJ(obj, "radiusMd").getFloat()), 0.0'f32, 24.0'f32)
  if hasFieldJ(obj, "radiusLg") and getFieldJ(obj, "radiusLg").kind in {JInt, JFloat}:
    result.radiusLg = clamp(float32(getFieldJ(obj, "radiusLg").getFloat()), 0.0'f32, 40.0'f32)
  if hasFieldJ(obj, "radiusXl") and getFieldJ(obj, "radiusXl").kind in {JInt, JFloat}:
    result.radiusXl = clamp(float32(getFieldJ(obj, "radiusXl").getFloat()), 0.0'f32, 40.0'f32)
  ## Detail design tokens: strokes, spacing, type, controls, state, elevation.
  readFloatToken(obj, "borderWidth", 0.0'f32, 8.0'f32, result.borderWidth)
  readFloatToken(obj, "borderWidthFocus", 0.0'f32, 8.0'f32, result.borderWidthFocus)
  readFloatToken(obj, "focusRingWidth", 0.0'f32, 8.0'f32, result.focusRingWidth)
  readFloatToken(obj, "focusRingOffset", 0.0'f32, 8.0'f32, result.focusRingOffset)
  readFloatToken(obj, "spacingXs", 0.0'f32, 64.0'f32, result.spacingXs)
  readFloatToken(obj, "spacingSm", 0.0'f32, 64.0'f32, result.spacingSm)
  readFloatToken(obj, "spacingLg", 0.0'f32, 96.0'f32, result.spacingLg)
  readFloatToken(obj, "spacingXl", 0.0'f32, 128.0'f32, result.spacingXl)
  readFloatToken(obj, "fontSizeXs", 8.0'f32, 32.0'f32, result.fontSizeXs)
  readFloatToken(obj, "fontSizeSm", 8.0'f32, 32.0'f32, result.fontSizeSm)
  readFloatToken(obj, "fontSizeLg", 10.0'f32, 48.0'f32, result.fontSizeLg)
  readFloatToken(obj, "fontSizeDisplay", 12.0'f32, 72.0'f32, result.fontSizeDisplay)
  readFloatToken(obj, "lineHeightRatio", 1.0'f32, 2.0'f32, result.lineHeightRatio)
  readWeightToken(obj, "fontWeightRegular", result.fontWeightRegular)
  readWeightToken(obj, "fontWeightMedium", result.fontWeightMedium)
  readWeightToken(obj, "fontWeightSemiBold", result.fontWeightSemiBold)
  readWeightToken(obj, "fontWeightBold", result.fontWeightBold)
  readWeightToken(obj, "fontWeightHeavy", result.fontWeightHeavy)
  readFloatToken(obj, "controlHeightXs", 12.0'f32, 64.0'f32, result.controlHeightXs)
  readFloatToken(obj, "controlHeightSm", 12.0'f32, 64.0'f32, result.controlHeightSm)
  readFloatToken(obj, "controlHeightMd", 16.0'f32, 96.0'f32, result.controlHeightMd)
  readFloatToken(obj, "iconSizeSm", 8.0'f32, 64.0'f32, result.iconSizeSm)
  readFloatToken(obj, "iconSizeMd", 8.0'f32, 96.0'f32, result.iconSizeMd)
  readFloatToken(obj, "iconButtonSize", 8.0'f32, 128.0'f32, result.iconButtonSize)
  readFloatToken(obj, "stateHoverAlpha", 0.0'f32, 1.0'f32, result.stateHoverAlpha)
  readFloatToken(obj, "stateActiveAlpha", 0.0'f32, 1.0'f32, result.stateActiveAlpha)
  readFloatToken(obj, "disabledOpacity", 0.0'f32, 1.0'f32, result.disabledOpacity)
  readFloatToken(obj, "motionFast", 0.01'f32, 2.0'f32, result.motionFast)
  readFloatToken(obj, "motionNormal", 0.01'f32, 2.0'f32, result.motionNormal)
  readFloatToken(obj, "motionSlow", 0.01'f32, 2.0'f32, result.motionSlow)
  readFloatToken(obj, "tooltipDelay", 0.0'f32, 2.0'f32, result.tooltipDelay)
  readFloatToken(obj, "tooltipDismiss", 0.0'f32, 2.0'f32, result.tooltipDismiss)
  readColorToken(obj, "overlayScrim", result.overlayScrim)
  readColorToken(obj, "syntaxKeyword", result.syntaxKeyword)
  readColorToken(obj, "syntaxString", result.syntaxString)
  readColorToken(obj, "syntaxComment", result.syntaxComment)
  readColorToken(obj, "syntaxNumber", result.syntaxNumber)
  readColorToken(obj, "syntaxHeading", result.syntaxHeading)
  readColorToken(obj, "syntaxLink", result.syntaxLink)
  readFloatToken(obj, "shadowLowOffsetY", 0.0'f32, 32.0'f32, result.shadowLowOffsetY)
  readFloatToken(obj, "shadowLowBlur", 0.0'f32, 96.0'f32, result.shadowLowBlur)
  readAlphaToken(obj, "shadowLowAlpha", result.shadowLowAlpha)
  readFloatToken(obj, "shadowMidOffsetY", 0.0'f32, 32.0'f32, result.shadowMidOffsetY)
  readFloatToken(obj, "shadowMidBlur", 0.0'f32, 96.0'f32, result.shadowMidBlur)
  readAlphaToken(obj, "shadowMidAlpha", result.shadowMidAlpha)
  readFloatToken(obj, "shadowHighOffsetY", 0.0'f32, 48.0'f32, result.shadowHighOffsetY)
  readFloatToken(obj, "shadowHighBlur", 0.0'f32, 128.0'f32, result.shadowHighBlur)
  readAlphaToken(obj, "shadowHighAlpha", result.shadowHighAlpha)
  if hasFieldJ(obj, "windowControl") and kind(getFieldJ(obj, "windowControl")) == JObject:
    let wc = getFieldJ(obj, "windowControl")
    readFloatToken(wc, "width", 12.0'f32, 96.0'f32, result.windowControl.width)
    readFloatToken(wc, "height", 12.0'f32, 96.0'f32, result.windowControl.height)
    readFloatToken(wc, "iconSize", 6.0'f32, 48.0'f32, result.windowControl.iconSize)
    readFloatToken(wc, "borderWidth", 0.0'f32, 8.0'f32, result.windowControl.borderWidth)

proc parseThemeFromJson*(jsonText: string; base = defaultDarkTheme(); useLightKey = false): ThemeData =
  let effBase = if useLightKey and base == defaultDarkTheme(): defaultLightTheme() else: base
  result = effBase
  try:
    var tdoc = parseJson(jsonText)
    let doc = tdoc.root
    if kind(doc) != JObject: return
    if useLightKey and hasFieldJ(doc, "lightThemeTokens"):
      return parseThemeTokensNode(getFieldJ(doc, "lightThemeTokens"), effBase)
    if hasFieldJ(doc, "themeTokens"): return parseThemeTokensNode(getFieldJ(doc, "themeTokens"), effBase)
    return parseThemeTokensNode(doc, effBase)
  except ErrorCode:
    result = effBase
proc applyPressFeedback*(st: var VisualStyle) {.inline.} =
  ## Subtle pressed scale; animator interpolates via tpTransform using the
  ## theme motion duration.
  st.hasTransform = true
  st.transform = Transform2D(translateX: 0.0'f32, translateY: 0.0'f32,
                             scaleX: 0.985'f32, scaleY: 0.985'f32,
                             rotationRad: 0.0'f32, originX: 0.0'f32, originY: 0.0'f32)

proc applyFocusRing*(st: var VisualStyle; t: ThemeData) {.inline.} =
  ## Shared keyboard focus treatment: border + exterior ring from theme tokens.
  st.borderWidth = t.borderWidthFocus
  st.borderColor = t.accent
  st.outlineColor = t.focusRing
  st.outlineWidth = t.focusRingWidth
  st.outlineOffset = t.focusRingOffset

proc baseVisualStyle*(t: ThemeData; bg, brd, fg: Color; fontWeight = 500'i32;
                      fontSize = 0.0'f32; borderW = -1.0'f32; radius = -1.0'f32;
                      pad = EdgeInsets(); align = taLeft;
                      monospace = false): VisualStyle =
  let fs = if fontSize > 0.0'f32: fontSize else: t.fontSizeBase
  let rad = if radius >= 0.0'f32: radius else: t.radiusMd
  let bw = if borderW >= 0.0'f32: borderW else: t.borderWidth
  VisualStyle(
    bgColor: bg, borderColor: brd, textColor: fg, selectionColor: t.selectionColor,
    borderWidth: bw, radius: rad, fontSize: fs, lineHeight: fs * t.lineHeightRatio,
    fontWeight: fontWeight, monospace: monospace, opacity: 1.0'f32, padding: pad, textAlign: align
  )
proc shadowForElevation*(t: ThemeData; level: int32): BoxShadow =
  ## Deterministic elevation shadows (levels 0..3, higher clamps to 3) from
  ## ThemeData effects tokens.
  if level <= 0'i32:
    BoxShadow(color: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 0'u8), offsetX: 0.0'f32,
              offsetY: 0.0'f32, blurRadius: 0.0'f32, spreadRadius: 0.0'f32, inset: false)
  elif level == 1'i32:
    BoxShadow(color: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: t.shadowLowAlpha),
              offsetX: 0.0'f32, offsetY: t.shadowLowOffsetY, blurRadius: t.shadowLowBlur,
              spreadRadius: 0.0'f32, inset: false)
  elif level == 2'i32:
    BoxShadow(color: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: t.shadowMidAlpha),
              offsetX: 0.0'f32, offsetY: t.shadowMidOffsetY, blurRadius: t.shadowMidBlur,
              spreadRadius: 0.0'f32, inset: false)
  else:
    BoxShadow(color: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: t.shadowHighAlpha),
              offsetX: 0.0'f32, offsetY: t.shadowHighOffsetY, blurRadius: t.shadowHighBlur,
              spreadRadius: 0.0'f32, inset: false)
proc shadowForElevation*(level: int32): BoxShadow {.inline.} =
  ## Backward-compatible default-theme elevation (use the ThemeData overload
  ## in themed code).
  shadowForElevation(defaultDarkTheme(), level)
proc withElevation*(t: ThemeData; st: VisualStyle; level: int32): VisualStyle {.inline.} =
  var r = st
  r.shadow = shadowForElevation(t, level)
  r
proc withElevation*(st: VisualStyle; level: int32): VisualStyle {.inline.} =
  var r = st
  r.shadow = shadowForElevation(defaultDarkTheme(), level)
  r
func linearChannel(chan: uint8): float32 {.inline.} =
  let c01 = float32(chan) / 255.0'f32
  if c01 <= 0.03928'f32: c01 / 12.92'f32
  else: float32(pow(float64((c01 + 0.055'f32) / 1.055'f32), 2.4))
func relativeLuminance(c: Color): float32 {.inline.} =
  0.2126'f32 * linearChannel(c.r) + 0.7152'f32 * linearChannel(c.g) +
    0.0722'f32 * linearChannel(c.b)
proc contrastRatio*(a: Color; b: Color): float32 =
  ## WCAG 2.x contrast ratio (1.0 .. 21.0); alpha ignored.
  let la = relativeLuminance(a)
  let lb = relativeLuminance(b)
  let hi = max(la, lb)
  let lo = min(la, lb)
  (hi + 0.05'f32) / (lo + 0.05'f32)
proc stateLayer*(base: Color; overlay: Color; alpha01: float32): Color =
  ## Alpha-blend `overlay` over `base` by `alpha01` (0..1, clamped);
  ## result keeps `base.a` so the blended color is opaque over `base`.
  let t = clamp(alpha01, 0.0'f32, 1.0'f32)
  let inv = 1.0'f32 - t
  Color(
    r: uint8(clamp(round(float32(base.r) * inv + float32(overlay.r) * t), 0.0'f32, 255.0'f32)),
    g: uint8(clamp(round(float32(base.g) * inv + float32(overlay.g) * t), 0.0'f32, 255.0'f32)),
    b: uint8(clamp(round(float32(base.b) * inv + float32(overlay.b) * t), 0.0'f32, 255.0'f32)),
    a: base.a)
proc defaultFallbackVisualStyle*(): VisualStyle =
  let t = defaultDarkTheme()
  baseVisualStyle(t, Color(), Color(), rgbC(237, 242, 247),
                  t.fontWeightMedium, t.fontSizeBase, 0.0'f32, 0.0'f32)
proc buttonThemeStyles*(t: ThemeData; variant: ButtonVariant): tuple[norm, hov, act: VisualStyle] =
  let pad = EdgeInsets(top: t.spacingSm, right: t.spacingMd,
                       bottom: t.spacingSm, left: t.spacingMd)
  let bw = t.borderWidth
  let reg = t.fontWeightMedium
  let semi = t.fontWeightSemiBold
  let bold = t.fontWeightBold
  let hovA = t.stateHoverAlpha
  let actA = t.stateActiveAlpha
  case variant
  of bvDefault:
    ## AUDIT §4.2: hover is an alpha state layer over the normal fill (the old
    ## code used the border color as a solid hover fill).
    (baseVisualStyle(t, t.bgElevated, t.border, t.textMain, semi, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, stateLayer(t.bgElevated, t.textMain, hovA), t.accent, t.textMain, semi, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, stateLayer(t.bgElevated, t.textMain, actA), t.accentActive, t.textMain, semi, 0.0'f32, bw, t.radiusMd, pad, taCenter))
  of bvPrimary:
    ## AUDIT §4.2: normal/hover/active are three distinct AA fills.
    let fg = t.onAccent
    (baseVisualStyle(t, t.accent, t.accent, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.accentHover, t.accentHover, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.accentActive, t.accentActive, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter))
  of bvNav:
    (baseVisualStyle(t, rgbC(0, 0, 0, 0), rgbC(0, 0, 0, 0), t.textMuted, semi, 0.0'f32, 0.0'f32, t.radiusSm, pad, taLeft),
     baseVisualStyle(t, t.bgElevated, t.border, t.textMain, semi, 0.0'f32, bw, t.radiusSm, pad, taLeft),
     baseVisualStyle(t, t.bgSurface, t.accent, t.accentFg, semi, 0.0'f32, bw, t.radiusSm, pad, taLeft))
  of bvGhost:
    (baseVisualStyle(t, rgbC(0, 0, 0, 0), t.border, t.textMain, reg, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.bgElevated, t.accent, t.textMain, reg, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.bgSurface, t.accentActive, t.textMain, reg, 0.0'f32, bw, t.radiusMd, pad, taCenter))
  of bvDanger:
    let fg = t.onDanger
    (baseVisualStyle(t, t.danger, t.dangerHover, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.dangerHover, t.dangerHover, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter),
     baseVisualStyle(t, t.dangerActive, t.dangerActive, fg, bold, 0.0'f32, bw, t.radiusMd, pad, taCenter))
proc isDangerRedFill(c: Color): bool {.inline.} =
  c.a > 128'u8 and int(c.r) > int(c.g) + 55 and int(c.r) > int(c.b) + 55
proc isSaturatedBrandFill(c: Color): bool {.inline.} =
  c.a > 128'u8 and not isDangerRedFill(c) and (abs(int(c.g) - int(c.r)) > 36 or abs(int(c.b) - int(c.r)) > 48)
proc remapStyleForTheme(st: var VisualStyle; th: ThemeData; hoverShift, activeShift: bool) =
  st.selectionColor = th.selectionColor
  if isDangerRedFill(st.bgColor):
    st.bgColor = if activeShift: th.dangerActive elif hoverShift: th.dangerHover else: th.danger
    if st.borderWidth > 0.0'f32: st.borderColor = th.dangerHover
    st.textColor = th.onDanger
  elif isSaturatedBrandFill(st.bgColor):
    st.bgColor = if activeShift: th.accentActive elif hoverShift: th.accentHover else: th.accent
    if st.borderWidth > 0.0'f32: st.borderColor = th.accent
    st.textColor = th.onAccent
  elif st.bgColor.a > 10'u8:
    st.bgColor = if activeShift: th.bgApp elif hoverShift: th.bgElevated else: th.bgSurface
    if st.borderColor.a > 10'u8:
      st.borderColor = if hoverShift or activeShift: th.accent else: th.border
    st.textColor = th.textMain
  elif st.borderColor.a > 10'u8:
    st.borderColor = if hoverShift or activeShift: th.accent else: th.border
    st.textColor = th.textMain
  else:
    st.textColor = if hoverShift: th.accentFg else: th.textMain
  if st.hasEdgeBorders:
    let brd = if hoverShift or activeShift: th.accent else: th.border
    if st.edgeColors.top.a > 0'u8: st.edgeColors.top = brd
    if st.edgeColors.right.a > 0'u8: st.edgeColors.right = brd
    if st.edgeColors.bottom.a > 0'u8: st.edgeColors.bottom = brd
    if st.edgeColors.left.a > 0'u8: st.edgeColors.left = brd
  if st.gradient.kind != gkNone and st.gradient.stops.len >= 2:
    st.gradient.stops[0].color = th.bgSurface
    st.gradient.stops[^1].color = th.bgElevated
proc remapThemeForeground(c: Color; th: ThemeData): Color =
  ## Maps baked/theme-colored span text toward the active ThemeData palette.
  if c.a < 16'u8: return th.textMain
  if isDangerRedFill(c): return th.danger
  if isSaturatedBrandFill(c):
    if int(c.g) > int(c.r) + 24 and int(c.g) > int(c.b) + 8: return th.success
    return th.accent
  if int(c.r) > int(c.b) + 48 and int(c.g) > int(c.b) + 24: return th.warning
  result = th.textMain
proc reskinSpans*(spans: var seq[RichSpan]; th: ThemeData) =
  ## Reskins rich-text span colors and code/explicit pills to theme tokens.
  for i in 0 ..< spans.len:
    if spans[i].hasColor:
      spans[i].color = remapThemeForeground(spans[i].color, th)
    if spans[i].code:
      spans[i].hasBgColor = true
      spans[i].bgColor = th.bgElevated
    elif spans[i].hasBgColor:
      if isDangerRedFill(spans[i].bgColor): spans[i].bgColor = th.danger
      elif isSaturatedBrandFill(spans[i].bgColor): spans[i].bgColor = th.accent
      else: spans[i].bgColor = th.bgElevated
proc reskinDocStyle(st: VisualStyle; th: ThemeData; bg: Color): VisualStyle =
  result = st
  result.selectionColor = th.selectionColor
  result.textColor = if st.textColor.a > 0'u8: remapThemeForeground(st.textColor, th)
                     else: th.textMain
  if st.bgColor.a > 0'u8: result.bgColor = bg
  if st.borderColor.a > 0'u8: result.borderColor = th.border
  if st.hasEdgeBorders:
    if st.edgeColors.top.a > 0'u8: result.edgeColors.top = th.border
    if st.edgeColors.right.a > 0'u8: result.edgeColors.right = th.border
    if st.edgeColors.bottom.a > 0'u8: result.edgeColors.bottom = th.border
    if st.edgeColors.left.a > 0'u8: result.edgeColors.left = th.border
proc reskinDocStyles*(styles: DocStyles; th: ThemeData): DocStyles =
  ## Reskins a document style policy (body/heading/code/quote + table/rule).
  result = styles
  result.body = reskinDocStyle(styles.body, th, th.bgSurface)
  result.heading = reskinDocStyle(styles.heading, th, th.bgSurface)
  result.code = reskinDocStyle(styles.code, th, th.bgElevated)
  result.quote = reskinDocStyle(styles.quote, th, th.bgSurface)
  if styles.hasBorderColor: result.borderColor = th.border
  if styles.hasTableHeaderBg: result.tableHeaderBg = th.bgElevated
  if styles.hasRuleColor: result.ruleColor = th.border
proc reskinDocBlocks*(blocks: seq[DocBlock]; th: ThemeData): seq[DocBlock] =
  ## Reskins inline span colors across document blocks and table cells.
  result = @[]
  for blk in blocks:
    var b = blk
    reskinSpans(b.spans, th)
    for ri in 0 ..< b.rows.len:
      for ci in 0 ..< b.rows[ri].cells.len:
        reskinSpans(b.rows[ri].cells[ci], th)
    result.add(b)
