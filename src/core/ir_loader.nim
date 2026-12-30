{.feature: "canraise".}
## Pure headless ScreenIR parser & validator (no OS/file I/O imports).
## Layer 2 (core): imports contracts and pure stdlib (json, sets, strformat, unicode) only.
import std/[json, sets, strutils, unicode]
import contracts/[animation_types, geometry, layout_ext_types, layout_types, nodes, scene_types, style, typography_types, widget_types]
import ./[class_deltas, ir_loader_scene, ir_loader_v2, ir_loader_widgets]
proc jsonArrayGet(n: JsonNode; idx: int): JsonNode =
  var t = parseJson("null")
  result = t.root
  if kind(n) != JArray: return
  var i = 0
  for el in items(n):
    if i == idx:
      result = el
      return
    inc i
proc getField(n: JsonNode; key: string): JsonNode =
  var t = parseJson("null")
  result = t.root
  if kind(n) != JObject: return
  for (k, v) in pairs(n):
    if k == key:
      result = v
      return
proc hasField(n: JsonNode; key: string): bool =
  kind(getField(n, key)) != JNull
include ./ir_loader_parse_inc
proc parseScreenIrJson*(root: JsonNode): ScreenIR {.raises.} =
  ## Parses a pre-parsed ScreenIR JSON tree into a validated pure ScreenIR value.
  if kind(root) != JObject:
    raise ValueError
  let ver = getField(root, "schemaVersion").getStr()
  if ver != IrSchemaVersion and ver != IrSchemaVersionV2:
    raise ValueError
  var parsedImages: seq[ImageAsset] = @[]
  if hasField(root, "images") and kind(getField(root, "images")) == JArray:
    for im in getField(root, "images"):
      var iw = 0'i32
      var ih = 0'i32
      if hasField(im, "width") and kind(getField(im, "width")) == JInt:
        iw = int32(clamp(getField(im, "width").getInt(), 0'i64, int64(high(int32))))
      if hasField(im, "height") and kind(getField(im, "height")) == JInt:
        ih = int32(clamp(getField(im, "height").getInt(), 0'i64, int64(high(int32))))
      parsedImages.add(ImageAsset(
        id: getField(im, "id").getStr(),
        mimeType: getField(im, "mimeType").getStr(),
        dataBase64: getField(im, "dataBase64").getStr(),
        width: iw,
        height: ih
      ))
  var parsedAnims: seq[KeyframeDef] = @[]
  if hasField(root, "animations") and kind(getField(root, "animations")) == JArray:
    parsedAnims = parseKeyframeDefs(getField(root, "animations"))
  let nodesArr = getField(root, "nodes")
  if kind(nodesArr) != JArray:
    raise ValueError
  var parsedNodes = newSeqOfCap[InteractiveNode](nodesArr.len)
  var seenIds = initHashSet[string]()
  var prevZ = 0'i32
  for i in 0 ..< nodesArr.len:
    let n = jsonArrayGet(nodesArr, i)
    let idStr = getField(n, "id").getStr()
    if idStr.len == 0 or idStr in seenIds:
      raise ValueError
    let kind = parseNodeKind(getField(n, "kind").getStr())
    let z = i32Clamped(n, "zOrder")
    if z < 0'i32 or z < prevZ:
      raise ValueError
    prevZ = z
    let clipId = getField(n, "parentClipId").getStr()
    if clipId.len > 0 and clipId notin seenIds:
      raise ValueError
    let baseRect = parseRect(getField(n, "baseRect"))
    let styleNorm = parseVisualStyle(getField(n, "styleNormal"))
    let styleHov = if hasField(n, "styleHover"): parseVisualStyle(getField(n, "styleHover")) else: styleNorm
    let styleAct = if hasField(n, "styleActive"): parseVisualStyle(getField(n, "styleActive")) else: styleNorm
    let styleFoc = if hasField(n, "styleFocus"): parseVisualStyle(getField(n, "styleFocus")) else: styleNorm
    let textVal = getField(n, "text").getStr()
    let phVal = getField(n, "placeholder").getStr()
    let caretEnd = int32(textVal.runeLen)
    proc laySpecFor(node: JsonNode): ContainerLayout {.raises.} =
      if hasField(node, "layout"): parseContainerLayout(getField(node, "layout"))
      else: ContainerLayout(mode: lmNone, flexDirection: fdRow, flexWrap: fwNowrap,
                            justifyContent: jcFlexStart, alignItems: aiStretch)
    proc fiSpecFor(node: JsonNode): FlexItemSpec {.raises.} =
      if hasField(node, "flexItem"): parseFlexItemSpec(getField(node, "flexItem"))
      else: FlexItemSpec(grow: 0.0'f32, shrink: 1.0'f32, basis: -1.0'f32, colSpan: 1'i32, rowSpan: 1'i32)
    let bpList = if hasField(n, "breakpoints"): parseBreakpoints(getField(n, "breakpoints")) else: @[]
    let isVis = getField(n, "visible").getBool()
    let actCls = if hasField(n, "activeClasses"):
                   var cls: seq[string] = @[]
                   for cItem in getField(n, "activeClasses"): cls.add(cItem.getStr())
                   cls
                 else: @[]
    let clsDeltas = if hasField(n, "classDeltas"): parseStyleDeltas(getField(n, "classDeltas")) else: @[]
    let dockStr = if hasField(n, "dockZone"): getField(n, "dockZone").getStr() else: ""
    let bindAttrStr = if hasField(n, "bindAttr"): getField(n, "bindAttr").getStr() else: "text"
    let tblParsed = if kind == nkTable and hasField(n, "table"): parseTableSpec(getField(n, "table"))
                    else: (TableSpec(), TableState(selectedRow: -1'i32, hoveredRow: -1'i32, sortCol: -1'i32))
    let formSpec = if hasField(n, "form"): parseFormControlSpec(getField(n, "form")) else: FormControlSpec(selectedIndex: -1'i32)
    parsedNodes.add(InteractiveNode(
      id: idStr, kind: kind, zOrder: z, parentClipId: clipId,
      baseRect: baseRect, anchor: parseAnchor(getField(n, "anchor")),
      styleNormal: styleNorm, styleHover: styleHov,
      styleActive: styleAct, styleFocus: styleFoc,
      text: textVal, i18nKey: getField(n, "i18nKey").getStr(),
      placeholder: phVal, placeholderI18nKey: getField(n, "placeholderI18nKey").getStr(),
      placeholderColor: parseColor(getField(n, "placeholderColor")),
      overflowPolicy: parseOverflowPolicy(getField(n, "overflowPolicy").getStr()),
      minFontSize: numF32(getField(n, "minFontSize")),
      textVAlign: parseTextVAlign(getField(n, "textVAlign").getStr()),
      cursor: parseCursorKind(getField(n, "cursor").getStr()),
      disabled: getField(n, "disabled").getBool(),
      readOnly: (if hasField(n, "readOnly"): getField(n, "readOnly").getBool() else: false),
      visible: isVis,
      viewport: (if kind == nkViewport: parseViewportSpec(getField(n, "viewport")) else: zeroViewportSpec()),
      imageId: (if hasField(n, "imageId"): getField(n, "imageId").getStr() else: ""),
      fit: (if hasField(n, "fit"): parseBoxFit(getField(n, "fit").getStr()) else: bfFill),
      svgPaths: (if hasField(n, "svgPaths"): parseSvgPaths(getField(n, "svgPaths")) else: @[]),
      parentId: (if hasField(n, "parentId"): getField(n, "parentId").getStr() else: ""),
      transitions: (if hasField(n, "transitions"): parseTransitions(getField(n, "transitions")) else: @[]),
      animation: (if hasField(n, "animation"): parseAnimationSpec(getField(n, "animation")) else: AnimationSpec()),
      overlay: (if hasField(n, "overlay"): parseOverlaySpec(getField(n, "overlay")) else: OverlaySpec()),
      overlayInitialOpen: (if hasField(n, "overlayInitialOpen"): getField(n, "overlayInitialOpen").getBool() else: true),
      textArea: (if hasField(n, "textArea"): parseTextAreaSpec(getField(n, "textArea")) else: TextAreaSpec()),
      spans: (if hasField(n, "spans"): parseRichSpans(getField(n, "spans")) else: @[]),
      baseVisible: isVis, baseLayout: laySpecFor(n), layout: laySpecFor(n),
      baseFlexItem: fiSpecFor(n), flexItem: fiSpecFor(n), breakpoints: bpList,
      a11yRole: (if hasField(n, "a11yRole"): getField(n, "a11yRole").getStr() else: ""),
      a11yLabel: (if hasField(n, "a11yLabel"): getField(n, "a11yLabel").getStr() else: ""),
      a11yHint: (if hasField(n, "a11yHint"): getField(n, "a11yHint").getStr() else: ""),
      a11yValue: (if hasField(n, "a11yValue"): getField(n, "a11yValue").getStr() else: ""),
      icon: (if hasField(n, "icon"): parseIconSpec(getField(n, "icon")) else: IconSpec()),
      bindKey: (if hasField(n, "bindKey"): getField(n, "bindKey").getStr() else: ""),
      bindAttr: parseBindTarget(bindAttrStr),
      activeClasses: actCls, classDeltas: clsDeltas,
      dockZone: parseDockZone(dockStr),
      dockTitle: (if hasField(n, "dockTitle"): getField(n, "dockTitle").getStr() else: ""),
      splitRatio: (if hasField(n, "splitRatio"): numF32(getField(n, "splitRatio")) else: 0.25'f32),
      baseStyleNormal: styleNorm,
      table: tblParsed.spec,
      tableState: tblParsed.initState,
      form: formSpec,
      scene2d: (if hasField(n, "scene2d"): parseScene2DSpec(getField(n, "scene2d")) else: Scene2D(cameraZoom: 1.0'f32)),
      hasScene2d: hasField(n, "scene2d") and kind(getField(n, "scene2d")) == JObject,
      scene3d: (if hasField(n, "scene3d"): parseScene3DSpec(getField(n, "scene3d")) else: Scene3D()),
      hasScene3d: hasField(n, "scene3d") and kind(getField(n, "scene3d")) == JObject,
      widgetHint: (if hasField(n, "widgetHint"): parseWidgetHint(getField(n, "widgetHint")) else: WidgetHintSpec()),
      rect: baseRect, displayText: textVal, displayPlaceholder: phVal,
      caretRuneIdx: caretEnd, selectionAnchor: caretEnd, scrollOffsetX: 0.0'f32,
      list: VirtualListState(itemCount: 0'i32, scrollY: 0.0'f32,
                             selectedIndex: NoRow, hoveredIndex: NoRow)
    ))
    if actCls.len > 0:
      applyClassDeltas(parsedNodes[^1])
    seenIds.incl(idStr)
  result = ScreenIR(
    schemaVersion: ver,
    screenId: getField(root, "screenId").getStr(),
    title: getField(root, "title").getStr(),
    titleI18nKey: getField(root, "titleI18nKey").getStr(),
    direction: parseLayoutDirection(getField(root, "direction").getStr()),
    baseDirection: parseLayoutDirection(getField(root, "direction").getStr()),
    mirroredRtl: false,
    backgroundColor: parseColor(getField(root, "backgroundColor")),
    fontFamily: getField(root, "fontFamily").getStr(),
    refW1: numF32(getField(root, "refW1")), refH1: numF32(getField(root, "refH1")),
    refW2: numF32(getField(root, "refW2")), refH2: numF32(getField(root, "refH2")),
    minWindowW: numF32(getField(root, "minWindowW")), minWindowH: numF32(getField(root, "minWindowH")),
    images: parsedImages,
    animations: parsedAnims,
    nodes: parsedNodes
  )
proc parseScreenIr*(jsonStr: string): ScreenIR {.raises.} =
  ## Parses raw *.ssir.json text into a ScreenIR.
  var t = parseJson(jsonStr)
  result = parseScreenIrJson(t.root)
