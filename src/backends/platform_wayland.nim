## Pure-Nim Native Linux Wayland + xdg-shell + EGL 3.3 Core Platform (ZERO SDL2).
## Dynamically loads libwayland-client.so.0, libwayland-egl.so.1, libEGL.so.1, libxkbcommon.so.0.
## Layer 3 (backends): imports contracts/*, wayland_abi, and std/* ONLY.

import std/[dirs, math, os, paths, posix/posix, strutils, monotimes, syncio]
import contracts/events
import ./[gl_loader, platform_wayland_win, wayland_abi, wayland_clipboard,
  wayland_input, wayland_keyrepeat, wayland_load, wayland_text_input]

proc wlIfaceName(p: WlInterfacePtr): cstring =
  if p == nil: return cstring("")
  let n = p.name
  if n == nil: return cstring("")
  n

proc onOutputScale(data, o: pointer; factor: int32) {.cdecl.} =
  discard o
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  wp.outputScaleF = float32(factor)
  if not wp.envScaleSet and wp.fracScale120 == 0'u32 and factor > 0'i32:
    wp.dpiScale = float32(factor)
    applyWlScale(wp)

proc onFracPreferred(data, obj: pointer; scale: uint32) {.cdecl.} =
  discard obj
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  wp.fracScale120 = scale
  if wp.envDebugScale:
    echo "[sscale] preferred_scale=", scale, " (120ths)"
  if not wp.envScaleSet and scale > 0'u32:
    wp.dpiScale = float32(scale) / 120.0'f32
    applyWlScale(wp)

proc onOutputNoop(data, o: pointer) {.cdecl.} = discard data; discard o

