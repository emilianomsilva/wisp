## Phase 12 Zero-SDL2 Multi-Window Native App: Meridian Quant & Telemetry Desk (-nim).
## Wires ReactiveStore, compiled CSS ClassDeltas, Split-Docking multi-window X11/GLX,
## FreeType crisp light auto-hinter, VirtualList Order Book, and Built-In F12 Inspector.

import std/[syncio, monotimes]
import contracts/[events]
import core/[split_dock]
import backends/[platform_native, render_gl]
import ./[bootstrap, desk_state, runtime_metrics, runtime_state]

const
  DeskIr = slurp("../../build/quant_desk_p12.ssir.json")

proc syncSecondaryWindowLifecycle(app: var DeskApp; plat: NativePlatform;
                                  detachedWin: var nil DetachedX11Window;
                                  prevDetW, prevDetH: var int32;
                                  detNeedsRedraw, primNeedsRedraw: var bool) {.raises.} =
  when defined(linux) or defined(bsd):
    let x11 = plat.x11
    if plat.useWayland or x11 == nil: return
    if app.wantDockDetach and detachedWin == nil:
      detachedWin = openDetachedWindow(x11, "Risk & Margin Window - Meridian Quant", 340'i32, 600'i32)
      prevDetW = 0'i32; prevDetH = 0'i32
      detNeedsRedraw = true
    elif not app.wantDockDetach and detachedWin != nil:
      let dwClose = detachedWin
      if dwClose != nil:
        closeDetachedWindow(dwClose)
        detachedWin = nil
      app.detachedInput = UiInputState()
      prevDetW = 0'i32; prevDetH = 0'i32
    let dw = detachedWin
    if dw != nil:
      let hadAuxEv = pumpDetachedInput(dw, app.detachedInput)
      if dw.closedByUser:
        closeDetachedWindow(dw)
        detachedWin = nil
        app.detachedInput = UiInputState()
        if app.dock.isPaneDetached("rightPane"):
          app.toggleDetachRisk()
        primNeedsRedraw = true
        return
      let detStepped = app.stepDetachedFrame()
      if hadAuxEv or detStepped:
        detNeedsRedraw = true
      if detStepped:
        primNeedsRedraw = true
      syncDetachedCursor(dw, app.detachedInput.hoveredId, app.detachedScreen.nodes)
      if not app.wantDockDetach:
        closeDetachedWindow(dw)
        detachedWin = nil
        app.detachedInput = UiInputState()
        primNeedsRedraw = true
  else:
    discard app; discard plat; discard detachedWin
    discard prevDetW; discard prevDetH; discard detNeedsRedraw; discard primNeedsRedraw

proc runQuantDesk() {.raises.} =
  let boot = initAppBootstrap()
  discard trimRuntimeMemory()
  let font = boot.font
  let measure = boot.measure
  var app = initDeskApp(DeskIr)
  registerAppIcons(app.screen)
  let st = initAppState("wisp-desk")
  let win = stateWindowSize(st, int32(app.screen.refW1), int32(app.screen.refH1),
                            900'i32, 440'i32)
  restoreDeskState(app, st)
  app.layoutDesk(float32(win.w), float32(win.h))

  let plat = initNativePlatform(
    title = app.screen.title,
    width = win.w, height = win.h,
    minW = 900'i32, minH = 440'i32, hidden = false
  )
  defer: plat.destroy()

  let renderer = initGlRenderer(cast[proc (name: cstring): pointer {.cdecl.}](nativeGlGetProcAddress), font)
  renderer.registerImages(app.screen.images)
  defer: renderer.destroy()
  discard trimRuntimeMemory()

  let clipboard = makeClipboardOps(plat)
  var keyEv = TextInputEvent()
  var dt = 0.0'f32
  var hadInput = false
  var prevW = 0'i32; var prevH = 0'i32
  var prevDetW = 0'i32; var prevDetH = 0'i32
  var needsRedraw = true
  var detNeedsRedraw = false
  var detachedWin: nil DetachedX11Window = nil
  var lastSaveNs = getMonoTime().ticks
  defer:
    let dwClose = detachedWin
    if dwClose != nil: closeDetachedWindow(dwClose)

  while true:
    maybeAutosaveState(st, lastSaveNs)
    let sizes = plat.getSizes()
    if sizes.logicalW != prevW or sizes.logicalH != prevH:
      prevW = sizes.logicalW; prevH = sizes.logicalH
      discard stateTrackWindow(st, sizes.logicalW, sizes.logicalH)
      app.layoutDesk(float32(sizes.logicalW), float32(sizes.logicalH))
      needsRedraw = true

    if needsRedraw:
      let t0 = getMonoTime()
      app.buildDeskDrawCmds(measure)
      renderer.renderFrame(sizes.logicalW, sizes.logicalH, sizes.drawableW, sizes.drawableH,
                           app.screen.backgroundColor, app.cmds)
      plat.swapBuffers()
      let ms = float32(getMonoTime().ticks - t0.ticks) / 1_000_000.0'f32
      app.inspector.frameTimeMs = ms
      if ms > 0.05'f32:
        app.inspector.fpsEstimate = min(240'i32, int32(1000.0'f32 / ms))
      needsRedraw = false

    if detachedWin != nil:
      let ds = getDetachedSizes(detachedWin)
      if ds.logicalW != prevDetW or ds.logicalH != prevDetH:
        prevDetW = ds.logicalW; prevDetH = ds.logicalH
        app.layoutDetached(float32(ds.logicalW), float32(ds.logicalH))
        detNeedsRedraw = true
      if detNeedsRedraw:
        if makeCurrentDetached(detachedWin):
          app.buildDetachedDrawCmds(measure)
          renderer.renderFrame(ds.logicalW, ds.logicalH, ds.drawableW, ds.drawableH,
                               app.detachedScreen.backgroundColor, app.detachedCmds)
          swapDetachedBuffers(detachedWin)
        discard makeCurrentPrimary(detachedWin)
        detNeedsRedraw = false

    let timeoutMs =
      if app.input.mouseDown or app.detachedInput.mouseDown: 8'i32 # 120 Hz active drag pacing
      elif app.input.focusedId.len > 0: 100'i32
      else: 500'i32
    if not plat.pollEvents(timeoutMs, app.input, keyEv, dt, hadInput):
      break

    if plat.popF12Pressed():
      app.toggleInspector()
      needsRedraw = true

    let stepped = stepDeskFrame(app, keyEv, clipboard, measure, dt)
    syncSecondaryWindowLifecycle(app, plat, detachedWin, prevDetW, prevDetH,
                                 detNeedsRedraw, needsRedraw)
    plat.syncCursor(app.input.hoveredId, app.screen.nodes)
    plat.syncIme(app.input.focusedId, app.screen.nodes)
    if hadInput or stepped:
      persistDeskState(app, st)
      needsRedraw = true
      if detachedWin != nil and stepped: detNeedsRedraw = true
  let fin = plat.getSizes()
  discard stateTrackWindow(st, fin.logicalW, fin.logicalH)
  persistDeskState(app, st)
  saveState(st)

when isMainModule:
  try:
    runQuantDesk()
  except ErrorCode:
    quit(1)
