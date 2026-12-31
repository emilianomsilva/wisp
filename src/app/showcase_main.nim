import std/syncio
## Phase 9 Interactive Visual Showcase Native App (-nim).
## Layer 4 (app): wires SDL2 HiDPI window (reference SDL2 path), OpenGL 3.3 Core, fallback Arabic/Mono glyphs, and Phase 9 core.

import std/[monotimes, os]
import contracts/events
import core/[animator, draw_builder, flex_solver, overlay]
import backends/[font_stb, platform_sdl, render_gl]
import ./[bootstrap, runtime_metrics, runtime_state, showcase_state]

const
  ShowcaseIr = slurp("../../build/showcase_phase9.ssir.json")
  LocaleEn = slurp("../../locales/en-US.json")
  LocalePt = slurp("../../locales/pt-BR.json")
  LocaleAr = slurp("../../locales/ar-SA.json")

proc registerOptionalSystemFallbacks(font: FontEngine) =
  const Paths = [
    "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
  ]
  for p in Paths:
    if fileExists(p):
      try: font.registerFallbackFontBytes(readFile(p))
      except ErrorCode: discard

proc runShowcase() {.raises.} =
  let boot = initAppBootstrap()
  discard trimRuntimeMemory()
  let font = boot.font
  font.registerOptionalSystemFallbacks()
  let measure = boot.measure
  var app = initShowcaseApp(ShowcaseIr, LocaleEn, LocalePt, LocaleAr)
  app.animator.reducedMotion = boot.appearance.reducedMotion
  registerAppIcons(app.screen)
  let st = initAppState("wisp-showcase-p9")
  let win = stateWindowSize(st, int32(app.screen.refW1), int32(app.screen.refH1),
                            int32(app.screen.minWindowW), int32(app.screen.minWindowH))
  restoreShowcaseState(app, st)
  resolveHybridLayout(app.screen, float32(win.w), float32(win.h))

  let plat = initPlatformWindow(
    title = app.currentWindowTitle(),
    width = win.w,
    height = win.h,
    minW = int32(app.screen.minWindowW),
    minH = int32(app.screen.minWindowH),
    hidden = false
  )
  defer: plat.destroy()

  let renderer = initGlRenderer(cast[proc (name: cstring): pointer {.cdecl.}](sdlGlGetProcAddress), font)
  renderer.registerImages(app.screen.images)
  defer: renderer.destroy()
  discard trimRuntimeMemory()

  let clipboard = makeClipboardOps()
  var keyEv = TextInputEvent()
  var dt = 0.0'f32
  var hadInput = false
  var prevW = 0'i32
  var prevH = 0'i32
  var needsRedraw = true
  var lastSaveNs = getMonoTime().ticks

  while true:
    maybeAutosaveState(st, lastSaveNs)
    let sizes = plat.getSizes()
    if sizes.logicalW != prevW or sizes.logicalH != prevH:
      prevW = sizes.logicalW; prevH = sizes.logicalH
      discard stateTrackWindow(st, sizes.logicalW, sizes.logicalH)
      resolveHybridLayout(app.screen, float32(sizes.logicalW), float32(sizes.logicalH))
      needsRedraw = true

    if needsRedraw:
      buildFrameDrawCmds(app.screen, app.input, app.listRows, app.animator, app.overlays,
                         measure, app.cmds, float32(sizes.logicalW), float32(sizes.logicalH))
      renderer.renderFrame(sizes.logicalW, sizes.logicalH, sizes.drawableW, sizes.drawableH,
                           app.screen.backgroundColor, app.cmds)
      plat.swapBuffers()
      needsRedraw = false

    let timeoutMs =
      if hasActiveAnimations(app.animator): 16'i32
      elif hasPendingTooltip(app.screen, app.overlays): 50'i32
      elif app.input.focusedId.len > 0: 100'i32
      else: 500'i32
    if not plat.pollEvents(timeoutMs, app.input, keyEv, dt, hadInput):
      break

    let step = stepShowcaseFrame(app, keyEv, clipboard, measure, dt, float32(sizes.logicalW))
    if hadInput or step.needsRedraw or step.localeChanged:
      persistShowcaseState(app, st)
    if step.localeChanged:
      plat.setWindowTitle(app.currentWindowTitle())
    plat.syncCursor(app.input.hoveredId, app.screen.nodes)
    plat.syncIme(app.input.focusedId, app.screen.nodes)
    if hadInput or step.needsRedraw:
      needsRedraw = true
  let fin = plat.getSizes()
  discard stateTrackWindow(st, fin.logicalW, fin.logicalH)
  persistShowcaseState(app, st)
  saveState(st)

when isMainModule:
  try:
    runShowcase()
  except ErrorCode:
    quit(1)
