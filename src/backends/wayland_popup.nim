## Wayland xdg_popup + xdg_positioner + shared-EGL Native OS Popup Surface.
## Layer 3 (backends): imports wayland_abi, platform_wayland_win, contracts/os_types, std/math ONLY.

import std/math
import contracts/os_types
import ./[wayland_abi, platform_wayland_win]

type
  WaylandPopupObj* = object
    parent*: nil WaylandPlatform
    wlSurf*, xdgSurf*, xdgPopup*, viewportObj*: nil pointer
    eglWin*, eglSurf*: nil pointer
    surfL*: XdgSurfaceListener
    popupL*: XdgPopupListener
    winW*, winH*: int32
    configured*, dismissed*: bool
  WaylandPopup* = nil ref WaylandPopupObj

proc xdgAnchorCode*(edge: PopupAnchorEdge): uint32 =
  ## Maps PopupAnchorEdge to xdg_positioner.anchor enum values.
  case edge
  of paTopLeft: 5'u32
  of paBottomLeft: 6'u32
  of paTopRight: 7'u32
  of paBottomRight: 8'u32

proc xdgGravityCode*(edge: PopupAnchorEdge): uint32 =
  ## Maps PopupAnchorEdge to xdg_positioner.gravity enum values.
  case edge
  of paTopLeft: 8'u32      ## bottom_right gravity expands down-right
  of paBottomLeft: 8'u32
  of paTopRight: 6'u32     ## bottom_left gravity expands down-left
  of paBottomRight: 6'u32

