{.feature: "canraise".}
func parseLayoutMode(s: string): LayoutMode {.raises.} =
  case s
  of "none": lmNone
  of "flex": lmFlex
  of "grid": lmGrid
  else: raise ValueError

func parseFlexDirection(s: string): FlexDirection {.raises.} =
  case s
  of "row": fdRow
  of "row-reverse": fdRowReverse
  of "column": fdColumn
  of "column-reverse": fdColumnReverse
  else: raise ValueError

func parseFlexWrap(s: string): FlexWrap {.raises.} =
  case s
  of "nowrap": fwNowrap
  of "wrap": fwWrap
  else: raise ValueError

func parseJustifyContent(s: string): JustifyContent {.raises.} =
  case s
  of "flex-start": jcFlexStart
  of "flex-end": jcFlexEnd
  of "center": jcCenter
  of "space-between": jcSpaceBetween
  of "space-around": jcSpaceAround
  of "space-evenly": jcSpaceEvenly
  else: raise ValueError

func parseAlignItems(s: string): AlignItems {.raises.} =
  case s
  of "stretch": aiStretch
  of "flex-start": aiFlexStart
  of "flex-end": aiFlexEnd
  of "center": aiCenter
  else: raise ValueError

func parseGridTrackKind(s: string): GridTrackKind {.raises.} =
  case s
  of "px": gtkPx
  of "fr": gtkFr
  of "auto": gtkAuto
  of "percent": gtkPercent
  else: raise ValueError

