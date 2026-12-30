{.feature: "canraise".}
## Pure JSON parsers for IR v2.0.0 Phase 8 motion, transition, transform, and overlay schemas.
## Layer 2 (core): imports contracts/* and std/[json, strformat] ONLY.

import std/json
import contracts/[animation_types, geometry, layout_types, nodes, reactive_types, typography_types]

proc getField(n: JsonNode; key: string): JsonNode {.raises.} =
  var t = parseJson("null")
  result = t.root
  if kind(n) != JObject: return
  for (k, v) in pairs(n):
    if k == key:
      result = v
      return

proc hasField(n: JsonNode; key: string): bool {.raises.} =
  kind(getField(n, key)) != JNull

proc emptyJsonArray(): JsonNode {.raises.} =
  var t = parseJson("[]")
  result = t.root


proc numF32*(n: JsonNode): float32 {.inline, raises.} =
  if kind(n) == JNull: 0.0'f32
  elif kind(n) == JInt: float32(n.getInt())
  elif kind(n) == JFloat: float32(n.getFloat())
  else: raise ValueError

proc parseColor*(n: JsonNode): Color {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  let r = getField(n, "r").getInt()
  let g = getField(n, "g").getInt()
  let b = getField(n, "b").getInt()
  let a = getField(n, "a").getInt()
  if r < 0 or r > 255 or g < 0 or g > 255 or b < 0 or b > 255 or a < 0 or a > 255:
    raise ValueError
  result = Color(r: uint8(r), g: uint8(g), b: uint8(b), a: uint8(a))

proc parseTransform2D*(n: JsonNode): Transform2D {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = Transform2D(
    translateX: numF32(getField(n, "translateX")),
    translateY: numF32(getField(n, "translateY")),
    scaleX: numF32(getField(n, "scaleX")),
    scaleY: numF32(getField(n, "scaleY")),
    rotationRad: (if hasField(n, "rotationRad"): numF32(getField(n, "rotationRad")) else: 0.0'f32),
    originX: (if hasField(n, "originX"): numF32(getField(n, "originX")) else: 0.0'f32),
    originY: (if hasField(n, "originY"): numF32(getField(n, "originY")) else: 0.0'f32)
  )

proc parseCubicBezier*(n: JsonNode): CubicBezier {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  let x1 = numF32(getField(n, "x1"))
  let x2 = numF32(getField(n, "x2"))
  if x1 < 0.0'f32 or x1 > 1.0'f32 or x2 < 0.0'f32 or x2 > 1.0'f32:
    raise ValueError
  result = CubicBezier(x1: x1, y1: numF32(getField(n, "y1")), x2: x2, y2: numF32(getField(n, "y2")))

proc parseTransitionProperty(s: string): TransitionProperty {.raises.} =
  case s
  of "all": tpAll
  of "background-color": tpBackgroundColor
  of "border-color": tpBorderColor
  of "color": tpColor
  of "opacity": tpOpacity
  of "transform": tpTransform
  of "border-radius": tpBorderRadius
  of "box-shadow": tpBoxShadow
  else: raise ValueError

proc i32Clamped*(n: JsonNode; k: string; def = 0'i32): int32 {.inline, raises.} =
  ## Range-checked int32 field read (audit hardening): malformed huge ints
  ## clamp instead of wrapping (release) or raising RangeDefect (debug).
  if kind(n) == JObject and hasField(n, k) and kind(getField(n, k)) == JInt:
    result = int32(clamp(getField(n, k).getInt(), int64(low(int32)), int64(high(int32))))
  else:
    result = def

proc parseTransitions*(arr: JsonNode): seq[TransitionSpec] {.raises.} =
  if kind(arr) != JArray:
    return @[]
  result = newSeqOfCap[TransitionSpec](arr.len)
  for item in arr:
    if kind(item) != JObject: continue
    result.add(TransitionSpec(
      property: parseTransitionProperty(getField(item, "property").getStr()),
      durationSec: max(0.0'f32, numF32(getField(item, "durationSec"))),
      delaySec: max(0.0'f32, numF32(getField(item, "delaySec"))),
      timing: parseCubicBezier(getField(item, "timing"))
    ))

proc parseAnimationDirection(s: string): AnimationDirection {.raises.} =
  case s
  of "normal": adNormal
  of "reverse": adReverse
  of "alternate": adAlternate
  of "alternate-reverse": adAlternateReverse
  else: raise ValueError

proc parseAnimationFillMode(s: string): AnimationFillMode {.raises.} =
  case s
  of "none": afNone
  of "forwards": afForwards
  of "backwards": afBackwards
  of "both": afBoth
  else: raise ValueError

proc parseKeyframeDefs*(arr: JsonNode): seq[KeyframeDef] {.raises.} =
  if kind(arr) != JArray:
    return @[]
  result = newSeqOfCap[KeyframeDef](arr.len)
  for kd in arr:
    if kind(kd) != JObject: continue
    var stops: seq[KeyframeStop] = @[]
    let stopsArr = if hasField(kd, "stops") and kind(getField(kd, "stops")) == JArray: getField(kd, "stops") else: emptyJsonArray()
    for st in stopsArr:
      if kind(st) != JObject: continue
      stops.add(KeyframeStop(
        offset: clamp(numF32(getField(st, "offset")), 0.0'f32, 1.0'f32),
        hasBgColor: hasField(st, "bgColor"),
        bgColor: (if hasField(st, "bgColor"): parseColor(getField(st, "bgColor")) else: Color()),
        hasBorderColor: hasField(st, "borderColor"),
        borderColor: (if hasField(st, "borderColor"): parseColor(getField(st, "borderColor")) else: Color()),
        hasTextColor: hasField(st, "textColor"),
        textColor: (if hasField(st, "textColor"): parseColor(getField(st, "textColor")) else: Color()),
        hasOpacity: hasField(st, "opacity"),
        opacity: (if hasField(st, "opacity"): clamp(numF32(getField(st, "opacity")), 0.0'f32, 1.0'f32) else: 1.0'f32),
        hasTransform: hasField(st, "transform"),
        transform: (if hasField(st, "transform"): parseTransform2D(getField(st, "transform")) else: IdentityTransform),
        hasRadius: hasField(st, "radius"),
        radius: (if hasField(st, "radius"): max(0.0'f32, numF32(getField(st, "radius"))) else: 0.0'f32)
      ))
    result.add(KeyframeDef(name: getField(kd, "name").getStr(), stops: stops))

proc parseAnimationSpec*(n: JsonNode): AnimationSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = AnimationSpec(
    name: getField(n, "name").getStr(),
    durationSec: max(0.0'f32, numF32(getField(n, "durationSec"))),
    delaySec: max(0.0'f32, numF32(getField(n, "delaySec"))),
    iterationCount: numF32(getField(n, "iterationCount")),
    direction: parseAnimationDirection(getField(n, "direction").getStr()),
    fillMode: parseAnimationFillMode(getField(n, "fillMode").getStr()),
    timing: parseCubicBezier(getField(n, "timing")),
    paused: getField(n, "paused").getBool()
  )

proc parseOverlayKind*(s: string): OverlayKind {.raises.} =
  case s
  of "none": okNone
  of "modal": okModal
  of "drawer": okDrawer
  of "popover": okPopover
  of "tooltip": okTooltip
  else: raise ValueError

proc parseOverlaySpec*(n: JsonNode): OverlaySpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = OverlaySpec(
    kind: parseOverlayKind(getField(n, "kind").getStr()),
    triggerId: getField(n, "triggerId").getStr(),
    closeOnClickOutside: getField(n, "closeOnClickOutside").getBool(),
    closeOnEsc: getField(n, "closeOnEsc").getBool(),
    trapFocus: getField(n, "trapFocus").getBool(),
    backdropColor: parseColor(getField(n, "backdropColor")),
    openTransform: parseTransform2D(getField(n, "openTransform")),
    closedTransform: parseTransform2D(getField(n, "closedTransform"))
  )

proc parseTextAreaSpec*(n: JsonNode): TextAreaSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError
  result = TextAreaSpec(
    showLineNumbers: getField(n, "showLineNumbers").getBool(false),
    wordWrap: getField(n, "wordWrap").getBool(true),
    gutterWidth: (if hasField(n, "gutterWidth"): max(0.0'f32, numF32(getField(n, "gutterWidth"))) else: 0.0'f32),
    lineNumberBgColor: parseColor(getField(n, "lineNumberBgColor")),
    lineNumberColor: parseColor(getField(n, "lineNumberColor")),
    currentLineHighlight: getField(n, "currentLineHighlight").getBool(false)
  )

proc parseRichSpans*(arr: JsonNode): seq[RichSpan] {.raises.} =
  if kind(arr) != JArray:
    return @[]
  result = newSeqOfCap[RichSpan](arr.len)
  for item in arr:
    if kind(item) != JObject: continue
    result.add(RichSpan(
      text: getField(item, "text").getStr(),
      i18nKey: (if hasField(item, "i18nKey"): getField(item, "i18nKey").getStr() else: ""),
      bold: getField(item, "bold").getBool(false),
      italic: getField(item, "italic").getBool(false),
      code: getField(item, "code").getBool(false),
      underline: getField(item, "underline").getBool(false),
      href: (if hasField(item, "href"): getField(item, "href").getStr() else: ""),
      hasColor: hasField(item, "color"),
      color: (if hasField(item, "color"): parseColor(getField(item, "color")) else: Color()),
      hasBgColor: hasField(item, "bgColor"),
      bgColor: (if hasField(item, "bgColor"): parseColor(getField(item, "bgColor")) else: Color())
    ))

include ./ir_loader_v2_layout_inc
