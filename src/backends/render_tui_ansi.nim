## ANSI SGR output + diff frames for terminal-cell buffers (truecolor/256/16).
## Layer 3 (backends): imports contracts/* and sibling render_tui_types ONLY.

import std/[math, unicode]
import contracts/geometry
import ./render_tui_types

func sameStyle(a, b: TuiCell): bool {.inline.} =
  a.fg == b.fg and a.bg == b.bg and
  a.bold == b.bold and a.italic == b.italic and
  a.underline == b.underline and a.inverse == b.inverse and
  a.dim == b.dim and a.blink == b.blink and
  a.hidden == b.hidden and a.crossedOut == b.crossedOut

func sameCell(a, b: TuiCell): bool {.inline.} =
  a.rune == b.rune and sameStyle(a, b) and
  a.continuation == b.continuation

func rgb256(c: Color): int =
  let r = int(c.r); let g = int(c.g); let b = int(c.b)
  let mx = max(r, max(g, b)); let mn = min(r, min(g, b))
  if mx - mn <= 10:
    let gray = (r + g + b + 1) div 3
    if gray < 8: return 16
    if gray > 238: return 231
    let idx = ((gray - 8) * 24 + 119) div 233
    return 232 + clamp(idx, 0, 23)
  let rr = (r * 5 + 127) div 255
  let gg = (g * 5 + 127) div 255
  let bb = (b * 5 + 127) div 255
  16 + 36 * rr + 6 * gg + bb

func ansi16(i: int): tuple[r, g, b: int] =
  case i
  of 0: (0, 0, 0)
  of 1: (128, 0, 0)
  of 2: (0, 128, 0)
  of 3: (128, 128, 0)
  of 4: (0, 0, 128)
  of 5: (128, 0, 128)
  of 6: (0, 128, 128)
  of 7: (192, 192, 192)
  of 8: (128, 128, 128)
  of 9: (255, 0, 0)
  of 10: (0, 255, 0)
  of 11: (255, 255, 0)
  of 12: (0, 0, 255)
  of 13: (255, 0, 255)
  of 14: (0, 255, 255)
  else: (255, 255, 255)

func nearest16(c: Color): int =
  var best = 0
  var bestD = high(int)
  for i in 0 .. 15:
    let p = ansi16(i)
    let dr = int(c.r) - p.r; let dg = int(c.g) - p.g; let db = int(c.b) - p.b
    let d = dr * dr * 3 + dg * dg * 6 + db * db
    if d < bestD:
      bestD = d
      best = i
  result = best

proc appendColor(sgr: var string; prefix: string; mode: TuiColorMode; c: Color) =
  if mode == tcmMono or c.a == 0'u8: return
  case mode
  of tcmTruecolor:
    sgr.add(";" & prefix & ";2;" & $int(c.r) & ";" & $int(c.g) & ";" & $int(c.b))
  of tcm256:
    sgr.add(";" & prefix & ";5;" & $rgb256(c))
  of tcm16:
    let idx = nearest16(c)
    if prefix == "38":
      if idx < 8: sgr.add(";" & $(30 + idx))
      else: sgr.add(";" & $(90 + idx - 8))
    else:
      if idx < 8: sgr.add(";" & $(40 + idx))
      else: sgr.add(";" & $(100 + idx - 8))
  of tcmMono:
    discard

proc sgrForStyle*(style: TuiStyle; mode: TuiColorMode): string =
  ## ANSI SGR sequence for a Ratatui-style TuiStyle. Colors are omitted in
  ## tcmMono (NO_COLOR) and for transparent (alpha 0) components.
  var sgr = "\e[0"
  if hasMod(style, tmBold): sgr.add(";1")
  if hasMod(style, tmDim): sgr.add(";2")
  if hasMod(style, tmItalic): sgr.add(";3")
  if hasMod(style, tmUnderline): sgr.add(";4")
  if hasMod(style, tmBlink): sgr.add(";5")
  if hasMod(style, tmReverse): sgr.add(";7")
  if hasMod(style, tmHidden): sgr.add(";8")
  if hasMod(style, tmCrossedOut): sgr.add(";9")
  appendColor(sgr, "38", mode, style.fg)
  appendColor(sgr, "48", mode, style.bg)
  sgr.add("m")
  result = sgr

