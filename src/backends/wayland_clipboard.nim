## Wayland wl_data_device Clipboard (selection source/offer) + wp_cursor_shape.
## Layer 3 (backends): imports wayland_abi (platform type + wlM), contracts/style, std/* ONLY.
##
## Clipboard ownership follows the protocol: setText creates a wl_data_source,
## offers text/plain, and calls set_selection; the compositor later asks this
## client to serve bytes through the source `send` event (handled during the
## normal poll/dispatch loop in pollEvents). getText receives the current
## selection offer's preferred text mime over a pipe. When no data device was
## advertised, behavior falls back to the in-process clipText cache.
## Cursor shapes use wp_cursor_shape_manager_v1 when advertised.

import std/posix/posix
import contracts/[i18n_types, os_types, style]
import ./[wayland_abi, wayland_clipboard_pipe, wayland_descriptors]
export wayland_clipboard_pipe

proc ensureWlDataDevice*(wp: WaylandPlatform)

proc wlBindDataManager*(wp: WaylandPlatform; name, ver: uint32) =
  let v = min(ver, 3'u32)
  let mgr = wp.libs.wl.ifaceDataDeviceManager
  let mgrName = if mgr == nil: cstring("") else: cast[cstring](mgr.name)
  var args = [wlArgU(name), wlArgS(mgrName), wlArgU(v), wlArgP(cast[pointer](nil))]
  let reg = wp.reg
  if reg == nil: return
  wp.dataManager = wp.wlMarshal(reg, WlRegistryBind, cast[WlInterfacePtr](mgr), v, 0'u32, addr args[0])
  ensureWlDataDevice(wp)

proc wlBindCursorManager*(wp: WaylandPlatform; name, ver: uint32) =
  let v = min(ver, 1'u32)
  let mgr = wp.libs.cursor.ifaceCursorManager
  let mgrName = if mgr == nil: cstring("") else: cast[cstring](mgr.name)
  var args = [wlArgU(name), wlArgS(mgrName), wlArgU(v), wlArgP(cast[pointer](nil))]
  let reg = wp.reg
  if reg == nil: return
  wp.cursorManager = wp.wlMarshal(reg, WlRegistryBind, cast[WlInterfacePtr](mgr), v, 0'u32, addr args[0])
  ensureWlDataDevice(wp)

proc onWlDataOffer(data, dev, offer: pointer) {.cdecl.} =
  discard dev
  let wp = cast[WaylandPlatform](data)
  if wp == nil or offer == nil: return
  wp.pendingOffer = offer
  wp.pendingMimes.setLen(0)
  wp.dataOfferL = WlDataOfferListener(
    offer: proc (d, o: pointer; mime: cstring) {.cdecl.} =
      let w2 = cast[WaylandPlatform](d)
      if w2 == nil: return
      if o == w2.pendingOffer: w2.pendingMimes.add($mime)
      elif o == w2.selectionOffer: w2.offeredMimes.add($mime)
      elif o == w2.dndOffer: w2.dndMimes.add($mime),
    sourceActions: proc (d, o: pointer; actions: uint32) {.cdecl.} = discard (d, o, actions),
    action: proc (d, o: pointer; act: uint32) {.cdecl.} = discard (d, o, act))
  discard wp.libs.wl.wlAddListener(offer, addr wp.dataOfferL, cast[pointer](wp))

proc onWlDataSelection(data, dev, offer: pointer) {.cdecl.} =
  discard dev
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  let oldOffer = wp.selectionOffer
  wp.selectionOffer = offer
  if offer == wp.pendingOffer and offer != nil:
    wp.offeredMimes = wp.pendingMimes
    wp.pendingMimes.setLen(0)
    wp.pendingOffer = cast[pointer](nil)
  else:
    wp.offeredMimes.setLen(0)
  if oldOffer != nil and oldOffer != offer:
    wp.libs.wl.wlProxyDestroy(oldOffer)
  if oldOffer != offer:
    wp.clipFetchedOffer = cast[pointer](nil)
    if wp.offerReadActive and not wp.offerReadForDrop:
      cancelOfferRead(wp)
  if offer != nil:
    let mime = pickWlClipboardMime(wp.offeredMimes)
    if mime.len > 0: discard startOfferRead(wp, offer, mime, false)

proc acceptDndOffer(wp: WaylandPlatform) {.gcsafe, raises: [].} =
  if wp == nil: return
  let dnd = wp.dndOffer
  if dnd == nil: return
  let mime = pickWlDndMime(wp.dndMimes)
  var mimeVar = mime
  let mimePtr = if mime.len > 0: cast[pointer](toCString(mimeVar)) else: cast[pointer](nil)
  var args = [wlArgU(wp.dndSerial), WlArgument(raw: cast[uint64](mimePtr))]
  let ver = wp.libs.wl.wlProxyVersion(dnd)
  discard wp.wlMarshal(dnd, WlDataOfferAccept,
                 wp.libs.wl.ifaceDataOffer, ver, 0'u32, addr args[0])
  if mime.len > 0 and ver >= 3'u32:
    var actArgs = [wlArgU(3'u32), wlArgU(1'u32)] ## copy|move, preferred=copy
    discard wp.wlMarshal(dnd, WlDataOfferSetActions,
                   wp.libs.wl.ifaceDataOffer, ver, 0'u32, addr actArgs[0])

proc onWlDndEnter(data, dev: pointer; ser: uint32; surf: pointer; x, y: int32; offer: pointer) {.cdecl.} =
  discard (dev, surf)
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  let oldOffer = wp.dndOffer
  if oldOffer != nil and oldOffer != offer and oldOffer != wp.selectionOffer:
    wp.libs.wl.wlProxyDestroy(oldOffer)
  wp.dndOffer = offer
  wp.dndSerial = ser
  wp.dndX = float32(x) / 256.0'f32
  wp.dndY = float32(y) / 256.0'f32
  if offer == wp.pendingOffer and offer != nil:
    wp.dndMimes = wp.pendingMimes
    wp.pendingMimes.setLen(0)
    wp.pendingOffer = cast[pointer](nil)
  else:
    wp.dndMimes.setLen(0)
  acceptDndOffer(wp)

proc onWlDndMotion(data, dev: pointer; tm: uint32; x, y: int32) {.cdecl.} =
  discard (dev, tm)
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  wp.dndX = float32(x) / 256.0'f32
  wp.dndY = float32(y) / 256.0'f32
  acceptDndOffer(wp)

proc onWlDndLeave(data, dev: pointer) {.cdecl.} =
  discard dev
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  let oldOffer = wp.dndOffer
  if oldOffer != nil and oldOffer != wp.selectionOffer:
    wp.libs.wl.wlProxyDestroy(oldOffer)
  wp.dndOffer = cast[pointer](nil)
  wp.dndMimes.setLen(0)

proc onWlDndDrop(data, dev: pointer) {.cdecl.} =
  discard dev
  let wp = cast[WaylandPlatform](data)
  if wp == nil: return
  let offer = wp.dndOffer
  if offer == nil: return
  let mime = pickWlDndMime(wp.dndMimes)
  wp.dndOffer = cast[pointer](nil)
  if mime.len > 0 and startOfferRead(wp, offer, mime, true):
    wp.pendingDropOffer = offer
    wp.pendingDropX = wp.dndX
    wp.pendingDropY = wp.dndY
    return
  finishDndOffer(wp, offer)
  wp.dndMimes.setLen(0)

proc onWlSourceSend(data, source: pointer; mime: cstring; fd: cint) {.cdecl.} =
  discard source; discard mime
  let wp = cast[WaylandPlatform](data)
  if wp == nil:
    discard close(fd)
    return
  ## Non-blocking: queue the write; pollEvents flushes EAGAIN remainders.
  queueWlSourceSend(wp, fd, wp.clipText)

proc onWlSourceCancelled(data, source: pointer) {.cdecl.} =
  let wp = cast[WaylandPlatform](data)
  if wp != nil and wp.clipSource == source:
    wp.clipSource = cast[pointer](nil)

proc ensureWlDataDevice*(wp: WaylandPlatform) =
  if wp == nil: return
  let dm = wp.dataManager
  let seat = wp.seat
  if dm != nil and wp.dataDevice == nil and seat != nil:
    wp.dataDevL = WlDataDeviceListener(
      dataOffer: onWlDataOffer,
      enter: onWlDndEnter,
      leave: onWlDndLeave,
      motion: onWlDndMotion,
      drop: onWlDndDrop,
      selection: onWlDataSelection)
    var args = [wlArgP(cast[pointer](nil)), wlArgP(seat)] # signature "on": new_id placeholder first
    let devIface = wp.libs.wl.ifaceDataDevice
    let dmVer = wp.libs.wl.wlProxyVersion(dm)
    wp.dataDevice = wp.wlMarshal(dm, WlDataDeviceManagerGetDataDevice,
                           devIface, dmVer, 0'u32, addr args[0])
    let dev = wp.dataDevice
    if dev != nil:
      discard wp.libs.wl.wlAddListener(dev, addr wp.dataDevL, cast[pointer](wp))
  let cm = wp.cursorManager
  let ptrObj = wp.pointerObj
  if cm != nil and wp.cursorDevice == nil and ptrObj != nil:
    var args = [wlArgP(cast[pointer](nil)), wlArgP(ptrObj)] # signature "no": new_id placeholder first
    let cdIface = wp.libs.cursor.ifaceCursorDevice
    let cmVer = wp.libs.wl.wlProxyVersion(cm)
    wp.cursorDevice = wp.wlMarshal(cm, WpCursorShapeManagerGetPointer,
                             cdIface, cmVer, 0'u32, addr args[0])

proc syncWaylandCursor*(wp: WaylandPlatform; kind: CursorKind) =
  ## Sets the wp_cursor_shape_device_v1 shape when the hover kind changes.
  ## Window-edge hover overrides with the matching resize cursor (AUDIT T3).
  if wp == nil or wp.enterSerial == 0'u32: return
  let cursorDevice = wp.cursorDevice
  if cursorDevice == nil: return
  var effKind = kind
  if not wp.mouseDown and wp.winW > 0'i32 and wp.winH > 0'i32:
    let m = 8.0'f32
    let atTop = wp.lastY <= m
    let atBottom = wp.lastY >= float32(wp.winH) - m
    let atLeft = wp.lastX <= m
    let atRight = wp.lastX >= float32(wp.winW) - m
    if atTop and atLeft: effKind = ckResizeNWSE
    elif atTop and atRight: effKind = ckResizeNESW
    elif atBottom and atLeft: effKind = ckResizeNESW
    elif atBottom and atRight: effKind = ckResizeNWSE
    elif atLeft or atRight: effKind = ckResizeEW
    elif atTop or atBottom: effKind = ckResizeNS
  let shape =
    case effKind
    of ckText: WpCursorShapeText
    of ckPointer: WpCursorShapePointer
    of ckDefault: WpCursorShapeDefault
    of ckResizeEW: WpCursorShapeEwResize
    of ckResizeNS: WpCursorShapeNsResize
    of ckResizeNWSE: WpCursorShapeNwseResize
    of ckResizeNESW: WpCursorShapeNeswResize
    of ckGrab: WpCursorShapeGrab
    of ckGrabbing: WpCursorShapeGrabbing
    of ckNotAllowed: WpCursorShapeNotAllowed
    of ckWait: WpCursorShapeWait
    of ckCrosshair: WpCursorShapeCrosshair
    of ckMove: WpCursorShapeMove
  if shape == wp.lastCursorShape: return
  var args = [wlArgU(wp.enterSerial), wlArgU(shape)] # cursor-shape needs latest wl_pointer.enter serial
  let cdIface = wp.libs.cursor.ifaceCursorDevice
  let cdVer = wp.libs.wl.wlProxyVersion(cursorDevice)
  discard wp.wlMarshal(cursorDevice, WpCursorShapeDeviceSetShape,
                 cdIface, cdVer, 0'u32, addr args[0])
  wp.lastCursorShape = shape
  let dpy = wp.dpy
  if dpy != nil: discard wp.libs.wl.wlFlush(dpy)

proc wlClipGetFor(wp: WaylandPlatform): string {.gcsafe, raises: [].} =
  ## Non-blocking clipboard read: returns the latest cached text, progressing
  ## any in-flight async receive without dispatching/re-entering callbacks.
  if wp == nil: return ""
  pumpWlClipboard(wp)
  let selOffer = wp.selectionOffer
  let dev = wp.dataDevice
  if selOffer != nil and dev != nil:
    let mime = pickWlClipboardMime(wp.offeredMimes)
    if mime.len > 0 and not wp.offerReadActive and
       wp.clipFetchedOffer != selOffer:
      if startOfferRead(wp, selOffer, mime, false):
        pumpWlClipboard(wp)
  result = wp.clipText

proc wlClipSetFor(wp: WaylandPlatform; t: string) {.gcsafe, raises: [].} =
  if wp == nil: return
  wp.clipText = t
  let dm = wp.dataManager
  let dev = wp.dataDevice
  if dm == nil or dev == nil: return
  let oldSource = wp.clipSource
  if oldSource != nil:
    wp.libs.wl.wlProxyDestroy(oldSource)
    wp.clipSource = cast[pointer](nil)
  var createArgs = [wlArgP(cast[pointer](nil))] # signature "n": new_id placeholder
  let srcIface = wp.libs.wl.ifaceDataSource
  let dmVer = wp.libs.wl.wlProxyVersion(dm)
  let source = wp.wlMarshal(dm, WlDataDeviceManagerCreateDataSource,
                      srcIface, dmVer, 0'u32, addr createArgs[0])
  if source == nil: return
  wp.dataSrcL = WlDataSourceListener(
    target: proc (d, s: pointer; mime: cstring) {.cdecl.} = discard (d, s, mime),
    send: onWlSourceSend,
    cancelled: onWlSourceCancelled,
    dndDropPerformed: proc (d, s: pointer) {.cdecl.} = discard (d, s),
    dndFinished: proc (d, s: pointer) {.cdecl.} = discard (d, s),
    action: proc (d, s: pointer; act: uint32) {.cdecl.} = discard (d, s, act))
  discard wp.libs.wl.wlAddListener(source, addr wp.dataSrcL, cast[pointer](wp))
  var offerArgs = [wlArgS("text/plain;charset=utf-8".cstring)]
  discard wp.wlMarshal(source, WlDataSourceOffer, wp.libs.wl.ifaceDataSource,
                 wp.libs.wl.wlProxyVersion(source), 0'u32, addr offerArgs[0])
  var offerArgs2 = [wlArgS("text/plain".cstring)]
  discard wp.wlMarshal(source, WlDataSourceOffer, wp.libs.wl.ifaceDataSource,
                 wp.libs.wl.wlProxyVersion(source), 0'u32, addr offerArgs2[0])
  var selArgs = [wlArgP(source), wlArgU(wp.lastSerial)]
  let devIface = wp.libs.wl.ifaceDataDevice
  let devVer = wp.libs.wl.wlProxyVersion(dev)
  discard wp.wlMarshal(dev, WlDataDeviceSetSelection,
                 devIface, devVer, 0'u32, addr selArgs[0])
  wp.clipSource = source
  let dpy = wp.dpy
  if dpy != nil: discard wp.libs.wl.wlFlush(dpy)

proc popDroppedFiles*(wp: WaylandPlatform): seq[DropFileEvent] =
  if wp == nil: return @[]
  result = wp.pendingDrops
  wp.pendingDrops.setLen(0)

proc makeWaylandClipboardOps*(wp: WaylandPlatform): ClipboardOps =
  ## Closures capture this platform instance (no threadvar): multiple
  ## WaylandPlatform instances per thread keep independent clipboards.
  let plat = wp
  result = ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} =
      wlClipGetFor(plat),
    setText: proc (text: string) {.closure, gcsafe, raises: [].} =
      wlClipSetFor(plat, text))
