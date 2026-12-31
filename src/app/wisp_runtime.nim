## Reusable kit app runtime: owns native window, renderer, font bootstrap,
## event loop, reconciliation, overlays, animation pacing and cleanup.
## Apps only supply a theme provider and a `build(rt, theme)` tree closure.
## Universal showcase-grade defaults for every app: automatic state/window
## persistence, cached `runtimeTheme` with WISP_THEME/WISP_THEME_FILE live
## reload, document preview hosts, embedded PTY terminal hosts, native OS
## popup surfaces (select/popover/tooltip), native window controls
## (`rtWindowControls`), hover-only damage repaint, idle CPU skip + heap
## reclaim, startup memory trim, desktop icon/dock integration and compact
## window-control tokens (all shared across kit apps).
## Layer 4 (app): wires contracts, core, widgets, backends.

import std/[math, monotimes, os, syncio, strutils, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style, terminal_types]
import core/[animator, draw_builder, frame_step, gesture_recognizers, overlay]
import backends/[platform_native, platform_tui, render_backend, render_tui]
import widgets/widgets
import ./[bootstrap, native_popup_host, runtime_metrics, runtime_state, wisp_tui_runtime]
when not defined(wispTiny):
  import wisp_lucide_icons

type
  RuntimeStats* = object
    frames*, rebuilds*, presents*, drawCmds*: int64
  WispRuntime* = ref object
    quit*: bool
    width*: float32
    height*: float32
    isMaximized*: bool
    wantMinimize*: bool
    wantMaximizeToggle*: bool
    stats*: RuntimeStats
    state*: AppState

const ThemeFileEnv = "WISP_THEME_FILE"

proc rtMinimize*(rt: WispRuntime) =
  ## Queues a native minimize request handled by runWispApp's loop.
  if rt != nil: rt.wantMinimize = true

proc rtToggleMaximize*(rt: WispRuntime) =
  ## Queues a maximize/restore toggle handled by runWispApp's loop.
  if rt != nil: rt.wantMaximizeToggle = true

proc rtClose*(rt: WispRuntime) =
  ## Requests app exit (state is saved at loop end).
  if rt != nil: rt.quit = true

proc rtWindowControls*(rt: WispRuntime; theme: ThemeData): Widget =
  ## Ready-to-use compact caption cluster for any app's custom top bar.
  uiWindowControls(isMaximized = rt != nil and rt.isMaximized, theme = theme,
    onMin = proc () {.closure.} = rtMinimize(rt),
    onMax = proc () {.closure.} = rtToggleMaximize(rt),
    onClose = proc () {.closure.} = rtClose(rt))

proc envThemeName*(): string =
  ## Optional WISP_THEME preset id (e.g. "catppuccin-mocha", "nord").
  getEnv("WISP_THEME").strip()

proc themeFromName*(id: string; light = false): ThemeData =
  themeByName(id, light)

proc readThemeOverride*(fallbackJson: string): string {.raises.} =
  ## Reads WISP_THEME_FILE when set and present; compile-time JSON otherwise.
  let p = getEnv(ThemeFileEnv).strip()
  if p.len > 0 and fileExists(p):
    return readFile(p)
  fallbackJson

var gRtThemeCacheValid {.threadvar.}: bool
var gRtThemeCacheEnv {.threadvar.}: string
var gRtThemeCacheJson {.threadvar.}: string
var gRtThemeCacheLight {.threadvar.}: bool
var gRtThemeCacheMtime {.threadvar.}: int64
var gRtThemeCacheDisk {.threadvar.}: string
var gRtThemeCacheTheme {.threadvar.}: ThemeData

