## X11 interactive window move/resize via EWMH _NET_WM_MOVERESIZE.
## Layer 3 (backends): imports contracts/nodes, platform_x11_types and
## platform_common ONLY (split out so event dispatch and the facade can
## share it without a module cycle).

import std/math
import contracts/nodes
import ./[platform_common, platform_x11_types, x11_gl_abi]

func x11MoveResizeDirection(edges: uint32): int64 =
  ## EWMH _NET_WM_MOVERESIZE direction for an edge mask (8 = MOVE).
  let top = (edges and winEdgeTop) != 0'u32
  let bottom = (edges and winEdgeBottom) != 0'u32
  let left = (edges and winEdgeLeft) != 0'u32
  let right = (edges and winEdgeRight) != 0'u32
  if top and left: 0'i64                    # SIZE_TOPLEFT
  elif top: 1'i64                           # SIZE_TOP
  elif top and right: 2'i64                 # SIZE_TOPRIGHT
  elif right: 3'i64                         # SIZE_RIGHT
  elif bottom and right: 4'i64              # SIZE_BOTTOMRIGHT
  elif bottom: 5'i64                        # SIZE_BOTTOM
  elif bottom and left: 6'i64               # SIZE_BOTTOMLEFT
  elif left: 7'i64                          # SIZE_LEFT
  else: 8'i64                               # MOVE

proc sendNetWmMoveResize(p: X11Platform; direction: int64): bool =
  ## EWMH _NET_WM_MOVERESIZE request to the root window; the WM drives the
  ## interactive move/resize grab (works on X11 and XWayland WMs).
  if p == nil or p.dpy == nil or p.win == 0'u64: return false
  var ev = default(XEventRaw)
  ev.client = XClientMessageEv(
    evType: ClientMessageEv, display: p.dpy, window: p.win,
    messageType: xInternAtom(p.dpy, "_NET_WM_MOVERESIZE".cstring, 0),
    format: 32,
    dataL: [int64(p.pressRootX), int64(p.pressRootY), direction, 1'i64, 1'i64])
  # SubstructureRedirectMask | SubstructureNotifyMask on the root window.
  discard xSendEvent(p.dpy, p.rootWin, 0, 1_572_864'i64, addr ev)
  discard xFlush(p.dpy)
  true

proc startWindowMoveX11*(p: X11Platform): bool =
  ## Starts a WM-driven interactive move from the last button press.
  if p == nil: return false
  sendNetWmMoveResize(p, 8'i64)

proc startWindowResizeX11*(p: X11Platform; edges: uint32): bool =
  ## Starts a WM-driven interactive resize along `edges` (winEdge* bits).
  if p == nil or edges == 0'u32: return false
  sendNetWmMoveResize(p, x11MoveResizeDirection(edges))

proc x11LogicalSize*(p: X11Platform): tuple[w, h: float32] {.inline.} =
  let s = max(1.0'f32, p.dpiScale)
  (float32(p.winW) / s, float32(p.winH) / s)

proc x11EdgeAt(p: X11Platform): uint32 =
  ## Edge mask under the current pointer position in logical window coords.
  let (w, h) = x11LogicalSize(p)
  winEdgeAt(p.lastMouseX, p.lastMouseY, w, h)

proc startX11EdgeResize*(p: X11Platform): bool =
  ## Called on a left ButtonPress: consumes the press and starts a WM-driven
  ## resize when the pointer is within the 8px edge band.
  if p == nil or not p.mouseDown: return false
  let edges = x11EdgeAt(p)
  if edges == 0'u32: return false
  if not startWindowResizeX11(p, edges): return false
  p.resizing = true
  true

proc syncX11WindowControls*(p: X11Platform; hoveredId: string;
                            nodes: openArray[InteractiveNode]) =
  ## Pressing on a dragRegion (custom titlebar) starts a WM-driven move;
  ## interactive descendants keep their clicks.
  if p == nil or not p.mouseDown or p.moveStarted or p.resizing: return
  if inDragRegion(nodes, hoveredId, p.lastMouseX, p.lastMouseY):
    if startWindowMoveX11(p):
      ## The WM pointer grab consumes the release; synthesize it next poll
      ## so widgets never stay latched in a pressed state.
      p.moveStarted = true
      p.mouseDown = false
      p.grabReleasePending = true
