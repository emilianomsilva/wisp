## TUI app runtime: runs kit widget trees in a terminal using the same
## contracts/core/widgets pipeline, ANSI cell renderer, diff frames and
## POSIX raw input with full key/mouse decoding.
## Layer 4 (app): wires core, widgets, backends.

import std/[monotimes, os, strutils, tables, unicode]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style]
import core/[animator, draw_builder, frame_step, gesture_recognizers, overlay]
import backends/[platform_tui, render_tui]
import widgets/widgets
import ./[runtime_metrics, runtime_state]

type
  WispTuiRuntime* = ref object
    quit*: bool
    cols*, rows*: int32
    width*, height*: float32
    colorMode*: TuiColorMode
    frames*, presents*, lastAnsiBytes*: int64

proc detectTuiColorMode*(): TuiColorMode =
  ## WISP_TUI_COLOR=truecolor|256|16 overrides; otherwise derive from env.
  let override = getEnv("WISP_TUI_COLOR").toLowerAscii()
  if override == "truecolor" or override == "24bit" or override == "rgb": return tcmTruecolor
  if override == "256" or override == "256color": return tcm256
  if override == "16" or override == "16color" or override == "ansi" or override == "basic":
    return tcm16
  if getEnv("NO_COLOR").len > 0:
    return tcmMono
  let colorterm = getEnv("COLORTERM").toLowerAscii()
  if colorterm.contains("truecolor") or colorterm.contains("24bit"):
    return tcmTruecolor
  let term = getEnv("TERM").toLowerAscii()
  if term == "linux" or term.startsWith("vt") or term == "dumb": return tcm16
  if term.contains("256") and not term.contains("direct"): return tcm256
  tcmTruecolor

proc tuiMeasure(text: string; fontSize: float32; fontWeight: int32;
                mono: bool = false): float32 {.closure, gcsafe, raises: [].} =
  discard fontWeight
  let cells = float32(text.runeLen)
  cells * fontSize * (if mono: 0.6'f32 else: 0.55'f32)

proc runWispTuiApp*(themeProvider: proc (): ThemeData {.closure.};
                    build: proc (rt: WispTuiRuntime; th: ThemeData): Widget {.closure.};
                    appState: nil AppState = nil) {.raises.} =
  let plat = initTuiPlatform()
  defer: plat.destroy()
  let clipboard = ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} = "",
    setText: proc (text: string) {.closure, gcsafe, raises: [].} = discard text)
  let colorMode = detectTuiColorMode()
  var rt = WispTuiRuntime(quit: false, cols: plat.cols, rows: plat.rows,
                          colorMode: colorMode, frames: 0'i64, presents: 0'i64,
                          lastAnsiBytes: 0'i64)
  var screen = ScreenIR(title: "wisp tui", refW1: float32(plat.cols * 8'i32),
                        refH1: float32(plat.rows * 16'i32))
  var retained = initRetainedStore()
  var router = initWidgetEventRouter()
  var tracker = initGestureTracker()
  var input = UiInputState()
  var events: seq[UiEvent] = @[]
  var nodes: seq[InteractiveNode] = @[]
  var docHosts = initTable[string, DocViewHost]()
  var layoutRects = initTable[string, Rect]()
  var overlays = initOverlays(screen, 0.35'f32, 0.08'f32)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  var keyEv = TextInputEvent()
  var dt = 0.016'f32
  var hadInput = false
  var prevW = -1'i32
  var prevH = -1'i32
  var needsRebuild = true
  var needsPresent = true
  var firstBuild = true
  var diffState = TuiDiffState()
  var tree = Widget(visible: false)
  var theTheme = themeProvider()
  let emptyLists = initTable[string, seq[string]]()
  var lastSaveNs = getMonoTime().ticks

  while not rt.quit and not plat.quitRequested:
    inc rt.frames
    maybeAutosaveState(appState, lastSaveNs)
    let sz = plat.getSizes()
    rt.cols = plat.cols; rt.rows = plat.rows
    rt.width = float32(sz.logicalW); rt.height = float32(sz.logicalH)
    if sz.logicalW != prevW or sz.logicalH != prevH:
      prevW = sz.logicalW; prevH = sz.logicalH
      needsRebuild = true; needsPresent = true
    theTheme = themeProvider()
    useKitTheme(theTheme)
    if needsRebuild:
      tree = build(rt, theTheme)
      rebuildWidgetClosures(tree, router)
      events.setLen(0)
      layoutRects.clear()
      reconcileAndLayout(tree, float32(sz.logicalW), float32(sz.logicalH),
                         retained, nodes, input, events, tuiMeasure,
                         theme = theTheme, layoutRects = addr layoutRects)
      screen.nodes = nodes
      docHosts = collectDocumentHosts(screen.nodes, retained, tuiMeasure, screen.direction)
      screen.backgroundColor = theTheme.bgApp
      screen.refW1 = float32(sz.logicalW); screen.refH1 = float32(sz.logicalH)
      overlays = initOverlays(screen, theTheme.tooltipDelay, theTheme.tooltipDismiss)
      if firstBuild:
        animator = initAnimator(screen, overlays.openIds)
        firstBuild = false
      needsRebuild = false
      needsPresent = true
    if needsPresent:
      buildFrameDrawCmds(screen, input, emptyLists, animator, overlays,
                         tuiMeasure, cmds, float32(sz.logicalW), float32(sz.logicalH),
                         docHosts = docHosts)
      let buf = renderCmdsToTuiBuffer(cmds, plat.cols, plat.rows, theTheme.bgApp)
      let frame = renderTuiBufferDiff(diffState, buf, colorMode)
      plat.present(frame)
      inc rt.presents
      rt.lastAnsiBytes = int64(frame.len)
      if rt.presents == 1'i64: discard trimRuntimeMemory()
      needsPresent = false

    let timeoutMs = if input.focusedId.len > 0: 16'i32 else: 100'i32
    if not plat.pollEvents(timeoutMs, input, keyEv, dt, hadInput):
      break
    events.setLen(0)
    let stepped = stepCoreFrameWithOverlays(screen, overlays, animator, input,
      keyEv, clipboard, dt, tuiMeasure, float32(sz.logicalH), events)
    docHosts = stepDocumentWidgets(nodes, retained, input, events, tuiMeasure,
                                   screen.direction, keyEv)
    applyRetainedWidgetEvents(nodes, retained, events)
    syncRetainedState(nodes, retained, input.hoveredId, dt)
    stepAnimations(animator, screen, input, overlays.openIds, dt)
    discard dispatchEvents(router, events)
    discard dispatchGestures(tree, layoutRects, tracker, input, dt, router, events)
    if stepped.navHandled or stepped.formsChanged or stepped.viewportsChanged or
       stepped.consumedOverlay or events.len > 0 or hadInput:
      needsRebuild = true; needsPresent = true
    if hasActiveAnimations(animator):
      needsPresent = true
  saveState(appState)
