## Pure-Nim Native Linux X11/XWayland GLX 3.3 Core window + Xdnd Drag-Drop + Clipboard (ZERO SDL2).
## X11 IME sync is not implemented (capabilities.canImeSync = false).
## Layer 3 (backends): imports contracts/*, os_services, x11_gl_abi, and std/* ONLY.

import std/[math, os, posix/posix, strutils, monotimes]
import contracts/[events, geometry, i18n_types, nodes, os_types, style]
import ./[app_icon_data, gl_loader, platform_common, platform_x11_controls,
          platform_x11_events, platform_x11_types, x11_clipboard_dnd, x11_gl_abi]
export platform_x11_types

proc x11ClipboardGet(p: X11Platform): string {.gcsafe, raises: [].} =
  if p == nil or p.dpy == nil: return ""
  if xGetSelectionOwner(p.dpy, p.atomClipboard) == p.win:
    return p.clipOwnedText
  let utf8Res = requestClipboardTarget(p.dpy, p.win, p.atomClipboard, p.atomUtf8, p.atomXSelProp)
  if utf8Res.ok: return utf8Res.text
  result = requestClipboardTarget(p.dpy, p.win, p.atomClipboard, XaString, p.atomXSelProp).text

proc x11ClipboardSet(p: X11Platform; text: string) {.gcsafe, raises: [].} =
  if p == nil or p.dpy == nil: return
  p.clipOwnedText = text
  discard xSetSelectionOwner(p.dpy, p.atomClipboard, p.win, 0'u64)
  discard xFlush(p.dpy)

proc makeX11ClipboardOps*(p: X11Platform): ClipboardOps =
  # Closures capture the platform (no threadvar): constructing a second
  # X11Platform must not rebind the first platform's clipboard ops.
  ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} = x11ClipboardGet(p),
    setText: proc (text: string) {.closure, gcsafe, raises: [].} = x11ClipboardSet(p, text))

proc detectX11DpiScale(dpy: XDisplay): float32 =
  for envKey in ["WISP_SCALE", "GDK_SCALE", "QT_SCALE_FACTOR"]:
    let v = getEnv(envKey).strip()
    if v.len > 0:
      try:
        let s = parseFloat(v)
        if s >= 1.0 and s <= 4.0: return clamp(float32(s), 1.0'f32, 4.0'f32)
      except ErrorCode: discard
  let res = xResourceManagerString(dpy)
  if res != nil:
    for line in ($res).splitLines():
      if line.startsWith("Xft.dpi:"):
        try:
          let dpi = parseFloat(line.split(':')[1].strip())
          if dpi >= 72.0 and dpi <= 480.0: return clamp(float32(dpi / 96.0), 1.0'f32, 4.0'f32)
        except ErrorCode: discard
  result = 1.0'f32

proc setSwapInterval*(p: X11Platform; interval: int32) =
  ## Controls GLX vsync interval (1 = compositor synced up to 120/144/240Hz, 0 = unlocked).
  if p == nil or p.dpy == nil or p.win == 0'u64: return
  let swapExt = cast[GlxSwapIntervalExtProc](glXGetProcAddressArb("glXSwapIntervalEXT".cstring))
  if swapExt != nil: swapExt(p.dpy, p.win, cint(interval))

proc appendIconFrame(data: var seq[uint]; rgba: string; w, h: int32) =
  if w <= 0'i32 or h <= 0'i32: return
  let n = int(w) * int(h)
  if rgba.len < n * 4: return
  data.add(uint(w))
  data.add(uint(h))
  var i = 0
  while i < n:
    let o = i * 4
    let r = uint(uint8(rgba[o]))
    let g = uint(uint8(rgba[o + 1]))
    let b = uint(uint8(rgba[o + 2]))
    let a = uint(uint8(rgba[o + 3]))
    data.add((a shl 24) or (r shl 16) or (g shl 8) or b)
    inc i

