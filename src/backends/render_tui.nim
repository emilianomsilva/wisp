## Pure terminal-cell renderer: converts DrawCmd streams into a cell grid with
## box-drawing junctions, Unicode width, simulated text attributes and ANSI
## output (truecolor/256/16 colors, full frames or stateful diff frames).
## Layer 3 (backends): imports contracts/*, std/* and sibling modules ONLY.

import std/[math, unicode]
import contracts/[draw_cmd, geometry, style]
import ./render_tui_types
export render_tui_types
import ./render_tui_ansi
export render_tui_ansi

const
  BoxU = 1'u8
  BoxD = 2'u8
  BoxL = 4'u8
  BoxR = 8'u8

proc fillCellBg(buf: var TuiBuffer; x, y: int32; bg: Color) {.inline.} =
  if x < 0'i32 or y < 0'i32 or x >= buf.cols or y >= buf.rows: return
  let idx = tuiCellIndex(buf, x, y)
  if bg.a >= 250'u8:
    buf.cells[idx] = TuiCell(rune: Rune(' '), fg: buf.cells[idx].fg, bg: bg)
  else:
    buf.cells[idx].bg = bg
    if buf.cells[idx].rune.int32 == 0'i32 and not buf.cells[idx].continuation:
      buf.cells[idx].rune = Rune(' ')

proc cellRect(r: Rect; cols, rows: int32): tuple[x0, y0, x1, y1: int32] =
  let x0 = int32(floor(r.x / TuiCellW))
  let y0 = int32(floor(r.y / TuiCellH))
  let x1 = int32(ceil((r.x + r.w) / TuiCellW))
  let y1 = int32(ceil((r.y + r.h) / TuiCellH))
  (max(0'i32, x0), max(0'i32, y0), min(cols, x1), min(rows, y1))

proc boxRuneForMask(mask: uint8): Rune =
  case mask
  of 3'u8, 1'u8, 2'u8: Rune(0x2502)    # │
  of 12'u8, 4'u8, 8'u8: Rune(0x2500)   # ─
  of 10'u8: Rune(0x250C)               # ┌ D|R
  of 6'u8: Rune(0x2510)                # ┐ D|L
  of 9'u8: Rune(0x2514)                # └ U|R
  of 5'u8: Rune(0x2518)                # ┘ U|L
  of 11'u8: Rune(0x251C)               # ├ U|D|R
  of 7'u8: Rune(0x2524)                # ┤ U|D|L
  of 14'u8: Rune(0x252C)               # ┬ D|L|R
  of 13'u8: Rune(0x2534)               # ┴ U|L|R
  of 15'u8: Rune(0x253C)               # ┼
  else: Rune(0x2500)

proc flushBoxes(buf: var TuiBuffer) =
  for i in 0 ..< buf.cells.len:
    if buf.cells[i].boxMask != 0'u8 and
       (buf.cells[i].rune.int32 == 0'i32 or buf.cells[i].rune.int32 == 32'i32):
      buf.cells[i].rune = boxRuneForMask(buf.cells[i].boxMask)
      buf.cells[i].boxMask = 0'u8

proc addBorderCell(buf: var TuiBuffer; x, y: int32; bits: uint8; fg: Color;
                   clipX0, clipY0, clipX1, clipY1: int32) {.inline.} =
  if x < clipX0 or y < clipY0 or x >= clipX1 or y >= clipY1: return
  if x < 0'i32 or y < 0'i32 or x >= buf.cols or y >= buf.rows: return
  let idx = tuiCellIndex(buf, x, y)
  if buf.cells[idx].continuation: return
  var c = buf.cells[idx]
  if c.rune.int32 != 0'i32 and c.rune.int32 != 32'i32: return
  c.boxMask = c.boxMask or bits
  c.fg = fg
  if c.rune.int32 == 0'i32: c.rune = Rune(' ')
  buf.cells[idx] = c

