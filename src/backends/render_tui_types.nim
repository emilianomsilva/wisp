## Shared terminal-cell types and Ratatui-style style primitives for the TUI
## renderer. Layer 3 (backends): imports contracts/* and std/unicode ONLY.

import std/unicode
import contracts/geometry

const
  TuiCellW* = 8.0'f32   ## logical px per terminal cell column
  TuiCellH* = 16.0'f32  ## logical px per terminal cell row

type
  TuiColorMode* = enum
    tcmTruecolor
    tcm256
    tcm16
    tcmMono ## NO_COLOR: emit attributes only, no colors

  TuiModifier* = enum ## Terminal text attributes (Ratatui Modifier-like)
    tmBold
    tmDim
    tmItalic
    tmUnderline
    tmBlink
    tmReverse
    tmHidden
    tmCrossedOut

  TuiModifiers* = uint32 ## bitset of `TuiModifier` values

  TuiStyle* = object
    fg*: Color
    bg*: Color
    modifiers*: TuiModifiers

  TuiCell* = object
    rune*: Rune
    fg*: Color
    bg*: Color
    bold*: bool
    italic*: bool
    underline*: bool
    inverse*: bool
    dim*: bool
    blink*: bool
    hidden*: bool
    crossedOut*: bool
    boxMask*: uint8      ## pending box-drawing connection bits (U=1,D=2,L=4,R=8)
    continuation*: bool  ## second column of a wide rune

  TuiBuffer* = object
    cols*, rows*: int32
    cells*: seq[TuiCell]

  TuiDiffState* = object
    prev*: TuiBuffer
    valid*: bool
    lastBytes*: int

proc modBit*(m: TuiModifier): TuiModifiers =
  case m
  of tmBold: 1'u32
  of tmDim: 2'u32
  of tmItalic: 4'u32
  of tmUnderline: 8'u32
  of tmBlink: 16'u32
  of tmReverse: 32'u32
  of tmHidden: 64'u32
  of tmCrossedOut: 128'u32