proc applyWindowIconDataX11(p: X11Platform; data: seq[uint]) =
  if p == nil or p.dpy == nil or p.win == 0'u64 or data.len == 0: return
  let iconAtom = xInternAtom(p.dpy, "_NET_WM_ICON".cstring, 0)
  let cardAtom = xInternAtom(p.dpy, "CARDINAL".cstring, 0)
  discard xChangeProperty(p.dpy, p.win, iconAtom, cardAtom, 32, PropModeReplace,
                          addr data[0], cint(data.len))
  discard xFlush(p.dpy)

proc setWindowIconX11*(p: X11Platform; rgba: string; w, h: int32) =
  ## Sets _NET_WM_ICON (ARGB cardinals) from tightly packed RGBA8 pixels.
  if p == nil or p.dpy == nil or p.win == 0'u64: return
  var data: seq[uint] = @[]
  appendIconFrame(data, rgba, w, h)
  applyWindowIconDataX11(p, data)

proc applyDefaultIconX11(p: X11Platform) =
  ## Multi-size default wisp icon (16px + 32px _NET_WM_ICON frames).
  var data: seq[uint] = @[]
  appendIconFrame(data, wispIconRgba16(), int32(WispIconSmallSize), int32(WispIconSmallSize))
  appendIconFrame(data, wispIconRgba32(), int32(WispIconSize), int32(WispIconSize))
  applyWindowIconDataX11(p, data)

proc applyWindowIdentityX11(p: X11Platform) =
  ## WM_CLASS + _GTK_APPLICATION_ID for dock/taskbar icon matching on X11 and
  ## XWayland (GNOME Shell maps the window to <app-id>.desktop installed by
  ## desktop_integration). WISP_APP_ID overrides the default "wisp" id.
  if p == nil or p.dpy == nil or p.win == 0'u64: return
  let id = getEnv("WISP_APP_ID").strip()
  let appId = if id.len > 0: id else: "wisp"
  var resName = appId
  var resClass = appId
  if resClass.len > 0 and resClass[0] in {'a'..'z'}:
    resClass[0] = char(ord(resClass[0]) - 32)
  var hint = XClassHint(resName: toCString(resName), resClass: toCString(resClass))
  discard xSetClassHint(p.dpy, p.win, addr hint)
  let gtkAtom = xInternAtom(p.dpy, "_GTK_APPLICATION_ID".cstring, 0)
  let strAtom = xInternAtom(p.dpy, "STRING".cstring, 0)
  if gtkAtom != 0'u64 and strAtom != 0'u64:
    var idVar = appId
    let idCs = toCString(idVar)
    discard xChangeProperty(p.dpy, p.win, gtkAtom, strAtom, 8, PropModeReplace,
                            cast[pointer](idCs), cint(appId.len))
  discard xFlush(p.dpy)