proc drawRectBorder(buf: var TuiBuffer; cmd: DrawCmd;
                    cr: tuple[x0, y0, x1, y1: int32];
                    clipX0, clipY0, clipX1, clipY1: int32) =
  let w = cr.x1 - cr.x0
  let h = cr.y1 - cr.y0
  if w <= 0'i32 or h <= 0'i32: return
  let bc = if cmd.borderColor.a > 8'u8: cmd.borderColor else: cmd.fillColor
  if h == 1'i32:
    var x = max(cr.x0, clipX0)
    while x < min(cr.x1, clipX1):
      var bits = 0'u8
      if x > cr.x0: bits = bits or BoxL
      if x < cr.x1 - 1'i32: bits = bits or BoxR
      if bits == 0'u8: bits = BoxL or BoxR
      addBorderCell(buf, x, cr.y0, bits, bc, clipX0, clipY0, clipX1, clipY1)
      inc x
    return
  if w == 1'i32:
    var y = max(cr.y0, clipY0)
    while y < min(cr.y1, clipY1):
      addBorderCell(buf, cr.x0, y, BoxU or BoxD, bc, clipX0, clipY0, clipX1, clipY1)
      inc y
    return
  if cr.y0 >= clipY0 and cr.y0 < clipY1:
    var x = max(cr.x0, clipX0)
    while x < min(cr.x1, clipX1):
      var bits = BoxL or BoxR
      if x == cr.x0: bits = BoxR or BoxD
      elif x == cr.x1 - 1'i32: bits = BoxL or BoxD
      addBorderCell(buf, x, cr.y0, bits, bc, clipX0, clipY0, clipX1, clipY1)
      inc x
  let by = cr.y1 - 1'i32
  if by >= clipY0 and by < clipY1:
    var x = max(cr.x0, clipX0)
    while x < min(cr.x1, clipX1):
      var bits = BoxL or BoxR
      if x == cr.x0: bits = BoxR or BoxU
      elif x == cr.x1 - 1'i32: bits = BoxL or BoxU
      addBorderCell(buf, x, by, bits, bc, clipX0, clipY0, clipX1, clipY1)
      inc x
  var y = max(cr.y0 + 1'i32, clipY0)
  while y < min(by, clipY1):
    if cr.x0 >= clipX0 and cr.x0 < clipX1:
      addBorderCell(buf, cr.x0, y, BoxU or BoxD, bc, clipX0, clipY0, clipX1, clipY1)
    let rx = cr.x1 - 1'i32
    if rx >= clipX0 and rx < clipX1:
      addBorderCell(buf, rx, y, BoxU or BoxD, bc, clipX0, clipY0, clipX1, clipY1)
    inc y

proc drawTextCmd(buf: var TuiBuffer; cmd: DrawCmd; clearColor: Color;
                 clipX0, clipY0, clipX1, clipY1: int32) =
  let ty = int32(floor(cmd.y / TuiCellH))
  var x = int32(floor(cmd.x / TuiCellW))
  let fg = if cmd.color.a > 8'u8: cmd.color else: clearColor
  var mods: TuiModifiers = 0'u32
  if cmd.fontWeight >= 600'i32: mods = mods or modBit(tmBold)
  if cmd.dim: mods = mods or modBit(tmDim)
  if cmd.italic: mods = mods or modBit(tmItalic)
  if cmd.underline: mods = mods or modBit(tmUnderline)
  if cmd.inverse: mods = mods or modBit(tmReverse)
  if cmd.strikethrough: mods = mods or modBit(tmCrossedOut)
  for r in runes(cmd.text):
    let w = runeWidth(r)
    if w == 0'i32: continue
    if x >= clipX0 and ty >= clipY0 and x < clipX1 and ty < clipY1:
      let bg = buf.cells[tuiCellIndex(buf, x, ty)].bg
      putStyledRune(buf, x, ty, r, TuiStyle(fg: fg, bg: bg, modifiers: mods))
    x += w
    if x >= clipX1: break

proc renderCmdsToTuiBuffer*(cmds: openArray[DrawCmd]; cols, rows: int32;
                            clearColor: Color): TuiBuffer =
  result = initTuiBuffer(cols, rows, clearColor)
  var clipX0 = 0'i32; var clipY0 = 0'i32
  var clipX1 = cols; var clipY1 = rows
  var clipStack = newSeq[tuple[x0, y0, x1, y1: int32]](32)
  var clipDepth = 0
  for cmd in cmds:
    case cmd.kind
    of cmdClipPush:
      if clipDepth < 32:
        clipStack[clipDepth] = (clipX0, clipY0, clipX1, clipY1)
        inc clipDepth
      let cr = cellRect(cmd.clipRect, cols, rows)
      clipX0 = max(clipX0, cr.x0); clipY0 = max(clipY0, cr.y0)
      clipX1 = min(clipX1, cr.x1); clipY1 = min(clipY1, cr.y1)
    of cmdClipPop:
      if clipDepth > 0:
        dec clipDepth
        let st = clipStack[clipDepth]
        clipX0 = st.x0; clipY0 = st.y0; clipX1 = st.x1; clipY1 = st.y1
    of cmdRect:
      if not cmd.isTextDecoration:
        let cr = cellRect(cmd.rect, cols, rows)
        let fill = cmd.fillColor
        if fill.a > 8'u8:
          var y = max(cr.y0, clipY0)
          while y < min(cr.y1, clipY1):
            var x = max(cr.x0, clipX0)
            while x < min(cr.x1, clipX1):
              result.fillCellBg(x, y, fill)
              inc x
            inc y
        if cmd.borderWidth > 0.0'f32 and cmd.borderColor.a > 8'u8:
          drawRectBorder(result, cmd, cr, clipX0, clipY0, clipX1, clipY1)
    of cmdGradient:
      let cr = cellRect(cmd.gradRect, cols, rows)
      let c = if cmd.gradient.stops.len > 0: cmd.gradient.stops[0].color else: clearColor
      var y = max(cr.y0, clipY0)
      while y < min(cr.y1, clipY1):
        var x = max(cr.x0, clipX0)
        while x < min(cr.x1, clipX1):
          result.fillCellBg(x, y, c)
          inc x
        inc y
    of cmdImage:
      let cr = cellRect(cmd.imageRect, cols, rows)
      let c = cmd.tint
      var y = max(cr.y0, clipY0)
      while y < min(cr.y1, clipY1):
        var x = max(cr.x0, clipX0)
        while x < min(cr.x1, clipX1):
          if (int(x) + int(y)) mod 2 == 0:
            let bg = result.cells[tuiCellIndex(result, x, y)].bg
            putStyledRune(result, x, y, Rune(0x2592), TuiStyle(fg: c, bg: bg, modifiers: 0'u32))
          inc x
        inc y
    of cmdText:
      drawTextCmd(result, cmd, clearColor, clipX0, clipY0, clipX1, clipY1)
    of cmdShadow, cmdPath, cmdLayerPush, cmdLayerPop:
      discard
  flushBoxes(result)

proc renderCmdsToTuiAnsiMode*(cmds: openArray[DrawCmd]; cols, rows: int32;
                              clearColor: Color; mode: TuiColorMode): string =
  let buf = renderCmdsToTuiBuffer(cmds, cols, rows, clearColor)
  renderTuiBufferAnsiMode(buf, mode)

proc renderCmdsToTuiAnsi*(cmds: openArray[DrawCmd]; cols, rows: int32;
                          clearColor: Color; truecolor = true): string =
  renderCmdsToTuiAnsiMode(cmds, cols, rows, clearColor,
    if truecolor: tcmTruecolor else: tcm256)

proc tuiBufferLines*(buf: TuiBuffer): seq[string] =
  ## Plain-text rows of a rendered buffer (wide continuations skipped).
  result = @[]
  var y = 0'i32
  while y < buf.rows:
    var line = ""
    var x = 0'i32
    while x < buf.cols:
      let c = buf.cells[tuiCellIndex(buf, x, y)]
      if not c.continuation:
        if c.rune.int32 == 0'i32: line.add(" ") else: line.add($c.rune)
      inc x
    result.add(line)
    inc y
