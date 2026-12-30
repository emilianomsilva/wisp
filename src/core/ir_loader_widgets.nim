{.feature: "canraise".}
## Pure JSON Parsers for Formatted Tables (TableSpec) and Form Controls (FormControlSpec).
## Layer 2 (core): imports contracts/*, ir_loader_v2, and std/json ONLY.

import std/json
import contracts/[geometry, style, widget_types]
import ./ir_loader_v2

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


proc parseColAlign(s: string): TextAlign {.raises.} =
  case s
  of "left": taLeft
  of "center": taCenter
  of "right": taRight
  else: raise ValueError

proc parseTableSpec*(n: JsonNode): tuple[spec: TableSpec; initState: TableState] {.raises.} =
  if kind(n) != JObject:
    raise ValueError  # "Expected TableSpec JSON object.")
  var cols: seq[TableColSpec] = @[]
  var rows: seq[seq[string]] = @[]
  let spec = TableSpec(columns: cols, initialRows: rows)
  let st = TableState(rows: rows, scrollY: 0.0'f32, selectedRow: -1'i32, hoveredRow: -1'i32, sortCol: -1'i32)
  return (spec: spec, initState: st)

proc parseFormControlSpec*(n: JsonNode): FormControlSpec {.raises.} =
  if kind(n) != JObject:
    raise ValueError  # "Expected FormControlSpec JSON object.")
  var opts: seq[string] = @[]
  if hasField(n, "options") and kind(getField(n, "options")) == JArray:
    for o in getField(n, "options"): opts.add(o.getStr())
  let sMin = if hasField(n, "sliderMin"): numF32(getField(n, "sliderMin")) else: 0.0'f32
  let sMax = if hasField(n, "sliderMax"): max(sMin + 0.0001'f32, numF32(getField(n, "sliderMax"))) else: 100.0'f32
  let sVal = if hasField(n, "sliderValue"): clamp(numF32(getField(n, "sliderValue")), sMin, sMax) else: sMin
  result = FormControlSpec(
    checked: getField(n, "checked").getBool(false),
    radioGroup: (if hasField(n, "radioGroup"): getField(n, "radioGroup").getStr() else: ""),
    sliderMin: sMin, sliderMax: sMax,
    sliderStep: (if hasField(n, "sliderStep"): max(0.0'f32, numF32(getField(n, "sliderStep"))) else: 1.0'f32),
    sliderValue: sVal,
    options: opts,
    selectedIndex: (if hasField(n, "selectedIndex"): i32Clamped(n, "selectedIndex") else: (if opts.len > 0: 0'i32 else: -1'i32)),
    accentColor: (if hasField(n, "accentColor"): parseColor(getField(n, "accentColor")) else: Color(r: 16'u8, g: 185'u8, b: 129'u8, a: 255'u8))
  )