proc initX11Platform*(title: string; width, height, minW, minH: int32; hidden = false; softwareOnly = false): X11Platform {.raises.} =
  ## Opens a native pure-Nim X11/XWayland OpenGL 3.3 Core window (ZERO SDL2).
  let dpy = xOpenDisplay(nil)
  if dpy == nil: raise IOError
  let scr = xDefaultScreen(dpy)
  let root = xRootWindow(dpy, scr)
  let dpi = detectX11DpiScale(dpy)
  let pixW = max(1'i32, int32(round(float32(width) * dpi)))
  let pixH = max(1'i32, int32(round(float32(height) * dpi)))

  if softwareOnly:
    ## CPU-present window: no GL context/colormap needed (XPutImage blit).
    var swa = XSetWindowAttributes(borderPixel: 0'u64, backgroundPixel: 0x090e1a'u64,
      eventMask: ExposureMask or KeyPressMask or ButtonPressMask or ButtonReleaseMask or
                 PointerMotionMask or StructureNotifyMask)
    let win = xCreateWindow(dpy, root, 0, 0, cuint(pixW), cuint(pixH), 0, 0.cint, InputOutput,
                            cast[pointer](nil), CwBorderPixel or CwBackPixel or CwEventMask, addr swa)
    if win == 0'u64:
      discard xCloseDisplay(dpy); raise IOError
    var hints = XSizeHints(flags: 1'i64 shl 4, minWidth: cint(round(float32(minW) * dpi)),
                           minHeight: cint(round(float32(minH) * dpi)))
    xSetWmNormalHints(dpy, win, addr hints)
    var titleVar = title
    discard xStoreName(dpy, win, toCString(titleVar))
    let atomDel = xInternAtom(dpy, "WM_DELETE_WINDOW".cstring, 0)
    var wmProtos = [atomDel]; discard xSetWmProtocols(dpy, win, addr wmProtos[0], 1)
    let atomXdndAware = xInternAtom(dpy, "XdndAware".cstring, 0)
    let atomTyp = xInternAtom(dpy, "XA_ATOM".cstring, 0); var dndVer = 5'u64
    discard xChangeProperty(dpy, win, atomXdndAware, if atomTyp != 0'u64: atomTyp else: 4'u64, 32, PropModeReplace, addr dndVer, 1)
    let xim = xOpenIm(dpy, nil, nil, nil)
    let xic = if xim != nil: xCreateIc(xim, "inputStyle".cstring, XimStyleNothing, "clientWindow".cstring, win, cast[pointer](nil)) else: cast[pointer](nil)
    result = X11Platform(
      dpy: dpy, win: win, rootWin: root, cmap: 0'u64, glxCtx: nil, visualPtr: cast[pointer](nil), viDepth: 24'i32,
      softwareMode: true,
      xim: xim, xic: xic, atomWmDelete: atomDel,
      atomClipboard: xInternAtom(dpy, "CLIPBOARD".cstring, 0), atomUtf8: xInternAtom(dpy, "UTF8_STRING".cstring, 0),
      atomTargets: xInternAtom(dpy, "TARGETS".cstring, 0), atomXSelProp: xInternAtom(dpy, "WISP_SEL".cstring, 0),
      atomXdndAware: atomXdndAware, atomXdndEnter: xInternAtom(dpy, "XdndEnter".cstring, 0),
      atomXdndPosition: xInternAtom(dpy, "XdndPosition".cstring, 0), atomXdndStatus: xInternAtom(dpy, "XdndStatus".cstring, 0),
      atomXdndDrop: xInternAtom(dpy, "XdndDrop".cstring, 0), atomXdndFinished: xInternAtom(dpy, "XdndFinished".cstring, 0),
      atomXdndSel: xInternAtom(dpy, "XdndSelection".cstring, 0),
      atomUriList: xInternAtom(dpy, "text/uri-list".cstring, 0), atomActionCopy: xInternAtom(dpy, "XdndActionCopy".cstring, 0),
      curArrow: xCreateFontCursor(dpy, XcLeftPtr), curHand: xCreateFontCursor(dpy, XcHand2),
      curIbeam: xCreateFontCursor(dpy, XcXterm), currentCursor: ckDefault,
      winW: pixW, winH: pixH, dpiScale: dpi, lastNs: getMonoTime().ticks)
    applyDefaultIconX11(result)
    applyWindowIdentityX11(result)
    if not hidden: discard xMapWindow(dpy, win); discard xFlush(dpy)
    return result

  ## MSAA first (sample buffers), plain fallback — crisp path/text edges.
  var fbs: nil ptr GlxFbConfig = nil
  var fbCount: cint = 0
  ## Phase 3: first pass requires an sRGB-capable framebuffer config.
  for srgbPass in 0 .. 1:
    if fbs != nil: break
    for samples in [4.cint, 0.cint]:
      var fbAttrs: seq[cint] = @[GlxXRenderable, GlxTrue, GlxDrawableType, GlxWindowBit, GlxRenderType, GlxRgbaBit,
                     GlxDoublebuffer, GlxTrue, GlxRedSize, 8, GlxGreenSize, 8, GlxBlueSize, 8,
                     GlxAlphaSize, 8, GlxDepthSize, 16]
      if srgbPass == 0:
        fbAttrs.add(GlxFramebufferSrgbCapableArb); fbAttrs.add(GlxTrue)
      if samples > 0.cint:
        fbAttrs.add(GlxSampleBuffers); fbAttrs.add(1.cint)
        fbAttrs.add(GlxSamples); fbAttrs.add(samples)
      fbAttrs.add(GlxNone)
      fbs = glXChooseFbConfig(dpy, scr, addr fbAttrs[0], addr fbCount)
      if fbs != nil and fbCount > 0:
        {.cast(assumeSync).}:
          defaultFramebufferSrgbCapable = srgbPass == 0
        break
      fbs = nil
  if fbs == nil or fbCount <= 0:
    discard xCloseDisplay(dpy); raise IOError
  let fb = fbs[]; let vi = glXGetVisualFromFbConfig(dpy, fb); discard xFree(fbs)
  if vi == nil:
    discard xCloseDisplay(dpy); raise IOError

  let cmap = xCreateColormap(dpy, root, vi.visual, AllocNone)
  var swa = XSetWindowAttributes(colormap: cmap, borderPixel: 0'u64, backgroundPixel: 0x090e1a'u64,
    eventMask: ExposureMask or KeyPressMask or ButtonPressMask or ButtonReleaseMask or
               PointerMotionMask or StructureNotifyMask)
  let win = xCreateWindow(dpy, root, 0, 0, cuint(pixW), cuint(pixH), 0, vi.depth, InputOutput,
                          vi.visual, CwBorderPixel or CwBackPixel or CwColormap or CwEventMask, addr swa)
  if win == 0'u64:
    discard xFreeColormap(dpy, cmap); discard xFree(vi); discard xCloseDisplay(dpy)
    raise IOError
  let savedVis = vi.visual; let savedDepth = vi.depth
  discard xFree(vi)
  var hints = XSizeHints(flags: 1'i64 shl 4, minWidth: cint(round(float32(minW) * dpi)),
                         minHeight: cint(round(float32(minH) * dpi)))
  xSetWmNormalHints(dpy, win, addr hints)
  var titleVar = title
  discard xStoreName(dpy, win, toCString(titleVar))
  let atomDel = xInternAtom(dpy, "WM_DELETE_WINDOW".cstring, 0)
  var wmProtos = [atomDel]; discard xSetWmProtocols(dpy, win, addr wmProtos[0], 1)
  let atomXdndAware = xInternAtom(dpy, "XdndAware".cstring, 0)
  let atomTyp = xInternAtom(dpy, "XA_ATOM".cstring, 0); var dndVer = 5'u64
  discard xChangeProperty(dpy, win, atomXdndAware, if atomTyp != 0'u64: atomTyp else: 4'u64, 32, PropModeReplace, addr dndVer, 1)
  var ctxAttrs = [GlxCtxMajorVerArb, 3, GlxCtxMinorVerArb, 3, GlxCtxProfileMaskArb, GlxCtxCoreProfileBitArb, GlxNone]
  let createAttribs = cast[GlxCreateCtxAttribsProc](glXGetProcAddressArb("glXCreateContextAttribsARB".cstring))
  if createAttribs == nil:
    discard xDestroyWindow(dpy, win); discard xFreeColormap(dpy, cmap); discard xCloseDisplay(dpy)
    raise IOError
  let ctx = createAttribs(dpy, fb, nil, GlxTrue, addr ctxAttrs[0])
  if ctx == nil:
    discard xDestroyWindow(dpy, win); discard xFreeColormap(dpy, cmap); discard xCloseDisplay(dpy)
    raise IOError
  if glXMakeCurrent(dpy, win, ctx) == 0:
    glXDestroyContext(dpy, ctx)
    discard xDestroyWindow(dpy, win); discard xFreeColormap(dpy, cmap); discard xCloseDisplay(dpy)
    raise IOError
  let swapExt = cast[GlxSwapIntervalExtProc](glXGetProcAddressArb("glXSwapIntervalEXT".cstring))
  if swapExt != nil: swapExt(dpy, win, 1.cint)
  let xim = xOpenIm(dpy, nil, nil, nil)
  let xic = if xim != nil: xCreateIc(xim, "inputStyle".cstring, XimStyleNothing, "clientWindow".cstring, win, cast[pointer](nil)) else: cast[pointer](nil)
  result = X11Platform(
    dpy: dpy, win: win, rootWin: root, cmap: cmap, glxCtx: ctx, visualPtr: savedVis, viDepth: savedDepth,
    xim: xim, xic: xic, atomWmDelete: atomDel,
    atomClipboard: xInternAtom(dpy, "CLIPBOARD".cstring, 0), atomUtf8: xInternAtom(dpy, "UTF8_STRING".cstring, 0),
    atomTargets: xInternAtom(dpy, "TARGETS".cstring, 0), atomXSelProp: xInternAtom(dpy, "WISP_SEL".cstring, 0),
    atomXdndAware: atomXdndAware, atomXdndEnter: xInternAtom(dpy, "XdndEnter".cstring, 0),
    atomXdndPosition: xInternAtom(dpy, "XdndPosition".cstring, 0), atomXdndStatus: xInternAtom(dpy, "XdndStatus".cstring, 0),
    atomXdndDrop: xInternAtom(dpy, "XdndDrop".cstring, 0), atomXdndFinished: xInternAtom(dpy, "XdndFinished".cstring, 0),
    atomXdndSel: xInternAtom(dpy, "XdndSelection".cstring, 0),
    atomUriList: xInternAtom(dpy, "text/uri-list".cstring, 0),
    atomActionCopy: xInternAtom(dpy, "XdndActionCopy".cstring, 0),
    curArrow: xCreateFontCursor(dpy, XcLeftPtr), curHand: xCreateFontCursor(dpy, XcHand2),
    curIbeam: xCreateFontCursor(dpy, XcXterm), currentCursor: ckDefault,
    winW: pixW, winH: pixH, dpiScale: dpi, lastNs: getMonoTime().ticks
  )
  applyDefaultIconX11(result)
  applyWindowIdentityX11(result)
  if not hidden: discard xMapWindow(dpy, win); discard xFlush(dpy)
proc setWindowTitle*(p: X11Platform; title: string) =
  if p != nil and p.dpy != nil:
    var titleVar = title
    discard xStoreName(p.dpy, p.win, toCString(titleVar)); discard xFlush(p.dpy)

proc getSizes*(p: X11Platform): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
  let s = max(1.0'f32, p.dpiScale)
  result = (logicalW: max(1'i32, int32(round(float32(p.winW) / s))),
            logicalH: max(1'i32, int32(round(float32(p.winH) / s))),
            drawableW: p.winW, drawableH: p.winH)

proc swapBuffers*(p: X11Platform) =
  if p != nil and p.dpy != nil:
    if p.softwareMode: discard xFlush(p.dpy)
    else: glXSwapBuffers(p.dpy, p.win)

proc presentSoftwareFrameX11*(p: X11Platform; w, h: int32; rgba: openArray[uint8];
                              dirty = Rect()): bool =
  ## Blits an RGBA8 CPU frame via XPutImage (BGRX for 24/32-bit X11 visuals).
  if p == nil or p.dpy == nil or p.win == 0'u64 or w <= 0'i32 or h <= 0'i32: return false
  if rgba.len < int(w) * int(h) * 4: return false
  let n = int(w) * int(h)
  if p.softBuf.len != n * 4: p.softBuf = newSeq[uint8](n * 4)
  var i = 0
  while i < n:
    let o = i * 4
    p.softBuf[o] = rgba[o + 2]; p.softBuf[o + 1] = rgba[o + 1]
    p.softBuf[o + 2] = rgba[o]; p.softBuf[o + 3] = 255'u8
    inc i
  if p.softImage == nil or p.softW != w or p.softH != h:
    if p.softImage != nil: discard xFree(cast[pointer](p.softImage)); p.softImage = nil
    var depth: cuint = 24'u32
    var rootRet: XWindow = 0'u64; var gx, gy: cint = 0; var gw, gh, gbw: cuint = 0
    if xGetGeometry(p.dpy, p.win, addr rootRet, addr gx, addr gy, addr gw, addr gh,
                    addr gbw, addr depth) == 0:
      depth = 24'u32
    p.softImage = xCreateImage(p.dpy, p.visualPtr, cint(depth), 2, 0,
                               addr p.softBuf[0], cuint(w), cuint(h), 32, 0)
    if p.softImage == nil: return false
    p.softW = w; p.softH = h
  if p.softGc == nil:
    p.softGc = xCreateGC(p.dpy, p.win, 0'u64, cast[pointer](nil))
    if p.softGc == nil: return false
  var dx = 0'i32; var dy = 0'i32; var dw = w; var dh = h
  if dirty.w > 0.0'f32 and dirty.h > 0.0'f32:
    dx = max(0'i32, int32(floor(dirty.x)))
    dy = max(0'i32, int32(floor(dirty.y)))
    dw = min(w - dx, max(1'i32, int32(ceil(dirty.w))))
    dh = min(h - dy, max(1'i32, int32(ceil(dirty.h))))
  if dw > 0'i32 and dh > 0'i32:
    discard xPutImage(p.dpy, p.win, cast[pointer](p.softGc), cast[pointer](p.softImage),
                      cint(dx), cint(dy), cint(dx), cint(dy), cuint(dw), cuint(dh))
  discard xFlush(p.dpy)
  true

proc pollEvents*(p: X11Platform; timeoutMs: int32; input: var UiInputState; keyEv: var TextInputEvent;
                 dt: var float32; hadInput: var bool): bool =
  ## Event-driven 0% idle sleep over POSIX poll(); delivers queued keystrokes reliably one-by-one.
  input.mouseJustPressed = false; input.mouseJustReleased = false; input.wheelDeltaY = 0.0'f32
  input.wheelDeltaX = 0.0'f32; input.rightMouseDown = false; input.middleMouseDown = false
  keyEv = TextInputEvent(); hadInput = false
  if p.keyHead >= p.keyQueue.len and xPending(p.dpy) == 0:
    var pfd = PollFd(fd: xConnectionNumber(p.dpy), events: POLLIN)
    discard poll(addr pfd, 1, cint(timeoutMs))
  var quitReq = false; var redrawn = false; var ev = default(XEventRaw)
  while xPending(p.dpy) > 0:
    discard xNextEvent(p.dpy, addr ev)
    dispatchX11Event(p, ev, input, quitReq, redrawn)
  if p.grabReleasePending:
    p.grabReleasePending = false
    input.mouseDown = false
    input.mouseJustReleased = true
    redrawn = true
  if p.keyHead < p.keyQueue.len:
    keyEv = p.keyQueue[p.keyHead]; inc p.keyHead; redrawn = true
    if p.keyHead >= p.keyQueue.len:
      p.keyQueue.setLen(0); p.keyHead = 0
    elif p.keyHead >= 64:
      p.keyQueue = p.keyQueue[p.keyHead .. ^1]; p.keyHead = 0
  hadInput = redrawn
  let nowNs = getMonoTime().ticks
  dt = clamp(float32(nowNs - p.lastNs) / 1.0e9'f32, 0.0'f32, 0.1'f32)
  p.lastNs = nowNs; result = not quitReq

proc popDroppedFiles*(p: X11Platform): seq[DropFileEvent] =
  result = p.pendingDrops; p.pendingDrops.setLen(0)

proc popF12Pressed*(p: X11Platform): bool =
  result = p.f12Pressed; p.f12Pressed = false

proc x11CursorGlyph*(kind: CursorKind): cuint =
  ## X11 font-cursor glyph id for CursorKind (0 = cached arrow/hand/ibeam).
  case kind
  of ckDefault, ckPointer, ckText: 0'u32
  of ckResizeEW: 108'u32
  of ckResizeNS: 116'u32
  of ckResizeNWSE: 134'u32
  of ckResizeNESW: 136'u32
  of ckGrab, ckGrabbing, ckMove: 52'u32
  of ckNotAllowed: 92'u32
  of ckWait: 150'u32
  of ckCrosshair: 34'u32

proc x11CursorFor*(p: X11Platform; want: CursorKind): XCursor =
  ## Returns the shared cached X cursor for `want`, creating font cursors at
  ## most once per kind (freed in destroy()). Detached windows reuse this
  ## cache so cursor changes never leak X cursors.
  if p == nil or p.dpy == nil: return 0'u64
  if p.curCache[want] == 0'u64:
    if want == ckDefault: p.curCache[want] = p.curArrow
    elif want == ckPointer: p.curCache[want] = p.curHand
    elif want == ckText: p.curCache[want] = p.curIbeam
    else: p.curCache[want] = xCreateFontCursor(p.dpy, x11CursorGlyph(want))
  result = p.curCache[want]

proc syncCursor*(p: X11Platform; hoveredId: string; nodes: openArray[InteractiveNode]) =
  var want = hoveredCursor(hoveredId, nodes, p.lastHoverIdx)
  if not p.mouseDown:
    let (w, h) = x11LogicalSize(p)
    let edges = winEdgeAt(p.lastMouseX, p.lastMouseY, w, h)
    if edges != 0'u32: want = winEdgeCursor(edges)
  if want != p.currentCursor:
    let cur = x11CursorFor(p, want)
    if cur != 0'u64:
      p.currentCursor = want
      discard xDefineCursor(p.dpy, p.win, cur)
  syncX11WindowControls(p, hoveredId, nodes)

proc syncIme*(p: X11Platform; focusedId: string; nodes: openArray[InteractiveNode]) =
  ## X11 XIM preedit/spot sync is not implemented; capabilities report
  ## canImeSync=false so callers can gate IME-specific UI honestly.
  discard p; discard focusedId; discard nodes

proc destroy*(p: X11Platform) =
  if p == nil or p.dpy == nil: return
  if p.xic != nil: xDestroyIc(p.xic); p.xic = cast[pointer](nil)
  if p.xim != nil: discard xCloseIm(p.xim); p.xim = cast[pointer](nil)
  for k in CursorKind:
    let c = p.curCache[k]
    if c != 0'u64 and c != p.curArrow and c != p.curHand and c != p.curIbeam:
      discard xFreeCursor(p.dpy, c)
    p.curCache[k] = 0'u64
  discard xFreeCursor(p.dpy, p.curArrow); discard xFreeCursor(p.dpy, p.curHand); discard xFreeCursor(p.dpy, p.curIbeam)
  if p.softGc != nil: discard xFreeGC(p.dpy, cast[pointer](p.softGc)); p.softGc = nil
  if p.softImage != nil: discard xFree(cast[pointer](p.softImage)); p.softImage = nil
  if p.glxCtx != nil:
    discard glXMakeCurrent(p.dpy, 0'u64, nil)
    glXDestroyContext(p.dpy, p.glxCtx)
  if p.auxWin != 0'u64: discard xDestroyWindow(p.dpy, p.auxWin); p.auxWin = 0'u64
  if p.win != 0'u64: discard xDestroyWindow(p.dpy, p.win); p.win = 0'u64
  if p.cmap != 0'u64: discard xFreeColormap(p.dpy, p.cmap)
  discard xCloseDisplay(p.dpy); p.dpy = cast[pointer](nil)
