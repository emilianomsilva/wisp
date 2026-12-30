proc emptyJsonArray(): JsonNode {.raises.} =
  var t = parseJson("[]")
  result = t.root
{.feature: "canraise".}
proc parseRect(n: JsonNode): Rect {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = Rect(
    x: numF32(getField(n, "x")), y: numF32(getField(n, "y")),
    w: numF32(getField(n, "w")), h: numF32(getField(n, "h"))
  )
proc parseEdgeInsets(n: JsonNode): EdgeInsets {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = EdgeInsets(
    top: numF32(getField(n, "top")), right: numF32(getField(n, "right")),
    bottom: numF32(getField(n, "bottom")), left: numF32(getField(n, "left"))
  )
proc parseAnchor(n: JsonNode): AnchorSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = AnchorSpec(
    ax: numF32(getField(n, "ax")), ay: numF32(getField(n, "ay")),
    aw: numF32(getField(n, "aw")), ah: numF32(getField(n, "ah")),
    minW: numF32(getField(n, "minW")), minH: numF32(getField(n, "minH"))
  )
func parseTextAlign(s: string): TextAlign {.raises.} =
  case s
  of "left": taLeft
  of "center": taCenter
  of "right": taRight
  else: raise ValueError
func parseTextVAlign(s: string): TextVAlign {.raises.} =
  case s
  of "top": tvTop
  of "center": tvCenter
  else: raise ValueError
func parseOverflowPolicy(s: string): OverflowPolicy {.raises.} =
  case s
  of "ellipsis": opEllipsis
  of "clip": opClip
  of "shrinkToFit": opShrinkToFit
  else: raise ValueError
func parseBoxFit(s: string): BoxFit {.raises.} =
  case s
  of "fill": bfFill
  of "contain": bfContain
  of "cover": bfCover
  of "fitWidth": bfFitWidth
  of "fitHeight": bfFitHeight
  of "none", "noneFit", "bfNoneFit": bfNoneFit
  of "scaleDown": bfScaleDown
  else: raise ValueError
func parseCursorKind(s: string): CursorKind {.raises.} =
  case s
  of "default": ckDefault
  of "pointer": ckPointer
  of "text": ckText
  of "resizeEW", "ew-resize": ckResizeEW
  of "resizeNS", "ns-resize": ckResizeNS
  of "resizeNWSE", "nwse-resize": ckResizeNWSE
  of "resizeNESW", "nesw-resize": ckResizeNESW
  of "grab": ckGrab
  of "grabbing": ckGrabbing
  of "notAllowed", "not-allowed": ckNotAllowed
  of "wait": ckWait
  of "crosshair": ckCrosshair
  of "move": ckMove
  else: raise ValueError
func parseNodeKind(s: string): NodeKind {.raises.} =
  case s
  of "panel": nkPanel
  of "button": nkButton
  of "textInput": nkTextInput
  of "viewport": nkViewport
  of "textArea": nkTextArea
  of "richText": nkRichText
  of "table": nkTable
  of "checkbox": nkCheckbox
  of "radio": nkRadio
  of "select": nkSelect
  of "slider": nkSlider
  of "document": nkDocument
  else: raise ValueError
func parseLayoutDirection(s: string): LayoutDirection {.raises.} =
  case s
  of "ltr": ldLtr
  of "rtl": ldRtl
  else: raise ValueError
proc parseRadii(n: JsonNode): CornerRadii {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = CornerRadii(
    topLeft: numF32(getField(n, "topLeft")), topRight: numF32(getField(n, "topRight")),
    bottomRight: numF32(getField(n, "bottomRight")), bottomLeft: numF32(getField(n, "bottomLeft"))
  )
proc parseEdgeColors(n: JsonNode): EdgeColors {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = EdgeColors(
    top: parseColor(getField(n, "top")), right: parseColor(getField(n, "right")),
    bottom: parseColor(getField(n, "bottom")), left: parseColor(getField(n, "left"))
  )
proc parseBoxShadow(n: JsonNode): BoxShadow {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = BoxShadow(
    offsetX: numF32(getField(n, "offsetX")), offsetY: numF32(getField(n, "offsetY")),
    blurRadius: max(0.0'f32, numF32(getField(n, "blurRadius"))),
    spreadRadius: numF32(getField(n, "spreadRadius")),
    color: parseColor(getField(n, "color")),
    inset: getField(n, "inset").getBool()
  )
func parseGradientKind(s: string): GradientKind {.raises.} =
  case s
  of "none": gkNone
  of "linear": gkLinear
  of "radial": gkRadial
  else: raise ValueError
proc parseGradient(n: JsonNode): GradientSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  let stopsArr = getField(n, "stops")
  var stops = newSeqOfCap[GradientStop](stopsArr.len)
  for s in stopsArr:
    stops.add(GradientStop(
      offset: clamp(numF32(getField(s, "offset")), 0.0'f32, 1.0'f32),
      color: parseColor(getField(s, "color"))
    ))
  result = GradientSpec(
    kind: parseGradientKind(getField(n, "kind").getStr()),
    angleDeg: numF32(getField(n, "angleDeg")),
    cx: numF32(getField(n, "cx")), cy: numF32(getField(n, "cy")),
    stops: stops
  )
func parseVectorOpKind(s: string): VectorOpKind {.raises.} =
  case s
  of "polyline", "voPolyline": voPolyline
  of "quad", "voQuad": voQuad
  of "cubic", "voCubic": voCubic
  of "arc", "voArc": voArc
  else: raise ValueError
func parseStrokeCap(s: string): int32 {.raises.} =
  case s
  of "", "butt": 0'i32
  of "round": 1'i32
  of "square": 2'i32
  else: raise ValueError
func parseStrokeJoin(s: string): int32 {.raises.} =
  case s
  of "", "miter": 0'i32
  of "round": 1'i32
  of "bevel": 2'i32
  else: raise ValueError
func parseIconKind(s: string): IconKind {.raises.} =
  try:
    result = parseEnum[IconKind](s)
  except ErrorCode:
    raise ValueError
func parseIconSource(s: string): IconSourceKind {.raises.} =
  case s
  of "iksVector", "vector": iksVector
  of "iksGlyph", "glyph": iksGlyph
  of "iksImage", "image": iksImage
  else: raise ValueError
proc parseSvgPaths(arr: JsonNode): seq[VectorPathOp] {.raises.} =
  if kind(arr) != JArray:
    return @[]
  result = newSeqOfCap[VectorPathOp](arr.len)
  for p in arr:
    if p.kind != JObject: continue
    var pts: seq[float32] = @[]
    let ptsArr = if hasField(p, "points") and kind(getField(p, "points")) == JArray: getField(p, "points") else: emptyJsonArray()
    for v in ptsArr:
      pts.add(numF32(v))
    result.add(VectorPathOp(
      opKind: (if hasField(p, "opKind"): parseVectorOpKind(getField(p, "opKind").getStr()) else: voPolyline),
      points: pts,
      closed: getField(p, "closed").getBool(),
      fillColor: parseColor(getField(p, "fillColor")),
      strokeColor: parseColor(getField(p, "strokeColor")),
      strokeWidth: max(0.0'f32, numF32(getField(p, "strokeWidth"))),
      strokeCap: (if hasField(p, "strokeCap"): parseStrokeCap(getField(p, "strokeCap").getStr()) else: 0'i32),
      strokeJoin: (if hasField(p, "strokeJoin"): parseStrokeJoin(getField(p, "strokeJoin").getStr()) else: 0'i32)
    ))
proc parseIconSpec(n: JsonNode): IconSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = IconSpec(
    kind: (if hasField(n, "kind"): parseIconKind(getField(n, "kind").getStr()) else: ikNone),
    source: (if hasField(n, "source"): parseIconSource(getField(n, "source").getStr()) else: iksVector),
    codepoint: (if hasField(n, "codepoint"): int32(getField(n, "codepoint").getInt()) else: 0'i32),
    fontRole: (if hasField(n, "fontRole"): int32(getField(n, "fontRole").getInt()) else: 0'i32),
    paths: (if hasField(n, "paths"): parseSvgPaths(getField(n, "paths")) else: @[]),
    viewBoxW: (if hasField(n, "viewBoxW"): numF32(getField(n, "viewBoxW")) else: 0.0'f32),
    viewBoxH: (if hasField(n, "viewBoxH"): numF32(getField(n, "viewBoxH")) else: 0.0'f32),
    imageId: getField(n, "imageId").getStr(""),
    useCurrentColor: getField(n, "useCurrentColor").getBool(false),
    mirrorRtl: getField(n, "mirrorRtl").getBool(false)
  )
proc parseVisualStyle(n: JsonNode): VisualStyle {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  let fw = getField(n, "fontWeight").getInt()
  if fw < 100 or fw > 900:
    raise ValueError
  result = VisualStyle(
    bgColor: parseColor(getField(n, "bgColor")),
    borderColor: parseColor(getField(n, "borderColor")),
    textColor: parseColor(getField(n, "textColor")),
    selectionColor: parseColor(getField(n, "selectionColor")),
    borderWidth: numF32(getField(n, "borderWidth")),
    radius: numF32(getField(n, "radius")),
    fontSize: clamp(numF32(getField(n, "fontSize")), 0.0'f32, 512.0'f32), # audit hardening: bound rasterizer input
    lineHeight: numF32(getField(n, "lineHeight")),
    fontWeight: int32(fw),
    letterSpacing: (if hasField(n, "letterSpacing"): numF32(getField(n, "letterSpacing")) else: 0.0'f32),
    monospace: getField(n, "monospace").getBool(false),
    opacity: numF32(getField(n, "opacity")),
    padding: parseEdgeInsets(getField(n, "padding")),
    textAlign: parseTextAlign(getField(n, "textAlign").getStr()),
    hasRadii: hasField(n, "radii"),
    radii: (if hasField(n, "radii"): parseRadii(getField(n, "radii")) else: CornerRadii()),
    hasEdgeBorders: hasField(n, "edgeWidths") or hasField(n, "edgeColors"),
    edgeWidths: (if hasField(n, "edgeWidths"): parseEdgeInsets(getField(n, "edgeWidths")) else: EdgeInsets()),
    edgeColors: (if hasField(n, "edgeColors"): parseEdgeColors(getField(n, "edgeColors")) else: EdgeColors()),
    shadow: (if hasField(n, "shadow"): parseBoxShadow(getField(n, "shadow")) else: BoxShadow()),
    shadows: (if hasField(n, "shadows") and kind(getField(n, "shadows")) == JArray:
                var ss: seq[BoxShadow] = @[]
                for s in getField(n, "shadows"): ss.add(parseBoxShadow(s))
                ss
              else: @[]),
    outlineColor: (if hasField(n, "outlineColor"): parseColor(getField(n, "outlineColor")) else: Color()),
    outlineWidth: (if hasField(n, "outlineWidth"): max(0.0'f32, numF32(getField(n, "outlineWidth"))) else: 0.0'f32),
    outlineOffset: (if hasField(n, "outlineOffset"): numF32(getField(n, "outlineOffset")) else: 0.0'f32),
    gradient: (if hasField(n, "gradient"): parseGradient(getField(n, "gradient")) else: GradientSpec(kind: gkNone, stops: @[])),
    hasTransform: hasField(n, "transform"),
    transform: (if hasField(n, "transform"): parseTransform2D(getField(n, "transform")) else: IdentityTransform)
  )
proc zeroViewportSpec(): ViewportSpec {.raises.} =
  ## Zero viewport spec for non-viewport nodes (single construction site).
  ViewportSpec(
    rowHeight: 0.0'f32, rowPaddingX: 0.0'f32,
    rowHoverColor: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 0'u8),
    rowSelectedColor: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 0'u8),
    scrollbarThumbColor: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 0'u8)
  )
proc parseViewportSpec(n: JsonNode): ViewportSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = ViewportSpec(
    rowHeight: numF32(getField(n, "rowHeight")),
    rowPaddingX: numF32(getField(n, "rowPaddingX")),
    rowHoverColor: parseColor(getField(n, "rowHoverColor")),
    rowSelectedColor: parseColor(getField(n, "rowSelectedColor")),
    scrollbarThumbColor: parseColor(getField(n, "scrollbarThumbColor")),
    scrollbarTrackColor: (if hasField(n, "scrollbarTrackColor"): parseColor(getField(n, "scrollbarTrackColor")) else: Color()),
    scrollbarWidth: (if hasField(n, "scrollbarWidth"): numF32(getField(n, "scrollbarWidth")) else: 0.0'f32),
    scrollbarRadius: (if hasField(n, "scrollbarRadius"): numF32(getField(n, "scrollbarRadius")) else: 0.0'f32)
  )