proc onWmPing(data, base: pointer; ser: uint32) {.cdecl.} =
  let wp = cast[WaylandPlatform](data)
  var args = [wlArgU(ser)]
  discard wp.wlMarshal(base, XdgWmBasePong, nil, wp.libs.wl.wlProxyVersion(base), 0'u32, addr args[0])

proc onXdgSurfCfg(data, surf: pointer; ser: uint32) {.cdecl.} =
  let wp = cast[WaylandPlatform](data)
  var args = [wlArgU(ser)]
  discard wp.wlMarshal(surf, XdgSurfaceAckConfigure, nil, wp.libs.wl.wlProxyVersion(surf), 0'u32, addr args[0])
  wp.configured = true; wp.redrawn = true

proc onToplevelCfg(data, top: pointer; w, h: int32; states: ptr WlArrayObj) {.cdecl.} =
  discard top; discard states
  let wp = cast[WaylandPlatform](data)
  if w > 0'i32 and h > 0'i32 and (w != wp.winW or h != wp.winH):
    wp.winW = w; wp.winH = h
    let eglWin = wp.eglWin
    if eglWin != nil:
      wp.libs.egl.eglWinResize(eglWin, cint(physDim(wp, w)), cint(physDim(wp, h)), 0, 0)
    if wp.viewportObj != nil:
      setViewportDest(wp)
    wp.redrawn = true

proc onToplevelClose(data, top: pointer) {.cdecl.} =
  discard top
  cast[WaylandPlatform](data).closed = true

proc onRegGlobal(data, reg: pointer; name: uint32; iface: cstring; ver: uint32) {.cdecl.} =
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  let s = $iface
  if s == "wl_compositor":
    let v = min(ver, 4'u32)
    let ifaceC = wp.libs.wl.ifaceCompositor
    var args = [wlArgU(name), wlArgS(wlIfaceName(ifaceC)), wlArgU(v), wlArgP(nil)]
    wp.compositor = wp.wlMarshal(reg, WlRegistryBind, ifaceC, v, 0'u32, addr args[0])
  elif s == "xdg_wm_base":
    let v = min(ver, 3'u32)
    let ifaceX = wp.libs.xdg.ifaceXdgBase
    var args = [wlArgU(name), wlArgS(wlIfaceName(ifaceX)), wlArgU(v), wlArgP(nil)]
    let wm = wp.wlMarshal(reg, WlRegistryBind, ifaceX, v, 0'u32, addr args[0])
    wp.wmBase = wm
    if wm != nil: discard wp.libs.wl.wlAddListener(wm, addr wp.wmL, cast[pointer](wp))
  elif s == "wl_seat":
    let v = min(ver, 8'u32)
    let ifaceS = wp.libs.wl.ifaceSeat
    var args = [wlArgU(name), wlArgS(wlIfaceName(ifaceS)), wlArgU(v), wlArgP(nil)]
    let st = wp.wlMarshal(reg, WlRegistryBind, ifaceS, v, 0'u32, addr args[0])
    wp.seat = st
    if st != nil: discard wp.libs.wl.wlAddListener(st, addr wp.seatL, cast[pointer](wp))
  elif s == "wl_data_device_manager":
    wlBindDataManager(wp, name, ver)
  elif s == "wp_cursor_shape_manager_v1":
    wlBindCursorManager(wp, name, ver)
  elif s == "zwp_text_input_manager_v3":
    wlBindTextInputManager(wp, name, ver)
  elif s == "wl_output" and wp.outputObj == nil and wp.libs.wl.ifaceOutput != nil:
    let v = min(ver, 4'u32)
    let ifaceO = wp.libs.wl.ifaceOutput
    var args = [wlArgU(name), wlArgS(wlIfaceName(ifaceO)), wlArgU(v), wlArgP(nil)]
    let outObj = wp.wlMarshal(reg, WlRegistryBind, ifaceO, v, 0'u32, addr args[0])
    wp.outputObj = outObj
    if outObj != nil: discard wp.libs.wl.wlAddListener(outObj, addr wp.outL, cast[pointer](wp))
  elif s == "wp_fractional_scale_manager_v1" and wp.fracManager == nil:
    let v = min(ver, 1'u32)
    let ifaceF = wp.libs.frac.ifaceFracManager
    var args = [wlArgU(name), wlArgS(wlIfaceName(cast[WlInterfacePtr](addr wp.libs.frac.ifaceFracManagerObj))), wlArgU(v), wlArgP(nil)]
    wp.fracManager = wp.wlMarshal(reg, WlRegistryBind, ifaceF, v, 0'u32, addr args[0])
  elif s == "wp_viewporter" and wp.viewporter == nil:
    let v = min(ver, 1'u32)
    let ifaceV = wp.libs.frac.ifaceViewporter
    var args = [wlArgU(name), wlArgS(wlIfaceName(cast[WlInterfacePtr](addr wp.libs.frac.ifaceViewporterObj))), wlArgU(v), wlArgP(nil)]
    wp.viewporter = wp.wlMarshal(reg, WlRegistryBind, ifaceV, v, 0'u32, addr args[0])
  elif s == "zxdg_decoration_manager_v1" and wp.decorationMgr == nil:
    let v = min(ver, 1'u32)
    let ifaceD = wp.libs.frac.ifaceDecorationMgr
    var args = [wlArgU(name), wlArgS(wlIfaceName(cast[WlInterfacePtr](addr wp.libs.frac.ifaceDecorationMgrObj))), wlArgU(v), wlArgP(nil)]
    wp.decorationMgr = wp.wlMarshal(reg, WlRegistryBind, ifaceD, v, 0'u32, addr args[0])

proc onRegRemove(data, reg: pointer; name: uint32) {.cdecl.} = (discard data; discard reg; discard name)

proc destroy*(wp: WaylandPlatform)

proc preferPrimaryEglVendor() {.raises.} =
  ## GLVND loads every installed EGL vendor library on first use, which pulls
  ## in unused driver compilers/stacks (e.g. NVIDIA's when the primary GPU is
  ## Intel/AMD Mesa, or Mesa's LLVM when NVIDIA is primary). When the DRM
  ## boot GPU is non-NVIDIA, restrict EGL vendors to Mesa. Users can opt out
  ## with WISP_EGL_VENDORS=all or by setting __EGL_VENDOR_LIBRARY_FILENAMES.
  if getEnv("__EGL_VENDOR_LIBRARY_FILENAMES").len > 0: return
  let mode = getEnv("WISP_EGL_VENDORS").strip().toLowerAscii()
  if mode == "all" or mode == "1": return
  if getEnv("__NV_PRIME_RENDER_OFFLOAD").len > 0 or getEnv("DRI_PRIME").len > 0: return
  var primaryVendor = ""
  for i in 0 .. 15:
    let base = "/sys/class/drm/card" & $i
    let bv = base & "/device/boot_vga"
    if not fileExists(bv): continue
    try:
      if readFile(bv).strip() == "1":
        let vf = base & "/device/vendor"
        if fileExists(vf): primaryVendor = readFile(vf).strip().toLowerAscii()
        break
    except ErrorCode: discard
  if primaryVendor.len == 0 or primaryVendor == "0x10de": return
  var mesaFiles: seq[string] = @[]
  for dir in ["/etc/glvnd/egl_vendor.d", "/usr/local/share/glvnd/egl_vendor.d",
              "/usr/share/glvnd/egl_vendor.d"]:
    let dp = path(dir)
    if not dirExists(dp): continue
    try:
      for kind, p in walkDir(dp):
        if kind notin {pcFile, pcLinkToFile}: continue
        let pstr = $p
        if not pstr.toLowerAscii().endsWith(".json"): continue
        try:
          let content = readFile(pstr).toLowerAscii()
          if content.contains("\"library_path\"") and content.contains("mesa"):
            mesaFiles.add(pstr)
        except ErrorCode: discard
    except ErrorCode: discard
  if mesaFiles.len == 0: return
  var joined = ""
  for f in mesaFiles:
    if joined.len > 0: joined.add(":")
    joined.add(f)
  putEnv("__EGL_VENDOR_LIBRARY_FILENAMES", joined)

proc initWaylandPlatform*(title: string; width, height, minW, minH: int32;
                          hidden = false; clientDecorations = false): WaylandPlatform {.raises.} =
  preferPrimaryEglVendor()
  let libs = loadWaylandLibs()
  if libs == nil: raise IOError
  let dpy = libs.wl.wlConnect(nil)
  if dpy == nil:
    unloadWaylandLibs(libs)
    raise IOError
  var scale = 1.0'f32
  var envScaleSet = false
  for ek in ["WISP_SCALE", "GDK_SCALE", "QT_SCALE_FACTOR"]:
    let ev = getEnv(ek).strip()
    if ev.len > 0:
      try:
        scale = clamp(float32(parseFloat(ev)), 1.0'f32, 4.0'f32)
        envScaleSet = true
        break
      except ErrorCode: discard
  let wp = WaylandPlatform(libs: libs, dpy: dpy, winW: max(1'i32, width), winH: max(1'i32, height), dpiScale: scale,
    lastNs: getMonoTime().ticks, regL: WlRegistryListener(global: onRegGlobal, globalRemove: onRegRemove),
    wmL: XdgWmBaseListener(ping: onWmPing), surfL: XdgSurfaceListener(configure: onXdgSurfCfg),
    topL: XdgToplevelListener(configure: onToplevelCfg, close: onToplevelClose),
    seatL: WlSeatListener(capabilities: onSeatCaps, name: onSeatName),
    ptrL: WlPointerListener(enter: cast[pointer](onPtrEnter), leave: cast[pointer](onPtrLeave),
      motion: cast[pointer](onPtrMotion), button: cast[pointer](onPtrButton), axis: cast[pointer](onPtrAxis),
      frame: cast[pointer](onPtrFrame), axisSource: cast[pointer](onPtrAxisSrc),
      axisStop: cast[pointer](onPtrAxisStop), axisDiscrete: cast[pointer](onPtrAxisDisc),
      axisValue120: cast[pointer](onPtrAxisValue120), axisRelativeDirection: cast[pointer](onPtrAxisStop)),
    touchL: WlTouchListener(down: cast[pointer](onTouchDown), up: cast[pointer](onTouchUp),
      motion: cast[pointer](onTouchMotion), frame: cast[pointer](onTouchFrame),
      cancel: cast[pointer](onTouchCancel), shape: cast[pointer](onTouchShape),
      orientation: cast[pointer](onTouchOrientation)),
    kbdL: WlKeyboardListener(keymap: onKbdKeymap, enter: onKbdEnter, leave: onKbdLeave, key: onKbdKey,
      modifiers: onKbdMods, repeatInfo: onKbdRepeat),
    envScaleSet: envScaleSet, outputScaleF: 1.0'f32,
    envDebugScale: getEnv("WISP_DEBUG_SCALE").len > 0,
    outL: WlOutputListener(geometry: cast[pointer](onOutputNoop), mode: cast[pointer](onOutputNoop),
      done: cast[pointer](onOutputNoop), scale: cast[pointer](onOutputScale),
      name: cast[pointer](onOutputNoop), description: cast[pointer](onOutputNoop)),
    fracL: WpFractionalScaleListener(preferredScale: onFracPreferred))
  var regArgs = [wlArgP(nil)]
  let reg = wp.wlMarshal(dpy, 1'u32, libs.wl.ifaceRegistry, 1'u32, 0'u32, addr regArgs[0])
  wp.reg = reg
  if reg != nil:
    discard libs.wl.wlAddListener(reg, addr wp.regL, cast[pointer](wp))
  discard libs.wl.wlRoundtrip(dpy)
  let compositor = wp.compositor
  let wmBase = wp.wmBase
  if compositor == nil or wmBase == nil:
    wp.destroy()
    raise IOError
  var surfArgs = [wlArgP(nil)]
  let wlSurf = wp.wlMarshal(compositor, WlCompositorCreateSurface, libs.wl.ifaceSurface, libs.wl.wlProxyVersion(compositor), 0'u32, addr surfArgs[0])
  wp.wlSurf = wlSurf
  if wlSurf == nil:
    wp.destroy(); raise IOError
  let fracMgr = wp.fracManager
  if fracMgr != nil:
    var fa = [wlArgP(nil), wlArgP(wlSurf)]
    let fracScaleObj = wp.wlMarshal(fracMgr, WpFractionalScaleManagerGetScale,
                                   libs.frac.ifaceFracScale,
                                   libs.wl.wlProxyVersion(fracMgr), 0'u32, addr fa[0])
    wp.fracScaleObj = fracScaleObj
    if fracScaleObj != nil:
      discard libs.wl.wlAddListener(fracScaleObj, addr wp.fracL, cast[pointer](wp))
  let viewporter = wp.viewporter
  if viewporter != nil:
    var va = [wlArgP(nil), wlArgP(wlSurf)]
    let viewportObj = wp.wlMarshal(viewporter, WpViewporterGetViewport,
                                  libs.frac.ifaceViewport,
                                  libs.wl.wlProxyVersion(viewporter), 0'u32, addr va[0])
    wp.viewportObj = viewportObj
    if viewportObj != nil:
      setViewportDest(wp)
  if wp.viewportObj == nil:
    let intS = max(1'i32, int32(round(scale)))
    if intS > 1'i32 and libs.wl.wlProxyVersion(wlSurf) >= 3'u32:
      var scArgs = [wlArgI(intS)]
      discard wp.wlMarshal(wlSurf, WlSurfaceSetBufferScale, nil, 3'u32, 0'u32, addr scArgs[0])
  var xArgs = [wlArgP(nil), wlArgP(wlSurf)]
  let xdgSurf = wp.wlMarshal(wmBase, XdgWmBaseGetXdgSurface, libs.xdg.ifaceXdgSurface, libs.wl.wlProxyVersion(wmBase), 0'u32, addr xArgs[0])
  wp.xdgSurf = xdgSurf
  if xdgSurf == nil:
    wp.destroy(); raise IOError
  discard libs.wl.wlAddListener(xdgSurf, addr wp.surfL, cast[pointer](wp))
  var topArgs = [wlArgP(nil)]
  let xdgTop = wp.wlMarshal(xdgSurf, XdgSurfaceGetToplevel, libs.xdg.ifaceXdgToplevel, libs.wl.wlProxyVersion(xdgSurf), 0'u32, addr topArgs[0])
  wp.xdgTop = xdgTop
  if xdgTop == nil:
    wp.destroy(); raise IOError
  discard libs.wl.wlAddListener(xdgTop, addr wp.topL, cast[pointer](wp))
  let envAppId = getEnv("WISP_APP_ID").strip()
  setWindowAppIdWl(wp, if envAppId.len > 0: envAppId else: "wisp")
  var titleVar = title
  var tArg = [wlArgS(toCString(titleVar))]
  discard wp.wlMarshal(xdgTop, XdgToplevelSetTitle, nil, libs.wl.wlProxyVersion(xdgTop), 0'u32, addr tArg[0])
  var mArgs = [wlArgI(minW), wlArgI(minH)]
  discard wp.wlMarshal(xdgTop, XdgToplevelSetMinSize, nil, libs.wl.wlProxyVersion(xdgTop), 0'u32, addr mArgs[0])
  ## Default to server-side decorations (OS/compositor titlebar with min/max/close)
  ## unless the app explicitly opts into client-side decorations.
  let decMgr = wp.decorationMgr
  if decMgr != nil:
    var da = [wlArgP(nil), wlArgP(xdgTop)]
    let decorationObj = wp.wlMarshal(decMgr, ZxdgDecorationManagerGetDecoration,
                                    libs.frac.ifaceDecor,
                                    libs.wl.wlProxyVersion(decMgr), 0'u32, addr da[0])
    wp.decorationObj = decorationObj
    if decorationObj != nil:
      let decMode = if clientDecorations: 1'u32 else: 2'u32 ## 1 = CLIENT, 2 = SERVER
      var ma = [wlArgU(decMode)]
      discard wp.wlMarshal(decorationObj, ZxdgDecorationSetMode, nil,
                           libs.wl.wlProxyVersion(decorationObj), 0'u32, addr ma[0])
  discard wp.wlMarshal(wlSurf, WlSurfaceCommit, nil, libs.wl.wlProxyVersion(wlSurf), 0'u32, nil)
  discard libs.wl.wlRoundtrip(dpy)
  wp.eglWin = libs.egl.eglWinCreate(wlSurf, cint(physDim(wp, wp.winW)), cint(physDim(wp, wp.winH)))
  let eglWin = wp.eglWin
  wp.eglDpy = libs.egl.eglGetDisplay(dpy)
  let eglDpy = wp.eglDpy
  var maj, minV: cint = 0
  if eglWin == nil or eglDpy == nil:
    wp.destroy(); raise IOError
  if libs.egl.eglInit(eglDpy, addr maj, addr minV) == 0:
    wp.destroy(); raise IOError
  discard libs.egl.eglBindApi(EglOpenglApi)
  ## MSAA first (crisp vector/text edges on the default framebuffer),
  ## falling back to a plain config when the driver offers no multisample.
  var cfg: pointer = cast[pointer](nil)
  var nCfg: cint = 0
  ## Phase 3: first pass requests an sRGB default framebuffer (linear-light
  ## blending); the second pass is the legacy config when unavailable.
  for srgbPass in 0 .. 1:
    if cfg != nil: break
    for samples in [4'i32, 2'i32, 0'i32]:
      var cfgAttrs: seq[int32] = @[EglSurfaceType, EglWindowBit, EglRenderableType, EglOpenglBit,
        EglRedSize, 8, EglGreenSize, 8, EglBlueSize, 8, EglAlphaSize, 0, EglDepthSize, 16]
      if srgbPass == 0:
        cfgAttrs.add(EglGlColorSpace); cfgAttrs.add(EglGlColorSpaceSrgb)
      if samples > 0'i32:
        cfgAttrs.add(EglSamples); cfgAttrs.add(samples)
      cfgAttrs.add(EglNone)
      if libs.egl.eglChooseCfg(eglDpy, addr cfgAttrs[0], addr cfg, 1, addr nCfg) != 0 and nCfg > 0:
        wp.chosenSamples = samples
        {.cast(assumeSync).}:
          defaultFramebufferSrgbCapable = srgbPass == 0
        break
      cfg = cast[pointer](nil)
  if cfg == nil:
    wp.destroy(); raise IOError
  var ctxAttrs = [EglContextMajorVersion, 3, EglContextMinorVersion, 3, EglContextOpenGlProfileMask, EglContextCoreProfileBit, EglNone]
  wp.eglCfg = cfg
  wp.eglCtx = libs.egl.eglCreateCtx(eglDpy, cfg, nil, addr ctxAttrs[0])
  wp.eglSurf = libs.egl.eglCreateWinSurf(eglDpy, cfg, eglWin, nil)
  let eglCtx = wp.eglCtx
  let eglSurf = wp.eglSurf
  if eglCtx == nil or eglSurf == nil:
    wp.destroy(); raise IOError
  if libs.egl.eglMakeCurrent(eglDpy, eglSurf, eglSurf, eglCtx) == 0:
    wp.destroy(); raise IOError
  initWlFramePacing(wp)
  var srgbFlag = false
  {.cast(assumeSync).}:
    srgbFlag = defaultFramebufferSrgbCapable
  if wp.envDebugScale:
    echo "[sscale] dpi=", wp.dpiScale, " frac120=", wp.fracScale120,
         " output=", wp.outputScaleF, " samples=", wp.chosenSamples,
         " viewport=", wp.viewportObj != nil, " envScale=", wp.envScaleSet,
         " srgbFB=", srgbFlag
  if not hidden: discard libs.wl.wlFlush(dpy)
  result = wp

proc getSizes*(wp: WaylandPlatform): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
  (wp.winW, wp.winH, physDim(wp, wp.winW), physDim(wp, wp.winH))

proc swapBuffers*(wp: WaylandPlatform) =
  if wp == nil: return
  let eglDpy = wp.eglDpy
  let eglSurf = wp.eglSurf
  if eglDpy == nil or eglSurf == nil: return
  requestWlFrame(wp)
  discard wp.libs.egl.eglSwapBuffers(eglDpy, eglSurf)

proc setSwapInterval*(wp: WaylandPlatform; interval: int32) =
  if wp == nil: return
  let eglDpy = wp.eglDpy
  if eglDpy == nil: return
  discard wp.libs.egl.eglSwapInterval(eglDpy, cint(interval))

proc setWindowTitle*(wp: WaylandPlatform; title: string) =
  if wp == nil: return
  let top = wp.xdgTop
  let dpy = wp.dpy
  if top == nil or dpy == nil: return
  var titleVar = title
  var tArg = [wlArgS(toCString(titleVar))]
  discard wp.wlMarshal(top, XdgToplevelSetTitle, nil, wp.libs.wl.wlProxyVersion(top), 0'u32, addr tArg[0])
  discard wp.libs.wl.wlFlush(dpy)

proc popF12Pressed*(wp: WaylandPlatform): bool = (result = wp.f12Pressed; wp.f12Pressed = false)

proc pollEvents*(wp: WaylandPlatform; timeoutMs: int32; input: var UiInputState;
                 keyEv: var TextInputEvent; dt: var float32; hadInput: var bool): bool =
  if wp == nil: return false
  input.mouseJustPressed = false; input.mouseJustReleased = false; input.wheelDeltaY = 0.0'f32
  input.wheelDeltaX = 0.0'f32; input.rightMouseDown = false; input.middleMouseDown = false
  keyEv = TextInputEvent(); wp.redrawn = false
  let dpy = wp.dpy
  if dpy == nil: return false
  let wl = wp.libs.wl
  if wl == nil: return false
  pumpWlClipboard(wp)
  discard wl.wlFlush(dpy)
  let waitStartNs = getMonoTime().ticks
  var waitMs = timeoutMs
  let repWait = repeatTimeoutMs(wp.keyRepeat, waitStartNs)
  if repWait >= 0'i32 and (waitMs < 0'i32 or repWait < waitMs): waitMs = repWait
  if wlClipboardHasPendingWork(wp) and (waitMs < 0'i32 or waitMs > 20'i32): waitMs = 20'i32
  if wp.keyHead >= wp.keyQueue.len and wl.wlPrepareRead(dpy) == 0:
    var pfd = PollFd(fd: wl.wlGetFd(dpy), events: POLLIN)
    if poll(addr pfd, 1, cint(max(0'i32, waitMs))) > 0: discard wl.wlReadEvents(dpy)
    else: wl.wlCancelRead(dpy)
  discard wl.wlDispatchPending(dpy)
  pumpWlClipboard(wp)
  let nowNs = getMonoTime().ticks
  if repeatDue(wp.keyRepeat, nowNs) and wp.keyHead >= wp.keyQueue.len:
    wp.keyQueue.add(wp.repeatEvent)
    advanceRepeat(wp.keyRepeat, nowNs)
    wp.redrawn = true
  input.mouseX = wp.lastX; input.mouseY = wp.lastY; input.mouseDown = wp.mouseDown
  input.mouseJustPressed = wp.pendPress; input.mouseJustReleased = wp.pendRelease
  let touchState = touchPointerState(wp.touchActive)
  if touchState.count > 0'i32:
    ## Touchscreen: primary finger drives the pointer, the second finger feeds
    ## pinch state (pointerKind 1 = touch, same contract as mouse events).
    input.pointerKind = 1'i32
    input.pointerCount = touchState.count
    input.mouseX = wp.touchX[touchState.primary]
    input.mouseY = wp.touchY[touchState.primary]
    input.mouseDown = true
    if touchState.second >= 0:
      input.secondX = wp.touchX[touchState.second]
      input.secondY = wp.touchY[touchState.second]
  elif input.pointerKind == 1'i32:
    input.pointerKind = 0'i32
    input.pointerCount = 0'i32
  if wp.touchPressPending: input.mouseJustPressed = true
  if wp.touchReleasePending: input.mouseJustReleased = true
  if wp.touchCancelPending: input.pointerCancelled = true
  wp.touchPressPending = false; wp.touchReleasePending = false; wp.touchCancelPending = false
  input.wheelDeltaY = wp.pendWheelY
  input.wheelDeltaX = wp.pendWheelX
  input.rightMouseDown = wp.pendRightPress
  input.middleMouseDown = wp.pendMiddlePress
  wp.pendPress = false; wp.pendRelease = false; wp.pendWheelY = 0.0'f32
  wp.pendWheelX = 0.0'f32; wp.pendRightPress = false; wp.pendMiddlePress = false
  if wp.keyHead < wp.keyQueue.len:
    keyEv = wp.keyQueue[wp.keyHead]; inc wp.keyHead; wp.redrawn = true
    if wp.keyHead >= wp.keyQueue.len:
      wp.keyQueue.setLen(0); wp.keyHead = 0
    elif wp.keyHead >= 64:
      wp.keyQueue = wp.keyQueue[wp.keyHead .. ^1]; wp.keyHead = 0
  hadInput = wp.redrawn or input.mouseJustPressed or input.mouseJustReleased or abs(input.wheelDeltaY) > 0.001'f32
  dt = clamp(float32(nowNs - wp.lastNs) / 1.0e9'f32, 0.0'f32, 0.1'f32)
  wp.lastNs = nowNs; result = not wp.closed

proc destroy*(wp: WaylandPlatform) =
  if wp == nil: return
  gWaylandEglGetProc = nil
  let L = wp.libs
  let dpy = wp.dpy
  if dpy != nil and L != nil and L.wl != nil:
    cancelWlFrame(wp)
    shutdownWlClipboard(wp)
    let eglDpy = wp.eglDpy
    if eglDpy != nil and L.egl != nil:
      let makeCurrent = L.egl.eglMakeCurrent
      if makeCurrent != nil: discard makeCurrent(eglDpy, nil, nil, nil)
      let eglSurf = wp.eglSurf
      if eglSurf != nil:
        let destroySurf = L.egl.eglDestroySurf
        if destroySurf != nil: discard destroySurf(eglDpy, eglSurf)
      let eglCtx = wp.eglCtx
      if eglCtx != nil:
        let destroyCtx = L.egl.eglDestroyCtx
        if destroyCtx != nil: discard destroyCtx(eglDpy, eglCtx)
    ## Tear down the wl_egl_window before terminating the EGL display.
    let eglWin = wp.eglWin
    if eglWin != nil and L.egl != nil:
      let winDestroy = L.egl.eglWinDestroy
      if winDestroy != nil:
        winDestroy(eglWin)
        wp.eglWin = cast[pointer](nil)
    if eglDpy != nil and L.egl != nil:
      let terminate = L.egl.eglTerminate
      if terminate != nil:
        discard terminate(eglDpy)
        wp.eglDpy = cast[pointer](nil)
    let proxyDestroy = L.wl.wlProxyDestroy
    if proxyDestroy != nil:
      for p in [wp.dndOffer, wp.textInputObj, wp.textInputMgr, wp.clipSource, wp.selectionOffer, wp.dataDevice, wp.dataManager, wp.cursorDevice, wp.cursorManager, wp.decorationObj, wp.viewportObj, wp.fracScaleObj, wp.fracManager, wp.viewporter, wp.decorationMgr, wp.outputObj, wp.xdgTop, wp.xdgSurf, wp.wlSurf, wp.pointerObj, wp.kbdObj, wp.touchObj, wp.seat, wp.wmBase, wp.compositor, wp.reg]:
        if p != nil: proxyDestroy(p)
    let disconnect = L.wl.wlDisconnect
    if disconnect != nil:
      disconnect(dpy)
    wp.dpy = cast[pointer](nil)
  if L != nil and L.xkb != nil:
    let xkbState = wp.xkbState
    if xkbState != nil: L.xkb.xkbStateUnref(xkbState)
    let xkbKeymap = wp.xkbKeymap
    if xkbKeymap != nil: L.xkb.xkbKeymapUnref(xkbKeymap)
    let xkbCtx = wp.xkbCtx
    if xkbCtx != nil: L.xkb.xkbCtxUnref(xkbCtx)
    wp.xkbState = cast[pointer](nil); wp.xkbKeymap = cast[pointer](nil); wp.xkbCtx = cast[pointer](nil)
  unloadWaylandLibs(L)