proc onPopupSurfCfg(data, surf: pointer; ser: uint32) {.cdecl.} =
  let pop = cast[WaylandPopup](data)
  if pop == nil or pop.parent == nil: return
  let wp = cast[WaylandPlatform](pop.parent)
  var args = [wlArgU(ser)]
  let ver = wp.libs.wl.wlProxyVersion(surf)
  discard wp.wlMarshal(surf, XdgSurfaceAckConfigure, cast[WlInterfacePtr](nil),
    ver, 0'u32, addr args[0])
  pop.configured = true

proc onPopupCfg(data, popup: pointer; x, y, w, h: int32) {.cdecl.} =
  discard (popup, x, y)
  let pop = cast[WaylandPopup](data)
  if pop == nil or pop.parent == nil: return
  if w > 0'i32 and h > 0'i32 and (w != pop.winW or h != pop.winH):
    pop.winW = w; pop.winH = h
    if pop.eglWin != nil:
      let eglWin = cast[pointer](pop.eglWin)
      let wp = cast[WaylandPlatform](pop.parent)
      wp.libs.egl.eglWinResize(
        eglWin, cint(physDim(wp, w)), cint(physDim(wp, h)), 0, 0)

proc onPopupDone(data, popup: pointer) {.cdecl.} =
  discard popup
  let pop = cast[WaylandPopup](data)
  if pop != nil: pop.dismissed = true

proc onPopupRepositioned(data, popup: pointer; token: uint32) {.cdecl.} =
  discard (data, popup, token)

proc closeWaylandPopup*(pop: WaylandPopup) =
  if pop == nil or pop.parent == nil: return
  let wp = cast[WaylandPlatform](pop.parent)
  if wp.dpy == nil: return
  let L = wp.libs
  let eglDpy = wp.eglDpy
  let dpy = wp.dpy
  if pop.eglSurf != nil and eglDpy != nil:
    let es = cast[pointer](pop.eglSurf)
    discard L.egl.eglMakeCurrent(eglDpy, es, es, wp.eglCtx)
    discard L.egl.eglDestroySurf(eglDpy, es)
    pop.eglSurf = nil
  if pop.eglWin != nil:
    let ew = cast[pointer](pop.eglWin)
    L.egl.eglWinDestroy(ew); pop.eglWin = nil
  if pop.viewportObj != nil:
    let vo = cast[pointer](pop.viewportObj)
    L.wl.wlProxyDestroy(vo); pop.viewportObj = nil
  if pop.xdgPopup != nil:
    let xp = cast[pointer](pop.xdgPopup)
    let ver = L.wl.wlProxyVersion(xp)
    discard wp.wlMarshal(xp, XdgPopupDestroy, cast[WlInterfacePtr](nil), ver, 0'u32, cast[ptr WlArgument](nil))
    L.wl.wlProxyDestroy(xp); pop.xdgPopup = nil
  if pop.xdgSurf != nil:
    let xs = cast[pointer](pop.xdgSurf)
    let ver = L.wl.wlProxyVersion(xs)
    discard wp.wlMarshal(xs, XdgSurfaceDestroy, cast[WlInterfacePtr](nil), ver, 0'u32, cast[ptr WlArgument](nil))
    L.wl.wlProxyDestroy(xs); pop.xdgSurf = nil
  if pop.wlSurf != nil:
    let ws = cast[pointer](pop.wlSurf)
    let ver = L.wl.wlProxyVersion(ws)
    discard wp.wlMarshal(ws, WlSurfaceDestroy, cast[WlInterfacePtr](nil), ver, 0'u32, cast[ptr WlArgument](nil))
    L.wl.wlProxyDestroy(ws); pop.wlSurf = nil
  if dpy != nil:
    discard L.wl.wlFlush(dpy)
  pop.dismissed = true

proc openWaylandPopup*(wp: WaylandPlatform; spec: NativePopupSpec): WaylandPopup =
  ## Opens a native Wayland xdg_popup positioned relative to the parent xdg_surface.
  if wp == nil: return nil
  let dpy = wp.dpy
  let wmBase = wp.wmBase
  let xdgSurfP = wp.xdgSurf
  let compositor = wp.compositor
  let eglCfg = wp.eglCfg
  let eglDpy = wp.eglDpy
  if dpy == nil or wmBase == nil or xdgSurfP == nil or compositor == nil or eglCfg == nil or eglDpy == nil:
    return nil
  let L = wp.libs
  let pw = max(16'i32, spec.width)
  let ph = max(16'i32, spec.height)
  var surfArgs = [wlArgP(nil)]
  let wlSurf0 = wp.wlMarshal(compositor, WlCompositorCreateSurface,
    L.wl.ifaceSurface, L.wl.wlProxyVersion(compositor), 0'u32, addr surfArgs[0])
  if wlSurf0 == nil: return nil
  let wlSurf = cast[pointer](wlSurf0)
  var posArgs = [wlArgP(nil)]
  let pos0 = wp.wlMarshal(wmBase, XdgWmBaseCreatePositioner,
    L.xdg.ifaceXdgPos, L.wl.wlProxyVersion(wmBase), 0'u32, addr posArgs[0])
  if pos0 == nil:
    L.wl.wlProxyDestroy(wlSurf); return nil
  let pos = cast[pointer](pos0)
  let posVer = L.wl.wlProxyVersion(pos)
  var szArgs = [wlArgI(pw), wlArgI(ph)]
  discard wp.wlMarshal(pos, XdgPosSetSize, cast[WlInterfacePtr](nil), posVer, 0'u32, addr szArgs[0])
  var arArgs = [wlArgI(int32(spec.anchorRect.x)), wlArgI(int32(spec.anchorRect.y)),
                wlArgI(max(1'i32, int32(spec.anchorRect.w))), wlArgI(max(1'i32, int32(spec.anchorRect.h)))]
  discard wp.wlMarshal(pos, XdgPosSetAnchorRect, cast[WlInterfacePtr](nil), posVer, 0'u32, addr arArgs[0])
  var ancArgs = [wlArgU(xdgAnchorCode(spec.anchor))]
  discard wp.wlMarshal(pos, XdgPosSetAnchor, cast[WlInterfacePtr](nil), posVer, 0'u32, addr ancArgs[0])
  var gravArgs = [wlArgU(xdgGravityCode(spec.anchor))]
  discard wp.wlMarshal(pos, XdgPosSetGravity, cast[WlInterfacePtr](nil), posVer, 0'u32, addr gravArgs[0])
  var adjArgs = [wlArgU(15'u32)] ## slide_x | slide_y | flip_x | flip_y
  discard wp.wlMarshal(pos, XdgPosSetConstraintAdj, cast[WlInterfacePtr](nil), posVer, 0'u32, addr adjArgs[0])
  var offArgs = [wlArgI(spec.offsetX), wlArgI(spec.offsetY)]
  discard wp.wlMarshal(pos, XdgPosSetOffset, cast[WlInterfacePtr](nil), posVer, 0'u32, addr offArgs[0])

  var xArgs = [wlArgP(nil), wlArgP(wlSurf)]
  let xdgSurf0 = wp.wlMarshal(wmBase, XdgWmBaseGetXdgSurface,
    L.xdg.ifaceXdgSurface, L.wl.wlProxyVersion(wmBase), 0'u32, addr xArgs[0])
  if xdgSurf0 == nil:
    discard wp.wlMarshal(pos, XdgPosDestroy, cast[WlInterfacePtr](nil), posVer, 0'u32, cast[ptr WlArgument](nil))
    L.wl.wlProxyDestroy(pos); L.wl.wlProxyDestroy(wlSurf); return nil
  let xdgSurf = cast[pointer](xdgSurf0)

  var popArgs = [wlArgP(nil), wlArgP(cast[pointer](xdgSurfP)), wlArgP(pos)]
  let xdgPopup0 = wp.wlMarshal(xdgSurf, XdgSurfaceGetPopup,
    L.xdg.ifaceXdgPopup, L.wl.wlProxyVersion(xdgSurf), 0'u32, addr popArgs[0])
  discard wp.wlMarshal(pos, XdgPosDestroy, cast[WlInterfacePtr](nil), posVer, 0'u32, cast[ptr WlArgument](nil))
  L.wl.wlProxyDestroy(pos)
  if xdgPopup0 == nil:
    L.wl.wlProxyDestroy(xdgSurf); L.wl.wlProxyDestroy(wlSurf); return nil
  let xdgPopup = cast[pointer](xdgPopup0)

  var pop: WaylandPopup
  new(pop)
  if pop == nil: return nil
  pop.parent = cast[WaylandPlatform](wp)
  pop.wlSurf = wlSurf
  pop.xdgSurf = xdgSurf
  pop.xdgPopup = xdgPopup
  pop.winW = pw
  pop.winH = ph
  pop.surfL = XdgSurfaceListener(configure: onPopupSurfCfg)
  pop.popupL = XdgPopupListener(configure: onPopupCfg, popupDone: onPopupDone, repositioned: onPopupRepositioned)
  discard L.wl.wlAddListener(xdgSurf, addr pop.surfL, cast[pointer](pop))
  discard L.wl.wlAddListener(xdgPopup, addr pop.popupL, cast[pointer](pop))
  let seat = wp.seat
  if spec.grab and seat != nil and wp.lastSerial != 0'u32:
    var gArgs = [wlArgP(seat), wlArgU(wp.lastSerial)]
    discard wp.wlMarshal(xdgPopup, XdgPopupGrab, cast[WlInterfacePtr](nil), L.wl.wlProxyVersion(xdgPopup), 0'u32, addr gArgs[0])
  let viewporter = wp.viewporter
  if viewporter != nil:
    var vpArgs = [wlArgP(nil), wlArgP(wlSurf)]
    pop.viewportObj = wp.wlMarshal(viewporter, WpViewporterGetViewport,
      L.frac.ifaceViewport, L.wl.wlProxyVersion(viewporter), 0'u32, addr vpArgs[0])
    if pop.viewportObj != nil:
      let vo = cast[pointer](pop.viewportObj)
      var dArgs = [wlArgI(pw), wlArgI(ph)]
      discard wp.wlMarshal(vo, WpViewportSetDestination, cast[WlInterfacePtr](nil),
        L.wl.wlProxyVersion(vo), 0'u32, addr dArgs[0])
  elif L.wl.wlProxyVersion(wlSurf) >= 3'u32:
    var scArgs = [wlArgI(max(1'i32, int32(round(wp.dpiScale))))]
    discard wp.wlMarshal(wlSurf, WlSurfaceSetBufferScale, cast[WlInterfacePtr](nil), 3'u32, 0'u32, addr scArgs[0])
  discard wp.wlMarshal(wlSurf, WlSurfaceCommit, cast[WlInterfacePtr](nil), L.wl.wlProxyVersion(wlSurf), 0'u32, cast[ptr WlArgument](nil))
  discard L.wl.wlRoundtrip(dpy)
  let eglWin = L.egl.eglWinCreate(wlSurf, cint(physDim(wp, pw)), cint(physDim(wp, ph)))
  pop.eglWin = eglWin
  if eglWin == nil: closeWaylandPopup(pop); return nil
  let eglSurf = L.egl.eglCreateWinSurf(eglDpy, cast[pointer](eglCfg), cast[pointer](eglWin), cast[ptr cint](nil))
  pop.eglSurf = eglSurf
  if pop.eglWin == nil or pop.eglSurf == nil:
    closeWaylandPopup(pop); return nil
  result = pop

proc getWaylandPopupSizes*(pop: WaylandPopup): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
  if pop == nil or pop.parent == nil: return (1'i32, 1'i32, 1'i32, 1'i32)
  let wp = cast[WaylandPlatform](pop.parent)
  (pop.winW, pop.winH, physDim(wp, pop.winW), physDim(wp, pop.winH))

proc makeCurrentWaylandPopup*(pop: WaylandPopup): bool =
  if pop == nil or pop.parent == nil or pop.eglSurf == nil: return false
  let wp = cast[WaylandPlatform](pop.parent)
  let eglDpy = wp.eglDpy
  if eglDpy == nil: return false
  let surf = cast[pointer](pop.eglSurf)
  wp.libs.egl.eglMakeCurrent(eglDpy, surf, surf, wp.eglCtx) != 0

proc makeCurrentWaylandMain*(pop: WaylandPopup): bool =
  if pop == nil or pop.parent == nil: return false
  let wp = cast[WaylandPlatform](pop.parent)
  if wp.eglSurf == nil: return false
  let eglDpy = wp.eglDpy
  if eglDpy == nil: return false
  let surf = cast[pointer](wp.eglSurf)
  wp.libs.egl.eglMakeCurrent(eglDpy, surf, surf, wp.eglCtx) != 0

proc swapWaylandPopupBuffers*(pop: WaylandPopup) =
  if pop == nil or pop.parent == nil or pop.eglSurf == nil: return
  let wp = cast[WaylandPlatform](pop.parent)
  let eglDpy = wp.eglDpy
  if eglDpy == nil: return
  let surf = cast[pointer](pop.eglSurf)
  discard wp.libs.egl.eglSwapBuffers(eglDpy, surf)