proc runtimeTheme*(fallbackJson = ""; light = false): ThemeData =
  ## Shared cached theme resolver with WISP_THEME pack / WISP_THEME_FILE live
  ## override support. Any kit app can call this in its themeProvider to get
  ## showcase-level parse caching and hot reload with near-zero cost.
  let envName = envThemeName()
  var fileMtime = 0'i64
  if envName.len == 0:
    try: fileMtime = themeOverrideMtime()
    except ErrorCode: fileMtime = 0'i64
  let diskJson = if envName.len == 0 and fileMtime != 0'i64:
                   try: readThemeOverride("") except ErrorCode: ""
                 else: ""
  if not gRtThemeCacheValid or gRtThemeCacheEnv != envName or
     gRtThemeCacheJson != fallbackJson or gRtThemeCacheLight != light or
     gRtThemeCacheMtime != fileMtime or gRtThemeCacheDisk != diskJson:
    if envName.len > 0:
      result = themeByName(envName, light)
    else:
      let base = if light: defaultLightTheme() else: defaultDarkTheme()
      let js = if diskJson.len > 0: diskJson else: fallbackJson
      if js.len > 0 and js != "{}":
        try:
          result = parseThemeFromJson(js, base, useLightKey = light)
        except ErrorCode:
          result = base
      else:
        result = base
    gRtThemeCacheValid = true
    gRtThemeCacheEnv = envName
    gRtThemeCacheJson = fallbackJson
    gRtThemeCacheLight = light
    gRtThemeCacheMtime = fileMtime
    gRtThemeCacheDisk = diskJson
    gRtThemeCacheTheme = result
  result = gRtThemeCacheTheme

proc themeOverrideMtime*(): int64 {.raises.} =
  let p = getEnv(ThemeFileEnv).strip()
  if p.len > 0 and fileExists(p): getLastModificationTime(p) else: 0'i64