proc tuiStyle*(fg: Color = Color(); bg: Color = Color();
               modifiers: TuiModifiers = 0'u32): TuiStyle =
  TuiStyle(fg: fg, bg: bg, modifiers: modifiers)

proc withFg*(style: TuiStyle; fg: Color): TuiStyle =
  result = style
  result.fg = fg

proc withBg*(style: TuiStyle; bg: Color): TuiStyle =
  result = style
  result.bg = bg

proc withMods*(style: TuiStyle; mods: openArray[TuiModifier]): TuiStyle =
  result = style
  for i in 0 ..< mods.len:
    result.modifiers = result.modifiers or modBit(mods[i])

proc withoutMods*(style: TuiStyle; mods: openArray[TuiModifier]): TuiStyle =
  result = style
  for i in 0 ..< mods.len:
    result.modifiers = result.modifiers and (not modBit(mods[i]))

proc hasMod*(style: TuiStyle; m: TuiModifier): bool =
  (style.modifiers and modBit(m)) != 0'u32

proc patchStyle*(base, overlay: TuiStyle): TuiStyle =
  ## Ratatui-style patch: overlay colors override when non-transparent and
  ## modifiers are added (never removed).
  result = base
  if overlay.fg.a > 0'u8: result.fg = overlay.fg
  if overlay.bg.a > 0'u8: result.bg = overlay.bg
  result.modifiers = base.modifiers or overlay.modifiers

proc styleFromCell*(cell: TuiCell): TuiStyle =
  var mods: TuiModifiers = 0'u32
  if cell.bold: mods = mods or modBit(tmBold)
  if cell.dim: mods = mods or modBit(tmDim)
  if cell.italic: mods = mods or modBit(tmItalic)
  if cell.underline: mods = mods or modBit(tmUnderline)
  if cell.blink: mods = mods or modBit(tmBlink)
  if cell.inverse: mods = mods or modBit(tmReverse)
  if cell.hidden: mods = mods or modBit(tmHidden)
  if cell.crossedOut: mods = mods or modBit(tmCrossedOut)
  TuiStyle(fg: cell.fg, bg: cell.bg, modifiers: mods)

proc applyStyle*(cell: var TuiCell; style: TuiStyle) =
  ## Replace cell style: colors with alpha 0 keep the existing value; modifier
  ## flags come from `style` exactly.
  if style.fg.a > 0'u8: cell.fg = style.fg
  if style.bg.a > 0'u8: cell.bg = style.bg
  cell.bold = hasMod(style, tmBold)
  cell.dim = hasMod(style, tmDim)
  cell.italic = hasMod(style, tmItalic)
  cell.underline = hasMod(style, tmUnderline)
  cell.blink = hasMod(style, tmBlink)
  cell.inverse = hasMod(style, tmReverse)
  cell.hidden = hasMod(style, tmHidden)
  cell.crossedOut = hasMod(style, tmCrossedOut)

proc applyStylePatch*(cell: var TuiCell; style: TuiStyle) =
  ## Add overlay attributes without clearing existing modifiers.
  if style.fg.a > 0'u8: cell.fg = style.fg
  if style.bg.a > 0'u8: cell.bg = style.bg
  if hasMod(style, tmBold): cell.bold = true
  if hasMod(style, tmDim): cell.dim = true
  if hasMod(style, tmItalic): cell.italic = true
  if hasMod(style, tmUnderline): cell.underline = true
  if hasMod(style, tmBlink): cell.blink = true
  if hasMod(style, tmReverse): cell.inverse = true
  if hasMod(style, tmHidden): cell.hidden = true
  if hasMod(style, tmCrossedOut): cell.crossedOut = true

proc initTuiBuffer*(cols, rows: int32; clearColor: Color): TuiBuffer =
  let c = max(1'i32, cols)
  let r = max(1'i32, rows)
  let n = int(c * r)
  var cells = newSeq[TuiCell](n)
  var i = 0
  while i < n:
    cells[i] = TuiCell(rune: Rune(' '), fg: clearColor, bg: clearColor)
    inc i
  result = TuiBuffer(cols: c, rows: r, cells: cells)

proc tuiCellIndex*(buf: TuiBuffer; x, y: int32): int {.inline.} =
  int(y) * int(buf.cols) + int(x)

proc runeWidth*(r: Rune): int32 =
  ## Approximate terminal display width (0 combining/zero-width, 2 wide/emoji).
  let cp = r.int32
  if cp <= 0'i32: return 1
  if cp == 0x200B'i32 or cp == 0x200C'i32 or cp == 0x200D'i32 or
     cp == 0xFEFF'i32 or cp == 0x2060'i32: return 0
  if (cp >= 0x0300'i32 and cp <= 0x036F'i32) or
     (cp >= 0x0483'i32 and cp <= 0x0489'i32) or
     (cp >= 0x0591'i32 and cp <= 0x05BD'i32) or
     (cp >= 0x0610'i32 and cp <= 0x061A'i32) or
     (cp >= 0x064B'i32 and cp <= 0x065F'i32) or
     (cp >= 0x0670'i32 and cp <= 0x0670'i32) or
     (cp >= 0x06D6'i32 and cp <= 0x06DC'i32) or
     (cp >= 0x0700'i32 and cp <= 0x070F'i32) or
     (cp >= 0x1AB0'i32 and cp <= 0x1AFF'i32) or
     (cp >= 0x1DC0'i32 and cp <= 0x1DFF'i32) or
     (cp >= 0x20D0'i32 and cp <= 0x20FF'i32) or
     (cp >= 0xFE20'i32 and cp <= 0xFE2F'i32): return 0
  if (cp >= 0x1100'i32 and cp <= 0x115F'i32) or
     (cp >= 0x2329'i32 and cp <= 0x232A'i32) or
     (cp >= 0x2E80'i32 and cp <= 0x303E'i32) or
     (cp >= 0x3041'i32 and cp <= 0x33FF'i32) or
     (cp >= 0x3400'i32 and cp <= 0x4DBF'i32) or
     (cp >= 0x4E00'i32 and cp <= 0xA4CF'i32) or
     (cp >= 0xAC00'i32 and cp <= 0xD7A3'i32) or
     (cp >= 0xF900'i32 and cp <= 0xFAFF'i32) or
     (cp >= 0xFE30'i32 and cp <= 0xFE4F'i32) or
     (cp >= 0xFF00'i32 and cp <= 0xFF60'i32) or
     (cp >= 0xFFE0'i32 and cp <= 0xFFE6'i32) or
     (cp >= 0x1F300'i32 and cp <= 0x1FAFF'i32) or
     (cp >= 0x20000'i32 and cp <= 0x3FFFD'i32): return 2
  result = 1

proc clearWideNeighbors*(buf: var TuiBuffer; x, y: int32) =
  let idx = tuiCellIndex(buf, x, y)
  let old = buf.cells[idx]
  if old.continuation:
    if x > 0'i32:
      let li = idx - 1
      if not buf.cells[li].continuation:
        buf.cells[li].rune = Rune(' ')
  elif old.rune.int32 > 0'i32 and runeWidth(old.rune) == 2'i32 and
       x + 1'i32 < buf.cols:
    let ri = idx + 1
    if buf.cells[ri].continuation:
      buf.cells[ri].continuation = false
      buf.cells[ri].rune = Rune(' ')

proc putStyledRune*(buf: var TuiBuffer; x, y: int32; r: Rune; style: TuiStyle) =
  ## Write one rune into the cell grid using a TuiStyle (wide runes reserve a
  ## continuation cell).
  if x < 0'i32 or y < 0'i32 or x >= buf.cols or y >= buf.rows: return
  clearWideNeighbors(buf, x, y)
  let idx = tuiCellIndex(buf, x, y)
  var cell = TuiCell(rune: r, fg: style.fg, bg: style.bg)
  applyStyle(cell, style)
  buf.cells[idx] = cell
  if runeWidth(r) == 2'i32 and x + 1'i32 < buf.cols:
    var cont = cell
    cont.rune = Rune(0)
    cont.continuation = true
    buf.cells[idx + 1] = cont

proc writeStyledText*(buf: var TuiBuffer; x, y: int32; text: string;
                      style: TuiStyle): int32 =
  ## Ratatui Buffer::set_string-like helper; returns the column after the text.
  var cx = x
  for r in runes(text):
    let w = runeWidth(r)
    if w == 0'i32: continue
    putStyledRune(buf, cx, y, r, style)
    cx += w
  result = cx

proc fillStyledRect*(buf: var TuiBuffer; x0, y0, x1, y1: int32;
                     style: TuiStyle) =
  ## Apply a style patch to a cell rectangle (Ratatui Buffer::set_style-like).
  var y = max(0'i32, y0)
  while y < min(buf.rows, y1):
    var x = max(0'i32, x0)
    while x < min(buf.cols, x1):
      let idx = tuiCellIndex(buf, x, y)
      if buf.cells[idx].rune.int32 == 0'i32 and not buf.cells[idx].continuation:
        buf.cells[idx].rune = Rune(' ')
      applyStylePatch(buf.cells[idx], style)
      inc x
    inc y