proc parseGridTracks(arr: JsonNode): seq[GridTrack] {.raises.} =
  if kind(arr) != JArray: return @[]
  result = newSeqOfCap[GridTrack](arr.len)
  for item in arr:
    result.add(GridTrack(
      kind: parseGridTrackKind(getField(item, "kind").getStr()),
      value: max(0.0'f32, numF32(getField(item, "value")))
    ))

proc parseContainerLayout*(n: JsonNode): ContainerLayout {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = ContainerLayout(
    mode: parseLayoutMode(getField(n, "mode").getStr()),
    flexDirection: parseFlexDirection(getField(n, "flexDirection").getStr()),
    flexWrap: parseFlexWrap(getField(n, "flexWrap").getStr()),
    justifyContent: parseJustifyContent(getField(n, "justifyContent").getStr()),
    alignItems: parseAlignItems(getField(n, "alignItems").getStr()),
    rowGap: max(0.0'f32, numF32(getField(n, "rowGap"))),
    columnGap: max(0.0'f32, numF32(getField(n, "columnGap"))),
    autoHeight: getField(n, "autoHeight").getBool(false),
    gridCols: parseGridTracks(getField(n, "gridCols")),
    gridRows: parseGridTracks(getField(n, "gridRows"))
  )

proc parseFlexItemSpec*(n: JsonNode): FlexItemSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = FlexItemSpec(
    grow: max(0.0'f32, numF32(getField(n, "grow"))),
    shrink: max(0.0'f32, numF32(getField(n, "shrink"))),
    basis: numF32(getField(n, "basis")),
    minW: (if hasField(n, "minW"): max(0.0'f32, numF32(getField(n, "minW"))) else: 0.0'f32),
    minH: (if hasField(n, "minH"): max(0.0'f32, numF32(getField(n, "minH"))) else: 0.0'f32),
    maxW: (if hasField(n, "maxW"): max(0.0'f32, numF32(getField(n, "maxW"))) else: 0.0'f32),
    maxH: (if hasField(n, "maxH"): max(0.0'f32, numF32(getField(n, "maxH"))) else: 0.0'f32),
    order: i32Clamped(n, "order"),
    colSpan: clamp(i32Clamped(n, "colSpan", 1'i32), 1'i32, 1024'i32),
    rowSpan: clamp(i32Clamped(n, "rowSpan", 1'i32), 1'i32, 1024'i32)
  )

proc parseBreakpoints*(arr: JsonNode): seq[BreakpointOverride] {.raises.} =
  if kind(arr) != JArray: return @[]
  result = newSeqOfCap[BreakpointOverride](arr.len)
  for b in arr:
    result.add(BreakpointOverride(
      minWidth: (if hasField(b, "minWidth"): numF32(getField(b, "minWidth")) else: 0.0'f32),
      maxWidth: (if hasField(b, "maxWidth"): numF32(getField(b, "maxWidth")) else: 0.0'f32),
      minHeight: (if hasField(b, "minHeight"): numF32(getField(b, "minHeight")) else: 0.0'f32),
      maxHeight: (if hasField(b, "maxHeight"): numF32(getField(b, "maxHeight")) else: 0.0'f32),
      hasVisible: hasField(b, "visible"),
      visible: getField(b, "visible").getBool(true),
      hasFlexDir: hasField(b, "flexDirection"),
      flexDirection: (if hasField(b, "flexDirection"): parseFlexDirection(getField(b, "flexDirection").getStr()) else: fdRow),
      hasFlexWrap: hasField(b, "flexWrap"),
      flexWrap: (if hasField(b, "flexWrap"): parseFlexWrap(getField(b, "flexWrap").getStr()) else: fwNowrap),
      hasRowGap: hasField(b, "rowGap"),
      rowGap: (if hasField(b, "rowGap"): max(0.0'f32, numF32(getField(b, "rowGap"))) else: 0.0'f32),
      hasColumnGap: hasField(b, "columnGap"),
      columnGap: (if hasField(b, "columnGap"): max(0.0'f32, numF32(getField(b, "columnGap"))) else: 0.0'f32),
      hasBasis: hasField(b, "basis"),
      basis: (if hasField(b, "basis"): numF32(getField(b, "basis")) else: -1.0'f32),
      hasGrow: hasField(b, "grow"),
      grow: (if hasField(b, "grow"): max(0.0'f32, numF32(getField(b, "grow"))) else: 0.0'f32),
      hasGridCols: hasField(b, "gridCols"),
      gridCols: (if hasField(b, "gridCols"): parseGridTracks(getField(b, "gridCols")) else: @[])
    ))

proc parseBindTarget*(s: string): BindTarget {.raises.} =
  case s
  of "", "text": btText
  of "value": btValue
  of "visible": btVisible
  of "disabled": btDisabled
  else: raise ValueError

proc parseDockZone*(s: string): DockZone {.raises.} =
  case s
  of "": dzNone
  of "left": dzLeft
  of "right": dzRight
  of "top": dzTop
  of "bottom": dzBottom
  of "center": dzCenter
  of "floating": dzFloating
  else: raise ValueError

proc parseStyleDeltas*(arr: JsonNode): seq[StyleDelta] {.raises.} =
  if kind(arr) != JArray: return @[]
  result = newSeqOfCap[StyleDelta](arr.len)
  for d in arr:
    if d.kind != JObject or not hasField(d, "className") or kind(getField(d, "className")) != JString:
      raise ValueError
    let cname = getField(d, "className").getStr()
    if cname.len == 0:
      raise ValueError
    result.add(StyleDelta(
      className: cname,
      hasBgColor: hasField(d, "bgColor"),
      bgColor: (if hasField(d, "bgColor"): parseColor(getField(d, "bgColor")) else: Color()),
      hasBorderColor: hasField(d, "borderColor"),
      borderColor: (if hasField(d, "borderColor"): parseColor(getField(d, "borderColor")) else: Color()),
      hasTextColor: hasField(d, "textColor"),
      textColor: (if hasField(d, "textColor"): parseColor(getField(d, "textColor")) else: Color()),
      hasBorderWidth: hasField(d, "borderWidth"),
      borderWidth: (if hasField(d, "borderWidth"): max(0.0'f32, numF32(getField(d, "borderWidth"))) else: 0.0'f32),
      hasRadius: hasField(d, "radius"),
      radius: (if hasField(d, "radius"): max(0.0'f32, numF32(getField(d, "radius"))) else: 0.0'f32),
      hasOpacity: hasField(d, "opacity"),
      opacity: (if hasField(d, "opacity"): clamp(numF32(getField(d, "opacity")), 0.0'f32, 1.0'f32) else: 1.0'f32),
      hasVisible: hasField(d, "visible"),
      visible: getField(d, "visible").getBool(true)
    ))

proc parseWidgetHint*(n: JsonNode): WidgetHintSpec {.raises.} =
  if kind(n) != JObject: return WidgetHintSpec()
  var dbs: seq[DocBlockHint] = @[]
  if hasField(n, "docBlocks") and kind(getField(n, "docBlocks")) == JArray:
    for db in getField(n, "docBlocks"):
      if db.kind != JObject: continue
      dbs.add(DocBlockHint(
        kind: getField(db, "kind").getStr(""),
        headingLevel: int32(getField(db, "headingLevel").getInt(1)),
        ordered: getField(db, "ordered").getBool(false),
        taskChecked: getField(db, "taskChecked").getBool(false),
        taskId: getField(db, "taskId").getStr(""),
        spans: (if hasField(db, "spans"): parseRichSpans(getField(db, "spans")) else: @[])
      ))
  WidgetHintSpec(
    hasHint: true,
    widgetKind: getField(n, "widgetKind").getStr(""),
    action: getField(n, "action").getStr(""),
    variant: getField(n, "variant").getStr(""),
    gap: (if hasField(n, "gap"): max(0.0'f32, numF32(getField(n, "gap"))) else: 0.0'f32),
    wrap: getField(n, "wrap").getBool(false),
    scrollY: getField(n, "scrollY").getBool(false),
    flexGrow: (if hasField(n, "flexGrow"): max(0.0'f32, numF32(getField(n, "flexGrow"))) else: 0.0'f32),
    crossAlign: getField(n, "crossAlign").getStr(""),
    mainAlign: getField(n, "mainAlign").getStr(""),
    docBlocks: dbs
  )
