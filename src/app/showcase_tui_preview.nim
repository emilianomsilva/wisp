## Rich terminal-cell preview samples for the showcase TUI panel.
## Renders representative kit trees through the real TUI backend and reports
## truecolor/256/16 ANSI frame sizes plus idle diff-frame cost.
## Layer 4 (app): wires contracts, core, widgets, backends.

import std/[tables, unicode]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, scene_types, style,
                  widget_types]
import core/[animator, draw_builder, frame_step, overlay]
import backends/[font_stb, render_tui]
import widgets/widgets

const
  TuiPreviewCols* = 88'i32
  TuiPreviewRows* = 26'i32
  TuiPreviewW* = TuiPreviewCols * 8'i32
  TuiPreviewH* = TuiPreviewRows * 16'i32
  TuiPageCount* = 3'i32

proc tuiSampleTree(page: int32; th: ThemeData): Widget =
  useKitTheme(th)
  let p = ((page mod TuiPageCount) + TuiPageCount) mod TuiPageCount
  case p
  of 0'i32:
    uiVStack(gap = kspSm, theme = th, children = @[
      uiHStack(@[
        uiText("wisp dashboard", ktrHeadline, th.textMain, theme = th),
        uiBanner("tuiBannerLive", "Live", ktnSuccess, theme = th)
      ], theme = th),
      uiHStack(@[
        expanded(child = uiStatCard("tuiS1", "Sessions", "128", "+12%", theme = th)),
        expanded(child = uiStatCard("tuiS2", "Latency", "42 ms", "p95", theme = th)),
        expanded(child = uiStatCard("tuiS3", "Uptime", "99.98%", "30d", theme = th))
      ], theme = th),
      uiHStack(@[
        expanded(child = uiCard("tuiDashTable", title = "Recent activity", theme = th,
          children = @[uiTable("tuiTableA",
            @[TableColSpec(title: "Name", width: 140.0'f32, align: taLeft),
              TableColSpec(title: "Role", width: 100.0'f32, align: taLeft),
              TableColSpec(title: "State", width: 90.0'f32, align: taLeft)],
            @[@["Ada Lovelace", "Admin", "Active"], @["Linus Torvalds", "Editor", "Away"],
              @["Grace Hopper", "Viewer", "Active"], @["Alan Turing", "Admin", "Active"]],
            theme = th)])),
        expanded(child = uiCard("tuiDashChart", title = "Traffic (7 days)", theme = th,
          children = @[uiBarChart("tuiDashBars", @[3.0'f32, 7.0'f32, 5.0'f32, 9.0'f32, 4.0'f32, 8.0'f32, 6.0'f32], theme = th),
                       uiSparkline("tuiDashSpark", @[2.0'f32, 4.0'f32, 3.0'f32, 7.0'f32, 6.0'f32, 9.0'f32], theme = th)]))
      ], theme = th)
    ])
  of 1'i32:
    uiVStack(gap = kspSm, theme = th, children = @[
      uiBanner("tuiFormBanner", "Profile form — editable in the live TUI runtime", ktnPrimary, theme = th),
      uiCard("tuiFormCard", title = "Profile", theme = th, children = @[
        uiHStack(@[
          expanded(child = uiTextField("Name", placeholder = "Ada Lovelace", theme = th)),
          expanded(child = uiSelect("Role", @["Admin", "Editor", "Viewer"], 0'i32, theme = th))
        ], theme = th),
        uiTextField("Email", placeholder = "ada@example.com", theme = th),
        uiHStack(@[
          uiSwitch("Active", true, theme = th),
          uiSwitch("Notifications", false, theme = th),
          uiCheckbox("Strict mode", checked = true, theme = th)
        ], theme = th),
        uiSlider("Density", 0.62'f32, theme = th),
        uiHStack(@[
          uiButton("Save", variant = bvPrimary, theme = th),
          uiButton("Cancel", variant = bvGhost, theme = th),
          uiButton("Delete", variant = bvDanger, theme = th)
        ], theme = th)
      ])
    ])
  else:
    uiVStack(gap = kspSm, theme = th, children = @[
      uiHStack(@[
        expanded(child = uiStatCard("tuiS4", "Revenue", "$48k", "+8%", theme = th)),
        expanded(child = uiStatCard("tuiS5", "Health", "72%", "normal", theme = th))
      ], theme = th),
      uiHStack(@[
        expanded(child = uiCard("tuiDataChart", title = "Weekly activity", theme = th,
          children = @[uiBarChart("tuiBarsBig", @[4.0'f32, 8.0'f32, 5.0'f32, 9.0'f32, 6.0'f32, 7.0'f32], theme = th),
                       uiSparkline("tuiSparkBig", @[1.0'f32, 3.0'f32, 2.0'f32, 6.0'f32, 4.0'f32, 8.0'f32], theme = th)])),
        expanded(child = uiCard("tuiDataGauge", title = "Health", theme = th,
          children = @[uiGauge("tuiGauge", 0.72'f32, label = "72%", theme = th)]))
      ], theme = th),
      uiCard("tuiDataTable", title = "Sessions", theme = th, children = @[
        uiTable("tuiTableB",
          @[TableColSpec(title: "User", width: 140.0'f32, align: taLeft),
            TableColSpec(title: "Status", width: 100.0'f32, align: taLeft)],
          @[@["Ada", "Active"], @["Linus", "Away"], @["Grace", "Active"]], theme = th)
      ])
    ])

proc tuiPreviewTitle*(page: int32): string =
  case ((page mod TuiPageCount) + TuiPageCount) mod TuiPageCount
  of 0'i32: "Dashboard"
  of 1'i32: "Forms & Controls"
  else: "Data & Charts"

proc buildTuiPreview*(page: int32; th: ThemeData; measure: TextMeasurer):
    tuple[lines: seq[string], stats: string, title: string] {.raises.} =
  ## Renders one sample tree through the kit -> DrawCmd -> TUI cell pipeline.
  result = (lines: @[], stats: "", title: "")
  let sample = tuiSampleTree(page, th)
  var ret = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(sample, float32(TuiPreviewW), float32(TuiPreviewH),
                     ret, nodes, input, evs, measure, theme = th,
                     layoutRects = addr rects)
  var scr = ScreenIR(title: "tuiPreview", refW1: float32(TuiPreviewW),
                     refH1: float32(TuiPreviewH), backgroundColor: th.bgApp, nodes: nodes)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(scr, input, initTable[string, seq[string]](),
                     initAnimator(scr, @[]), initOverlays(scr), measure, cmds,
                     float32(TuiPreviewW), float32(TuiPreviewH))
  let buf = renderCmdsToTuiBuffer(cmds, TuiPreviewCols, TuiPreviewRows, th.bgApp)
  result.lines = tuiBufferLines(buf)
  result.title = tuiPreviewTitle(page)
  let ansiTrue = renderTuiBufferAnsiMode(buf, tcmTruecolor).len
  let ansi256 = renderTuiBufferAnsiMode(buf, tcm256).len
  let ansi16 = renderTuiBufferAnsiMode(buf, tcm16).len
  var diffState = TuiDiffState()
  discard renderTuiBufferDiff(diffState, buf, tcmTruecolor)
  let idleDiff = renderTuiBufferDiff(diffState, buf, tcmTruecolor).len
  result.stats = $TuiPreviewCols & "x" & $TuiPreviewRows & " cells · ANSI truecolor " &
    $ansiTrue & " B · 256c " & $ansi256 & " B · 16c " & $ansi16 &
    " B · idle diff " & $idleDiff & " B"