proc sgrFor(c: TuiCell; mode: TuiColorMode): string =
  sgrForStyle(styleFromCell(c), mode)

proc appendCellRune(s: var string; c: TuiCell) =
  if c.continuation: return
  if c.rune.int32 > 0'i32 and c.rune.int32 != 32'i32:
    s.add($c.rune)
  else:
    s.add(" ")

proc renderTuiBufferAnsiMode*(buf: TuiBuffer; mode: TuiColorMode): string =
  ## Full-screen ANSI frame: home + SGR runs + reset (cursor hidden by caller).
  result = "\e[H"
  var cur = TuiCell()
  var have = false
  var y = 0'i32
  while y < buf.rows:
    if y > 0'i32: result.add("\r\n")
    var x = 0'i32
    while x < buf.cols:
      let c = buf.cells[tuiCellIndex(buf, x, y)]
      if c.continuation:
        inc x
        continue
      if not have or not sameStyle(c, cur):
        result.add(sgrFor(c, mode))
        cur = c; have = true
      appendCellRune(result, c)
      inc x
    inc y
  result.add("\e[0m")

proc renderTuiBufferAnsi*(buf: TuiBuffer; truecolor = true): string =
  renderTuiBufferAnsiMode(buf, if truecolor: tcmTruecolor else: tcm256)

proc diffBuffers(prev, next: TuiBuffer; mode: TuiColorMode): string =
  result = ""
  var y = 0'i32
  while y < next.rows:
    var first = next.cols
    var last = -1'i32
    var x = 0'i32
    while x < next.cols:
      let idx = tuiCellIndex(next, x, y)
      if not sameCell(prev.cells[idx], next.cells[idx]):
        if x < first: first = x
        last = x
      inc x
    if last >= 0'i32:
      if next.cells[tuiCellIndex(next, first, y)].continuation and first > 0'i32:
        dec first
      if first > 0'i32 and next.cells[tuiCellIndex(next, first - 1'i32, y)].continuation:
        dec first
      if last + 1'i32 < next.cols and next.cells[tuiCellIndex(next, last + 1'i32, y)].continuation:
        inc last
      if first < next.cols and runeWidth(next.cells[tuiCellIndex(next, first, y)].rune) == 2'i32 and
         first + 1'i32 < next.cols and next.cells[tuiCellIndex(next, first + 1'i32, y)].continuation:
        if last < first + 1'i32: last = first + 1'i32
      result.add("\e[" & $(y + 1'i32) & ";" & $(first + 1'i32) & "H")
      var cur = TuiCell()
      var have = false
      x = first
      while x <= last and x < next.cols:
        let c = next.cells[tuiCellIndex(next, x, y)]
        if c.continuation:
          inc x
          continue
        if not have or not sameStyle(c, cur):
          result.add(sgrFor(c, mode))
          cur = c; have = true
        appendCellRune(result, c)
        inc x
    inc y
  if result.len > 0: result.add("\e[0m")

proc renderTuiBufferDiff*(state: var TuiDiffState; next: TuiBuffer;
                          mode = tcmTruecolor): string =
  ## Stateful frame diff: first frame/full resize emits a full frame; later
  ## frames emit only changed row slices with absolute cursor positioning.
  if not state.valid or state.prev.cols != next.cols or state.prev.rows != next.rows:
    state.prev = next
    state.valid = true
    result = renderTuiBufferAnsiMode(next, mode)
  else:
    result = diffBuffers(state.prev, next, mode)
    state.prev = next
  state.lastBytes = result.len

proc renderTuiBufferAnsiDiff*(prev, next: TuiBuffer; mode = tcmTruecolor): string =
  ## Pure diff helper (same size required; returns "" when identical).
  if prev.cols != next.cols or prev.rows != next.rows:
    return renderTuiBufferAnsiMode(next, mode)
  diffBuffers(prev, next, mode)