proc approxRunes(s: string): int {.inline.} =
  var n = 0
  for ch in s:
    if (uint8(ch) and 0xC0'u8) != 0x80'u8: inc n
  n

proc tuiMeasureFb(text: string; fontSize: float32; fontWeight: int32;
                  mono: bool = false): float32 {.closure, gcsafe, raises: [].} =
  discard fontWeight
  float32(approxRunes(text)) * fontSize * (if mono: 0.6'f32 else: 0.55'f32)

proc runTuiFallback*(rt: WispRuntime;
                     themeProvider: proc (): ThemeData {.closure.};
                     build: proc (rt: WispRuntime; th: ThemeData): Widget {.closure.}) {.raises.} =
  ## Automatic CPU/no-GPU fallback: run the same widget tree in the terminal.
  let plat = initTuiPlatform()
  defer: plat.destroy()
  let clip = ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} = "",
    setText: proc (text: string) {.closure, gcsafe, raises: [].} = discard text)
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
  var prevW = -1'i32; var prevH = -1'i32
  var needsRebuild = true; var needsPresent = true
  let colorMode = detectTuiColorMode()
  var diffState = TuiDiffState()
  var tree = Widget(visible: false)
  let theTheme = themeProvider()
  useKitTheme(theTheme)
  while not rt.quit and not plat.quitRequested:
    let sz = plat.getSizes()
    rt.width = float32(sz.logicalW); rt.height = float32(sz.logicalH)
    if sz.logicalW != prevW or sz.logicalH != prevH:
      prevW = sz.logicalW; prevH = sz.logicalH
      needsRebuild = true; needsPresent = true
    if needsRebuild:
      tree = build(rt, theTheme)
      rebuildWidgetClosures(tree, router)
      events.setLen(0); layoutRects.clear()
      reconcileAndLayout(tree, float32(sz.logicalW), float32(sz.logicalH),
                         retained, nodes, input, events, tuiMeasureFb,
                         theme = theTheme, layoutRects = addr layoutRects)
      screen.nodes = nodes
      docHosts = collectDocumentHosts(screen.nodes, retained, tuiMeasureFb, screen.direction)
      screen.backgroundColor = theTheme.bgApp
      overlays = initOverlays(screen, theTheme.tooltipDelay, theTheme.tooltipDismiss)
      needsRebuild = false; needsPresent = true
    if needsPresent:
      buildFrameDrawCmds(screen, input, initTable[string, seq[string]](),
                         animator, overlays, tuiMeasureFb, cmds,
                         float32(sz.logicalW), float32(sz.logicalH),
                         docHosts = docHosts)
      let buf = renderCmdsToTuiBuffer(cmds, plat.cols, plat.rows, theTheme.bgApp)
      let frame = renderTuiBufferDiff(diffState, buf, colorMode)
      plat.present(frame)
      inc rt.stats.presents
      inc rt.stats.drawCmds, int64(cmds.len)
      needsPresent = false
    if not plat.pollEvents(100'i32, input, keyEv, dt, hadInput): break
    events.setLen(0)
    discard stepCoreFrameWithOverlays(screen, overlays, animator, input, keyEv,
                                      clip, dt, tuiMeasureFb, float32(sz.logicalH), events)
    docHosts = stepDocumentWidgets(nodes, retained, input, events, tuiMeasureFb,
                                   screen.direction, keyEv)
    applyRetainedWidgetEvents(nodes, retained, events)
    syncRetainedState(nodes, retained, input.hoveredId, dt)
    stepAnimations(animator, screen, input, overlays.openIds, dt)
    discard dispatchEvents(router, events)
    discard dispatchGestures(tree, layoutRects, tracker, input, dt, router, events)
    if hadInput or events.len > 0: needsRebuild = true; needsPresent = true

proc runWispApp*(title: string; width, height, minW, minH: int32;
                 themeProvider: proc (): ThemeData {.closure.};
                 build: proc (rt: WispRuntime; th: ThemeData): Widget {.closure.};
                 stateId = ""; appState: nil AppState = nil) {.raises.} =
  ## Generic kit app loop. `build` is re-run whenever input arrives or the
  ## window resizes; button closures dispatched by the router mutate app
  ## state captured by the closure, and the next frame reflects it. Window
  ## size and `rt.state` settings persist automatically (see runtime_state).
  let tRunStart = getMonoTime().ticks
  let autoBench = getEnv("WISP_AUTOBENCH").len > 0
  let boot = initAppBootstrap()
  discard trimRuntimeMemory()
  let tBoot = getMonoTime().ticks
  let font = boot.font
  let measure = boot.measure
  let metrics = boot.metrics
  when not defined(wispTiny):
    initLucideIcons()
  let resolvedState = if appState != nil: appState
                      else: initAppState(if stateId.len > 0: stateId else: title)
  let initW = int32(clamp(resolvedState.stateGetInt("window.width", int64(width)),
                          int64(max(1'i32, minW)), 7680'i64))
  let initH = int32(clamp(resolvedState.stateGetInt("window.height", int64(height)),
                          int64(max(1'i32, minH)), 4320'i64))
  var rt = WispRuntime(quit: false, stats: RuntimeStats(), state: resolvedState)
  let wantBackend = selectGpuBackend()
  var plat: NativePlatform
  let tPlatStart = getMonoTime().ticks
  try:
    plat = initNativePlatform(title = title, width = initW, height = initH,
                              minW = minW, minH = minH, hidden = false,
                              software = wantBackend == gbSoftware)
  except ErrorCode:
    ## No GPU/GL context available: automatic CPU fallback to the TUI runtime.
    runTuiFallback(rt, themeProvider, build)
    saveState(resolvedState)
    return
  let tPlatEnd = getMonoTime().ticks
  defer: plat.destroy()
  discard trimRuntimeMemory()
  var rb: RenderBackend
  let tRbStart = getMonoTime().ticks
  try:
    rb = initRenderBackend(plat, font, wantBackend)
  except ErrorCode:
    rb = initSoftwareRenderBackend(font)
  let tRbEnd = getMonoTime().ticks
  defer: rb.destroy()
  discard trimRuntimeMemory()
  var startup = StartupMetrics(
    bootMs: msBetween(tRunStart, tBoot),
    platformMs: msBetween(tPlatStart, tPlatEnd),
    rendererMs: msBetween(tRbStart, tRbEnd))
  var binBytes = 0'i64
  try: binBytes = binarySizeBytes()
  except ErrorCode: binBytes = 0'i64
  var benchStartNs = 0'i64
  var benchFrames = 0'i64
  let clip = plat.makeClipboardOps()
  var screen = ScreenIR(title: title, refW1: float32(initW), refH1: float32(initH))
  var retained = initRetainedStore()
  var router = initWidgetEventRouter()
  var tracker = initGestureTracker()
  var input = UiInputState()
  var events: seq[UiEvent] = @[]
  var nodes: seq[InteractiveNode] = @[]
  var docHosts = initTable[string, DocViewHost]()
  var termHosts: Table[string, TerminalHost] = initTable[string, TerminalHost]()
  var termOps = makeTerminalOps()
  var popupHost = NativePopupHost()
  defer: closeNativePopupHost(popupHost)
  var layoutRects = initTable[string, Rect]()
  var overlays = initOverlays(screen, 0.35'f32, 0.08'f32)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  var keyEv = TextInputEvent()
  var dt = 0.016'f32
  var hadInput = false
  var prevW = 0'i32
  var prevH = 0'i32
  var firstBuild = true
  var needsRebuild = true
  var needsPresent = true
  var prevHoverId = ""
  var firstFrameShown = false
  var lastStateSaveNs = getMonoTime().ticks
  var lastThemeMtime = themeOverrideMtime()
  var heapDirty = false
  var tree = Widget(visible: false)
  var theTheme = themeProvider()
  useKitTheme(theTheme)
  let emptyLists = initTable[string, seq[string]]()

  while not rt.quit:
    inc rt.stats.frames
    if autoBench and startup.totalMs > 0.0'f32:
      needsPresent = true
    let nowLoopNs = getMonoTime().ticks
    if resolvedState.dirty and nowLoopNs - lastStateSaveNs >= 500_000_000'i64:
      saveState(resolvedState)
      lastStateSaveNs = nowLoopNs
    let sz = plat.getSizes()
    rt.width = float32(sz.logicalW); rt.height = float32(sz.logicalH)
    if sz.logicalW != prevW or sz.logicalH != prevH:
      prevW = sz.logicalW; prevH = sz.logicalH
      resolvedState.stateSetInt("window.width", int64(sz.logicalW))
      resolvedState.stateSetInt("window.height", int64(sz.logicalH))
      needsRebuild = true; needsPresent = true
    let themeMt = themeOverrideMtime()
    if themeMt != lastThemeMtime:
      lastThemeMtime = themeMt
      needsRebuild = true
      needsPresent = true
    if needsRebuild:
      inc rt.stats.rebuilds
      termHosts.clear()
      theTheme = themeProvider()
      useKitTheme(theTheme)
      applyOsAppearance(theTheme, animator, boot.appearance)
      heapDirty = true
      tree = build(rt, theTheme)
      rebuildWidgetClosures(tree, router)
      events.setLen(0)
      layoutRects.clear()
      reconcileAndLayout(tree, float32(sz.logicalW), float32(sz.logicalH),
                         retained, nodes, input, events, measure,
                         theme = theTheme, layoutRects = addr layoutRects,
                         metrics = metrics)
      screen.nodes = nodes
      docHosts = collectDocumentHosts(screen.nodes, retained, measure, screen.direction)
      screen.backgroundColor = theTheme.bgApp
      screen.refW1 = float32(sz.logicalW); screen.refH1 = float32(sz.logicalH)
      overlays = initOverlays(screen, theTheme.tooltipDelay, theTheme.tooltipDismiss)
      if firstBuild:
        animator = initAnimator(screen, overlays.openIds)
        animator.reducedMotion = boot.appearance.reducedMotion
        firstBuild = false
      needsRebuild = false
      needsPresent = true
    if needsPresent:
      buildFrameDrawCmds(screen, input, emptyLists, animator, overlays,
                         measure, cmds, float32(sz.logicalW), float32(sz.logicalH),
                         docHosts = docHosts, termHosts = termHosts)
      ## Hover-only repaint uses a tight damage rect (previous + new hovered
      ## node bounds); structural rebuilds present the full window.
      var dirty = Rect(x: 0.0'f32, y: 0.0'f32, w: float32(sz.logicalW), h: float32(sz.logicalH))
      if not needsRebuild and input.hoveredId != prevHoverId:
        var found = false
        for n in screen.nodes:
          if n.id == input.hoveredId or n.id == prevHoverId:
            if n.rect.w > 0.0'f32 and n.rect.h > 0.0'f32:
              if not found:
                dirty = n.rect; found = true
              else:
                let x0 = min(dirty.x, n.rect.x); let y0 = min(dirty.y, n.rect.y)
                let x1 = max(dirty.x + dirty.w, n.rect.x + n.rect.w)
                let y1 = max(dirty.y + dirty.h, n.rect.y + n.rect.h)
                dirty = Rect(x: x0, y: y0, w: x1 - x0, h: y1 - y0)
        if not found:
          dirty.w = -1.0'f32; dirty.h = -1.0'f32
      prevHoverId = input.hoveredId
      rb.renderFrame(plat, sz.logicalW, sz.logicalH, sz.drawableW, sz.drawableH,
                     theTheme.bgApp, cmds, dirty = dirty)
      inc rt.stats.presents
      inc rt.stats.drawCmds, int64(cmds.len)
      if not firstFrameShown:
        firstFrameShown = true
        let nowT = getMonoTime().ticks
        startup.firstFrameMs = msBetween(tRbEnd, nowT)
        startup.totalMs = msBetween(tRunStart, nowT)
        if autoBench: benchStartNs = nowT
        discard trimRuntimeMemory()
      needsPresent = false
      if autoBench and firstFrameShown:
        inc benchFrames
        let elapsed = msBetween(benchStartNs, getMonoTime().ticks)
        if benchFrames >= 120'i64 or elapsed >= 2000.0'f32:
          let fps = if elapsed > 0.0'f32:
                      float32(benchFrames) * 1000.0'f32 / elapsed else: 0.0'f32
          let rssNow = currentRssKb()
          let peakNow = peakRssKb()
          let vramNow = rb.estimatedVramBytes()
          echo "=== wisp live benchmark ==="
          echo formatStartup(startup)
          echo "binary=", formatBytes(binBytes), " (", binBytes, " B)"
          echo "RAM current=", formatBytes(rssNow * 1024'i64), " (", rssNow,
               " KB) peak=", formatBytes(peakNow * 1024'i64)
          echo "VRAM estimated=", formatBytes(vramNow), " (", vramNow, " B)"
          echo "frames=", benchFrames, " elapsed_us=", int(elapsed * 1000.0'f32),
               " avg_fps=", int(fps), " rebuilds=", rt.stats.rebuilds,
               " presents=", rt.stats.presents, " drawCmds=", rt.stats.drawCmds
          break

    let active = hasActiveAnimations(animator) or input.focusedId.len > 0 or
                 termHosts.len > 0
    let timeoutMs = if autoBench: 1'i32 elif active: 16'i32 else: 100'i32
    if not plat.pollEvents(timeoutMs, input, keyEv, dt, hadInput):
      break
    let keyInput = keyEv.keyAction != kaNone or keyEv.textInput.len > 0 or
                   keyEv.composingText.len > 0
    if not (hadInput or keyInput or active):
      if heapDirty:
        if resolvedState.dirty: saveState(resolvedState)
        discard reclaimHeapMemory()
        heapDirty = false
      continue
    events.setLen(0)
    let stepped = stepCoreFrameWithOverlays(screen, overlays, animator, input,
      keyEv, clip, dt, measure, float32(sz.logicalH), events)
    docHosts = stepDocumentWidgets(nodes, retained, input, events, measure,
                                   screen.direction, keyEv)
    termHosts = stepTerminalWidgets(screen.nodes, retained, input, [keyEv],
                                    termOps, clip, dt, measure, events)
    if termHosts.len > 0: needsPresent = true
    applyRetainedWidgetEvents(nodes, retained, events)
    syncRetainedState(nodes, retained, input.hoveredId, dt)
    stepAnimations(animator, screen, input, overlays.openIds, dt)
    discard dispatchEvents(router, events)
    discard dispatchGestures(tree, layoutRects, tracker, input, dt, router, events)
    if rt.wantMinimize:
      rt.wantMinimize = false
      plat.minimizeWindow()
    if rt.wantMaximizeToggle:
      rt.wantMaximizeToggle = false
      rt.isMaximized = not rt.isMaximized
      plat.setWindowMaximized(rt.isMaximized)
      needsRebuild = true
    ## Optimization: pure pointer motion only repaints hover/cursor; it does
    ## not rebuild the widget tree unless a structural/input event occurred.
    let structuralInput = keyEv.keyAction != kaNone or keyEv.textInput.len > 0 or
                          input.mouseJustPressed or input.mouseJustReleased or
                          abs(input.wheelDeltaY) > 0.001'f32 or
                          abs(input.wheelDeltaX) > 0.001'f32
    if stepped.navHandled or stepped.formsChanged or stepped.viewportsChanged or
       stepped.consumedOverlay or events.len > 0 or structuralInput:
      needsRebuild = true
    if hasActiveAnimations(animator) or stepped.consumedOverlay or events.len > 0 or
       hadInput:
      needsPresent = true
    syncWidgetNativePopups(popupHost, plat, screen.nodes, overlays, rb, measure, theTheme)
    plat.syncCursor(input.hoveredId, screen.nodes)
    plat.syncIme(input.focusedId, screen.nodes)
  let finSz = plat.getSizes()
  resolvedState.stateSetInt("window.width", int64(finSz.logicalW))
  resolvedState.stateSetInt("window.height", int64(finSz.logicalH))
  saveState(resolvedState)
  if getEnv("WISP_STATS").len > 0:
    echo "[stats] frames=", rt.stats.frames, " rebuilds=", rt.stats.rebuilds,
         " presents=", rt.stats.presents, " drawCmds=", rt.stats.drawCmds
