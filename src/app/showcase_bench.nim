## Headless benchmark harness for the full showcase feature set.
## Measures kit build/layout/draw, TUI cell render, software raster,
## centralized 2D/3D scene builders, and theme-pack parsing.
## Layer 4 (app): wires contracts, core, widgets, backends.

import std/[monotimes, strutils, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, scene_types, style, widget_types]
import core/[animator, draw_builder, mesh3d_forms, overlay]
import backends/[font_stb, render_software, render_tui]
import widgets/widgets
import ./[runtime_metrics, showcase_3d_ext]

proc sampleTree(th: ThemeData): Widget =
  uiPage(id = "benchPage", title = "wisp showcase benchmark", theme = th,
    breadcrumbs = @["Suite", "Benchmark"],
    sidebar = uiNavList("benchNav", @["Overview", "Components", "Data"], 0),
    content = uiVStack(gap = kspLg, theme = th, children = @[
      uiHStack(@[
        expanded(child = uiStatCard("bS1", "Users", "12,480", "+4%")),
        expanded(child = uiStatCard("bS2", "Uptime", "99.98%", "30d")),
        expanded(child = uiStatCard("bS3", "Latency", "42 ms", "p95"))
      ]),
      uiSection("bForms", "Forms", children = @[
        uiCard("bCard", title = "Controls", children = @[
          uiTextField("Name", placeholder = "Ada"),
          uiSelect("Role", @["Admin", "Editor", "Viewer"], 0),
          uiSwitch("Active", true),
          uiSlider("bSld", 62.0'f32),
          uiHStack(@[uiButton("Save", variant = bvPrimary), uiButton("Cancel", variant = bvGhost)])
        ])
      ]),
      uiSection("bData", "Data", children = @[
        uiDataGrid("bGrid",
          @[TableColSpec(title: "Name", width: 180.0'f32, align: taLeft, sortable: true),
            TableColSpec(title: "Role", width: 120.0'f32, align: taLeft, sortable: true)],
          @[@["Ada", "Admin"], @["Linus", "Editor"], @["Grace", "Viewer"], @["Alan", "Admin"]],
          sortCol = 0'i32, pageSize = 2'i32),
        uiHStack(@[uiBarChart("bBars", @[3.0'f32, 7.0'f32, 4.0'f32, 9.0'f32]),
                   uiSparkline("bSpark", @[1.0'f32, 3.0'f32, 2.0'f32, 5.0'f32]),
                   uiGauge("bGauge", 0.72'f32, label = "72%")]),
        uiTree("bTree", @[KitTreeNode(id: "t1", label: "root", expanded: true,
          children: @[KitTreeNode(id: "t2", label: "leaf")])]),
        uiCodeView("bCode", "proc main() =\n  echo \"hi\"", theme = th)
      ])
    ]))

proc msBetween(a, b: int64): float32 {.inline.} =
  float32(b - a) / 1.0e6'f32

proc runShowcaseBenchmark*(font: FontEngine; measure: TextMeasurer;
                           th: ThemeData; startupMs = -1.0'f32): string {.raises.} =
  ## Runs deterministic micro-benchmarks and returns a plain-text report.
  useKitTheme(th)
  let rssBoot = currentRssKb()
  let ids = availableThemeIds()
  for id in ids: discard themeByName(id)
  let rssThemes = currentRssKb()
  let tree = sampleTree(th)
  let w = 640'i32; let h = 480'i32
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, float32(w), float32(h), retained, nodes, input, evs,
                     measure, theme = th, layoutRects = addr rects)
  let nodeCount = nodes.len
  var screen = ScreenIR(title: "bench", refW1: float32(w), refH1: float32(h),
                        backgroundColor: th.bgApp, nodes: nodes)
  var overlays = initOverlays(screen, th.tooltipDelay, th.tooltipDismiss)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](),
                     animator, overlays, measure, cmds, float32(w), float32(h))
  let cmdCount = cmds.len
  let rssLayout = currentRssKb()

  # 1) reconcile + layout (fresh retained each iteration to avoid cache effects)
  const LayoutIters = 60
  let t0 = getMonoTime().ticks
  for i in 0 ..< LayoutIters:
    var rt = initRetainedStore()
    var nds: seq[InteractiveNode] = @[]
    var r = initTable[string, Rect]()
    reconcileAndLayout(tree, float32(w), float32(h), rt, nds, input, evs,
                       measure, theme = th, layoutRects = addr r)
  let layoutMs = msBetween(t0, getMonoTime().ticks) / float32(LayoutIters)
  discard reclaimHeapMemory()

  # 2) draw-command emission
  const DrawIters = 120
  let t1 = getMonoTime().ticks
  for i in 0 ..< DrawIters:
    buildFrameDrawCmds(screen, input, initTable[string, seq[string]](),
                       animator, overlays, measure, cmds, float32(w), float32(h))
  let drawMs = msBetween(t1, getMonoTime().ticks) / float32(DrawIters)
  discard reclaimHeapMemory()

  # 3) TUI cell rendering
  const TuiIters = 80
  let cols = 80'i32; let rows = 30'i32
  var tuiCells = 0
  var ansiBytes = 0
  var ansi256Bytes = 0
  var ansi16Bytes = 0
  var tuiIdleDiff = 0
  let t2 = getMonoTime().ticks
  for i in 0 ..< TuiIters:
    let buf = renderCmdsToTuiBuffer(cmds, cols, rows, th.bgApp)
    tuiCells += buf.cells.len
    if i == 0:
      ansiBytes = renderTuiBufferAnsiMode(buf, tcmTruecolor).len
      ansi256Bytes = renderTuiBufferAnsiMode(buf, tcm256).len
      ansi16Bytes = renderTuiBufferAnsiMode(buf, tcm16).len
      var diffState = TuiDiffState()
      discard renderTuiBufferDiff(diffState, buf, tcmTruecolor)
      tuiIdleDiff = renderTuiBufferDiff(diffState, buf, tcmTruecolor).len
  let tuiMs = msBetween(t2, getMonoTime().ticks) / float32(TuiIters)
  discard reclaimHeapMemory()

  # 4) CPU software rasterizer
  const SwIters = 3
  let t3 = getMonoTime().ticks
  var swPixels = 0
  for i in 0 ..< SwIters:
    let surf = renderToRgba(w, h, th.bgApp, cmds, font)
    swPixels = surf.rgba.len
  let swMs = msBetween(t3, getMonoTime().ticks) / float32(SwIters)
  discard reclaimHeapMemory()

  # 5) centralized 2D / 3D scene builders
  const SceneIters = 40
  let wave = buildWaveTerrainMesh(16'i32, 0.22'f32)
  let t4 = getMonoTime().ticks
  var s2 = Scene2D(); var s3 = Scene3D()
  for i in 0 ..< SceneIters:
    let t = float32(i) * 0.05'f32
    s2 = buildShowcaseScene2D(t, th)
    s3 = buildShowcaseScene3D(t, wave, th, false)
  let sceneMs = msBetween(t4, getMonoTime().ticks) / float32(SceneIters)
  discard reclaimHeapMemory()

  # 6) theme pack parsing
  const ThemeIters = 20
  let t5 = getMonoTime().ticks
  for r in 0 ..< ThemeIters:
    for id in ids: discard themeByName(id)
  let themeMs = msBetween(t5, getMonoTime().ticks) / float32(ThemeIters)
  let s2Ok = if s2.width > 0.0'f32: "ok" else: "empty"
  let s3Ok = if s3.meshes.len > 0: "ok" else: "empty"

  result = ""
  var binBytes = 0'i64
  try:
    binBytes = binarySizeBytes()
  except ErrorCode:
    binBytes = 0'i64
  let rssLoops = currentRssKb()
  let peak = peakRssKb()
  let heapTotal = getTotalMem()
  let heapOcc = getOccupiedMem()
  let heapFree = getFreeMem()
  let reclaimedBytes = reclaimHeapMemory()
  let heapTotalAfter = getTotalMem()
  let heapOccAfter = getOccupiedMem()
  let heapFreeAfter = getFreeMem()
  let rss = currentRssKb()
  result.add("=== wisp showcase benchmark (headless, " & $w & "x" & $h & ") ===\n")
  if startupMs >= 0.0'f32:
    result.add("startup bootstrap: " & $int(startupMs * 1000.0'f32) & " us\n")
  result.add("binary size      : " & formatBytes(binBytes) & " (" & $binBytes & " B)\n")
  result.add("RAM current/peak : " & formatBytes(rss * 1024'i64) & " / " &
             formatBytes(peak * 1024'i64) & " (" & $rss & " / " & $peak & " KB)\n")
  result.add("RAM stages       : boot=" & $rssBoot & " KB · +themes=" & $rssThemes &
             " KB · +layout+draw=" & $rssLayout & " KB · after_loops=" & $rssLoops &
             " KB · after_reclaim=" & $rss & " KB (released " & $reclaimedBytes & " B)\n")
  result.add("yrc heap         : total=" & $heapTotal & " B · occupied=" & $heapOcc &
             " B · free=" & $heapFree & " B\n")
  result.add("yrc heap reclaim : total=" & $heapTotalAfter & " B · occupied=" & $heapOccAfter &
             " B · free=" & $heapFreeAfter & " B\n")
  result.add("VRAM(soft frame) : " & formatBytes(int64(swPixels)) & " (" & $swPixels & " B)\n")
  result.add("nodes=" & $nodeCount & " drawCmds=" & $cmdCount & "\n")
  result.add("reconcile+layout : " & $int(layoutMs * 1000.0'f32) & " us/frame (" & $LayoutIters & " iters)\n")
  result.add("draw cmd emit    : " & $int(drawMs * 1000.0'f32) & " us/frame (" & $DrawIters & " iters)\n")
  result.add("TUI cell render  : " & $int(tuiMs * 1000.0'f32) & " us/frame (" & $TuiIters &
    " iters, " & $cols & "x" & $rows & " cells, ANSI truecolor " & $ansiBytes &
    " B / 256c " & $ansi256Bytes & " B / 16c " & $ansi16Bytes &
    " B, idle diff " & $tuiIdleDiff & " B)\n")
  result.add("software raster  : " & $int(swMs * 1000.0'f32) & " us/frame (" & $SwIters & " iters, " & $swPixels & " px)\n")
  result.add("2D+3D scene build: " & $int(sceneMs * 1000.0'f32) & " us/frame (" & $SceneIters & " iters, 2D=" & s2Ok & " 3D=" & s3Ok & ")\n")
  result.add("theme packs parse: " & $int(themeMs * 1000.0'f32) & " us/all (" & $ids.len & " packs, " & $ThemeIters & " rounds)\n")
