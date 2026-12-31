## Shared platform input/cursor helpers (shortcut mapping + cached hover lookup).
## Layer 3 (backends): imports contracts/* and std/strutils ONLY.

import std/strutils
import contracts/[events, nodes, style]

const
  winEdgeTop* = 1'u32
  winEdgeBottom* = 2'u32
  winEdgeLeft* = 4'u32
  winEdgeRight* = 8'u32

func winEdgeAt*(x, y, w, h: float32; margin = 8.0'f32): uint32 {.inline.} =
  ## Bitmask of window edges under the pointer (8px default band). Shared by
  ## every backend so client-side dragging/resizing behaves identically.
  result = 0'u32
  if w <= 0.0'f32 or h <= 0.0'f32: return
  if y <= margin: result = result or winEdgeTop
  if y >= h - margin: result = result or winEdgeBottom
  if x <= margin: result = result or winEdgeLeft
  if x >= w - margin: result = result or winEdgeRight

func winEdgeCursor*(edges: uint32): CursorKind {.inline.} =
  ## Resize cursor matching an edge bitmask; ckDefault when not on an edge.
  let top = (edges and winEdgeTop) != 0'u32
  let bottom = (edges and winEdgeBottom) != 0'u32
  let left = (edges and winEdgeLeft) != 0'u32
  let right = (edges and winEdgeRight) != 0'u32
  if (top and left) or (bottom and right): ckResizeNWSE
  elif (top and right) or (bottom and left): ckResizeNESW
  elif left or right: ckResizeEW
  elif top or bottom: ckResizeNS
  else: ckDefault

func inDragRegion*(nodes: openArray[InteractiveNode]; hoveredId: string;
                   x, y: float32): bool =
  ## True when (x, y) lies in a dragRegion node (custom titlebar/app bar)
  ## and not over an interactive descendant of that drag region.
  var dragIdx = -1
  for i in 0 .. nodes.high:
    let n = nodes[i]
    if not n.dragRegion: continue
    if x < n.rect.x or x > n.rect.x + n.rect.w or
       y < n.rect.y or y > n.rect.y + n.rect.h:
      continue
    dragIdx = i
    break
  if dragIdx < 0: return false
  if hoveredId.len > 0:
    let n = nodes[dragIdx]
    var hitIdx = -1
    for i in 0 .. nodes.high:
      if nodes[i].id == hoveredId:
        hitIdx = i
        break
    if hitIdx >= 0 and nodes[hitIdx].kind != nkPanel:
      var anc = nodes[hitIdx].parentId
      var steps = 0
      while anc.len > 0 and steps <= nodes.len:
        if anc == n.id: return false
        var parentIdx = -1
        for i in 0 .. nodes.high:
          if nodes[i].id == anc:
            parentIdx = i
            break
        if parentIdx < 0: break
        anc = nodes[parentIdx].parentId
        inc steps
  true

func resizedFrame*(x, y, w, h: float64; edges: uint32; dx, dy: float64;
                   minW, minH: float64): tuple[x, y, w, h: float64] {.inline.} =
  ## Pointer-tracked resize frame math in bottom-left (Cocoa) coordinates:
  ## left/bottom edges move the origin while right/top edges grow width/height.
  result = (x: x, y: y, w: w, h: h)
  if (edges and winEdgeLeft) != 0'u32:
    let nw = max(minW, w - dx)
    result.x = x + (w - nw)
    result.w = nw
  elif (edges and winEdgeRight) != 0'u32:
    result.w = max(minW, w + dx)
  if (edges and winEdgeBottom) != 0'u32:
    let nh = max(minH, h - dy)
    result.y = y + (h - nh)
    result.h = nh
  elif (edges and winEdgeTop) != 0'u32:
    result.h = max(minH, h + dy)

func shortcutAction*(ch: char; shiftDown: bool): KeyAction {.inline.} =
  ## Maps Ctrl+<letter> to the shared editing shortcut action.
  case toLowerAscii(ch)
  of 'c': return kaCopy
  of 'x': return kaCut
  of 'v': return kaPaste
  of 'a': return kaSelectAll
  of 'z': return if shiftDown: kaRedo else: kaUndo
  of 'y': return kaRedo
  else: return kaNone

func hoveredCursor*(hoveredId: string; nodes: openArray[InteractiveNode];
                    lastHoverIdx: var int): CursorKind {.inline.} =
  ## Resolves the hovered node cursor with a one-entry index cache.
  result = ckDefault
  if hoveredId.len > 0:
    if lastHoverIdx >= 0 and lastHoverIdx <= nodes.high and
       nodes[lastHoverIdx].id == hoveredId:
      result = nodes[lastHoverIdx].cursor
    else:
      lastHoverIdx = -1
      for i in 0 .. nodes.high:
        if nodes[i].id == hoveredId:
          lastHoverIdx = i
          result = nodes[i].cursor
          break
