## Golden/regression check for the kit: renders a token-driven sample twice
## on the deterministic CPU backend and asserts byte-identical non-empty output.
import std/[assertions, syncio, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style]
import core/[animator, draw_builder, overlay]
import backends/[font_stb, render_software]
import widgets/widgets
import app/bootstrap

proc sample(th: ThemeData): Widget =
  useKitTheme(th)
  uiPage(id = "gPage", title = "Golden", theme = th, content = uiVStack(@[
    uiHStack(@[
      expanded(child = uiStatCard("gS1", "Users", "12,480")),
      expanded(child = uiStatCard("gS2", "Uptime", "99.98%"))
    ]),
    uiCard("gCard", title = "Actions", children = @[
      uiHStack(@[
        uiButton("Primary", id = "gPrimary", variant = bvPrimary),
        uiButton("Ghost", id = "gGhost", variant = bvGhost),
        uiSpinner("gSpin")
      ]),
      uiBarChart("gBars", @[3.0'f32, 9.0'f32, 4.0'f32, 12.0'f32]),
      uiTextField("Name", placeholder = "Ada")
    ])
  ], theme = th))

proc renderOnce(th: ThemeData; font: FontEngine; measure: TextMeasurer): seq[uint8] {.raises.} =
  let w = 720'i32
  let h = 520'i32
  var tree = sample(th)
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, float32(w), float32(h), retained, nodes, input, evs,
                     measure, theme = th, layoutRects = addr rects)
  var screen = ScreenIR(title: "golden", refW1: float32(w), refH1: float32(h),
                        backgroundColor: th.bgApp, nodes: nodes)
  var overlays = initOverlays(screen, th.tooltipDelay, th.tooltipDismiss)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](),
                     animator, overlays, measure, cmds, float32(w), float32(h))
  let surf = renderToRgba(w, h, th.bgApp, cmds, font)
  result = surf.rgba

proc main() {.raises.} =
  let boot = initAppBootstrap()
  let th = defaultDarkTheme()
  let a = renderOnce(th, boot.font, boot.measure)
  let b = renderOnce(th, boot.font, boot.measure)
  doAssert a.len == b.len and a.len > 0
  for i in 0 ..< a.len:
    doAssert a[i] == b[i], "kit render must be deterministic at byte " & $i
  var distinctPixels = 0
  let bg = th.bgApp
  var i = 0
  while i + 3 < a.len:
    if a[i] != bg.r or a[i + 1] != bg.g or a[i + 2] != bg.b: inc distinctPixels
    i += 4
  doAssert distinctPixels > 5000, "kit sample should render visible pixels: " & $distinctPixels
  echo "test_ui_kit_golden passed (", a.len, " bytes, ", distinctPixels, " non-bg pixels)."

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
