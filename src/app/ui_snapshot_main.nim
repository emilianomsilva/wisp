## Headless kit snapshot CLI: builds a token-driven sample UI, reconciles and
## renders it on the deterministic CPU rasterizer to binary PPM (P6).
## Usage: nimony c -r src/app/ui_snapshot_main.nim [out.ppm] [light|dark]
##        then inspect the PPM in any image viewer or convert to PNG.

import std/[os, strutils, syncio, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style, widget_types]
import core/[animator, draw_builder, overlay]
import backends/render_software
import widgets/widgets
import ./bootstrap

proc buildSample(th: ThemeData): Widget =
  useKitTheme(th)
  let grid = uiDataGrid("snapGrid",
    columns = @[TableColSpec(title: "Name", width: 220.0'f32, align: taLeft, sortable: true),
                TableColSpec(title: "Role", width: 160.0'f32, align: taLeft, sortable: true),
                TableColSpec(title: "Status", width: 140.0'f32, align: taLeft, sortable: true)],
    rows = @[@["Ada Lovelace", "Admin", "Active"], @["Linus Torvalds", "Editor", "Away"],
             @["Grace Hopper", "Viewer", "Active"]])
  let page = uiPage(id = "snapPage", title = "wisp kit snapshot",
    breadcrumbs = @["Suite", "Snapshot"],
    sidebar = uiNavList("snapNav", @["Overview", "Components", "Data"], 1),
    content = uiVStack(@[
      uiSection("snapOverview", "Overview",
        description = "Token-driven kit UI rendered headlessly by the CPU backend.",
        children = @[
          uiHStack(@[
            expanded(child = uiStatCard("snapStat1", "Users", "12,480")),
            expanded(child = uiStatCard("snapStat2", "Uptime", "99.98%")),
            expanded(child = uiStatCard("snapStat3", "Latency", "42 ms"))
          ]),
          uiCard("snapChart", title = "Traffic", subtitle = "12 periods", children = @[
            uiBarChart("snapBars", @[12.0'f32, 18.0'f32, 9.0'f32, 24.0'f32, 30.0'f32, 22.0'f32, 35.0'f32]),
            uiSparkline("snapSpark", @[1.0'f32, 3.0'f32, 2.0'f32, 5.0'f32, 4.0'f32, 7.0'f32], tone = ktnSuccess)
          ]),
          grid
        ])
    ], theme = th),
    footer = uiHStack(@[uiStatusDot("snapDot", ktnSuccess),
                        uiText("headless snapshot · deterministic", ktrCaption, th.textMuted, theme = th)], theme = th),
    theme = th)
  page

proc writePpm(path: string; w, h: int32; rgba: openArray[uint8]) {.raises.} =
  var data = "P6\n" & $w & " " & $h & "\n255\n"
  let n = int(w * h)
  for i in 0 ..< n:
    let o = i * 4
    data.add(char(rgba[o])); data.add(char(rgba[o + 1])); data.add(char(rgba[o + 2]))
  writeFile(path, data)

proc main() {.raises.} =
  var outPath = "build/ui_snapshot.ppm"
  var light = false
  for p in commandLineParams():
    if p == "light": light = true
    elif not p.startsWith("-"): outPath = p
  let boot = initAppBootstrap()
  let w = 1120'i32
  let h = 760'i32
  let th = if light: defaultLightTheme() else: defaultDarkTheme()
  var tree = buildSample(th)
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, float32(w), float32(h), retained, nodes, input, evs,
                     boot.measure, theme = th, layoutRects = addr rects,
                     metrics = boot.metrics)
  var screen = ScreenIR(title: "snapshot", refW1: float32(w), refH1: float32(h),
                        backgroundColor: th.bgApp, nodes: nodes)
  var overlays = initOverlays(screen, th.tooltipDelay, th.tooltipDismiss)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](), animator,
                     overlays, boot.measure, cmds, float32(w), float32(h))
  let surf = renderToRgba(w, h, th.bgApp, cmds, boot.font)
  writePpm(outPath, surf.width, surf.height, surf.rgba)
  echo "ui_snapshot wrote ", outPath, " (", w, "x", h, ", ", cmds.len, " draw cmds)"

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
