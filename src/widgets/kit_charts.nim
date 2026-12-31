## Kit data-visualization widgets: bar chart, sparkline/line chart, gauge.
## Pure composition over widgets + vector paths, token-colored, no new kinds.
## Layer 2.5 (widgets): imports contracts/* and sibling widget modules ONLY.

import std/math
import contracts/[events, geometry, nodes, style]
import ./[catalog, catalog_chrome, catalog_icons, constraints, kit, theme, widget_types]

proc uiBarChart*(id: string; values: seq[float32]; height = 0.0'f32;
                 tone = ktnPrimary; theme = currentKitTheme()): Widget =
  let (bg, brd, fg) = kitToneColors(theme, tone)
  discard brd; discard fg
  let h = if height > 0.0'f32: height else: theme.spacingLg * 4.0'f32
  var mx = 1.0'f32
  for v in values:
    if v > mx: mx = v
  var bars: seq[Widget] = @[]
  for i, v in values:
    let frac = clamp(v / mx, 0.0'f32, 1.0'f32)
    let bh = max(theme.borderWidth, h * frac)
    let bar = container(id = id & ":bar:" & $i, bg = bg, border = theme.border,
                        borderWidth = 0.0'f32, radius = theme.radiusSm,
                        fixedW = theme.spacingSm, fixedH = bh, theme = theme)
    bars.add(expanded(child = column(id = id & ":col:" & $i,
                                     mainAlign = maaEnd, crossAlign = caaCenter,
                                     children = @[bar])))
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaEnd,
      fixedH = h, children = bars)

proc uiSparkline*(id: string; values: seq[float32]; width = 0.0'f32;
                  height = 0.0'f32; tone = ktnPrimary;
                  theme = currentKitTheme()): Widget =
  let w = if width > 0.0'f32: width else: theme.spacingLg * 5.0'f32
  let h = if height > 0.0'f32: height else: theme.spacingLg
  let col = kitToneColors(theme, tone).bg
  var mx = 0.001'f32
  var mn = 0.0'f32
  for v in values:
    if v > mx: mx = v
    if v < mn: mn = v
  var pts: seq[float32] = @[]
  let n = values.len
  for i, v in values:
    let x = if n > 1: float32(i) / float32(n - 1) else: 0.0'f32
    let y = 1.0'f32 - (v - mn) / (mx - mn)
    pts.add(x); pts.add(clamp(y, 0.0'f32, 1.0'f32))
  let spec = IconSpec(kind: ikNone, source: iksVector, codepoint: 0'i32,
    fontRole: 0'i32, paths: @[VectorPathOp(opKind: voPolyline, points: pts,
      closed: false, fillColor: Color(), strokeColor: col,
      strokeWidth: 0.1'f32, strokeCap: 1'i32, strokeJoin: 1'i32)],
    viewBoxW: 24.0'f32, viewBoxH: 24.0'f32, imageId: "",
    useCurrentColor: true, mirrorRtl: false)
  var ic = icon(id = id, spec = spec, semanticLabel = "Chart", theme = theme)
  ic.fixedW = w
  ic.fixedH = h
  ic.styleNormal.textColor = col
  ic.styleNormal.padding = padAll(0.0'f32)
  ic

proc uiLineChart*(id: string; values: seq[float32]; width = 0.0'f32;
                  height = 0.0'f32; tone = ktnPrimary;
                  theme = currentKitTheme()): Widget =
  uiSparkline(id = id, values = values, width = width, height = height,
              tone = tone, theme = theme)

proc uiGauge*(id: string; value: float32; size = 0.0'f32; label = "";
              theme = currentKitTheme()): Widget =
  let d = if size > 0.0'f32: size else: theme.spacingLg * 2.5'f32
  let g = progressCircular(id = id & ":arc", value = clamp(value, 0.0'f32, 1.0'f32),
                           size = d, theme = theme)
  if label.len == 0: return g
  column(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = @[
    g, text(id = id & ":lbl", text = label, fontSize = theme.fontSizeSm,
            color = theme.textMuted, theme = theme)
  ])

proc uiDonutChart*(id: string; value: float32; size = 0.0'f32; label = "";
                   theme = currentKitTheme()): Widget =
  uiGauge(id = id, value = value, size = size, label = label, theme = theme)
