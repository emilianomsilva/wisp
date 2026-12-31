## Pure TUI cell renderer test: kit layout -> DrawCmds -> ANSI cells.
import std/[assertions, os, strutils, syncio, tables, unicode]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style, typography_types]
import core/[animator, draw_builder, overlay]
import backends/[platform_tui, render_tui]
import widgets/widgets
import app/wisp_tui_runtime

proc meas(text: string; fontSize: float32; fontWeight: int32; mono: bool): float32 =
  discard fontWeight; discard mono
  float32(text.runeLen) * fontSize * 0.55'f32

proc main() {.raises.} =
  let th = defaultDarkTheme()
  useKitTheme(th)
  let tree = uiVStack(@[
    uiSection("tuiSec", "Terminal UI", @[
      uiCard("tuiCard", title = "Hello", children = @[
        uiButton("Save", id = "tuiSave", variant = bvPrimary),
        uiTextField("Name", placeholder = "Ada")
      ])
    ])
  ], theme = th)
  let w = 640'i32; let h = 320'i32
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, float32(w), float32(h), retained, nodes, input, evs,
                     meas, theme = th, layoutRects = addr rects)
  var screen = ScreenIR(title: "tui", refW1: float32(w), refH1: float32(h),
                        backgroundColor: th.bgApp, nodes: nodes)
  var overlays = initOverlays(screen)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](),
                     animator, overlays, meas, cmds, float32(w), float32(h))
  let cols = w div 8
  let rows = h div 16
  let buf = renderCmdsToTuiBuffer(cmds, cols, rows, th.bgApp)
  doAssert buf.cols == cols and buf.rows == rows
  var textFound = ""
  var nonBg = 0
  for y in 0'i32 ..< rows:
    for x in 0'i32 ..< cols:
      let c = buf.cells[int(y) * int(cols) + int(x)]
      if c.rune.int32 != 32'i32: textFound.add($c.rune)
      if c.bg != th.bgApp: inc nonBg
  doAssert textFound.replace(" ", "").find("TerminalUI") >= 0, textFound
  doAssert textFound.find("Save") >= 0, textFound
  doAssert nonBg > 10
  let ansi = renderCmdsToTuiAnsi(cmds, cols, rows, th.bgApp, truecolor = true)
  doAssert ansi.len > 100 and ansi.startsWith("\e[H")
  doAssert ansi.find("38;2;") >= 0 and ansi.endsWith("\e[0m")
  let ansi256 = renderCmdsToTuiAnsi(cmds, cols, rows, th.bgApp, truecolor = false)
  doAssert ansi256.find("38;5;") >= 0
  let bufMode = renderCmdsToTuiBuffer(cmds, cols, rows, th.bgApp)
  let ansi16 = renderTuiBufferAnsiMode(bufMode, tcm16)
  doAssert ansi16.find("38;2;") < 0 and ansi16.find("38;5;") < 0
  doAssert ansi16.startsWith("\e[H") and ansi16.endsWith("\e[0m")
  doAssert tuiBufferLines(bufMode).len == int(rows)

  # Box-drawing junctions: two 4-cell boxes sharing a vertical edge merge to ┬.
  let accent = Color(r: 100'u8, g: 160'u8, b: 240'u8, a: 255'u8)
  let borderCmds = @[
    DrawCmd(kind: cmdRect, rect: Rect(x: 0.0'f32, y: 0.0'f32, w: 32.0'f32, h: 48.0'f32),
            fillColor: Color(), borderColor: accent, borderWidth: 1.0'f32),
    DrawCmd(kind: cmdRect, rect: Rect(x: 24.0'f32, y: 0.0'f32, w: 32.0'f32, h: 48.0'f32),
            fillColor: Color(), borderColor: accent, borderWidth: 1.0'f32)
  ]
  let boxBuf = renderCmdsToTuiBuffer(borderCmds, 12, 6, th.bgApp)
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 0, 0)].rune.int32 == 0x250C'i32, "top-left ┌"
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 1, 0)].rune.int32 == 0x2500'i32, "top ─"
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 3, 0)].rune.int32 == 0x252C'i32, "shared ┬"
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 3, 1)].rune.int32 == 0x2502'i32, "shared │"
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 3, 2)].rune.int32 == 0x2534'i32, "shared ┴"
  doAssert boxBuf.cells[tuiCellIndex(boxBuf, 6, 2)].rune.int32 == 0x2518'i32, "bottom-right ┘"

  # Unicode width: wide rune occupies 2 cells with a continuation cell.
  let wideCmds = @[
    DrawCmd(kind: cmdText, x: 0.0'f32, y: 0.0'f32, lineHeight: 16.0'f32,
            text: "界A", fontSize: 14.0'f32, fontWeight: 400'i32, color: th.textMain)
  ]
  let wideBuf = renderCmdsToTuiBuffer(wideCmds, 8, 2, th.bgApp)
  doAssert wideBuf.cells[tuiCellIndex(wideBuf, 0, 0)].rune.int32 > 0x2000'i32
  doAssert wideBuf.cells[tuiCellIndex(wideBuf, 1, 0)].continuation
  doAssert wideBuf.cells[tuiCellIndex(wideBuf, 2, 0)].rune.int32 == ord('A')
  let wideAnsi = renderCmdsToTuiAnsiMode(wideCmds, 8, 2, th.bgApp, tcmTruecolor)
  doAssert wideAnsi.find("界A") >= 0

  # Stateful diff frames: idle frame is empty, one-cell change emits a slice.
  var state = TuiDiffState()
  let baseBuf = renderCmdsToTuiBuffer(borderCmds, 12, 6, th.bgApp)
  let first = renderTuiBufferDiff(state, baseBuf, tcmTruecolor)
  doAssert first.len > 20 and state.lastBytes == first.len
  let idle = renderTuiBufferDiff(state, baseBuf, tcmTruecolor)
  doAssert idle.len == 0
  var changed = renderCmdsToTuiBuffer(borderCmds, 12, 6, th.bgApp)
  changed.cells[tuiCellIndex(changed, 5, 4)].rune = Rune('X')
  changed.cells[tuiCellIndex(changed, 5, 4)].fg = th.accent
  let patch = renderTuiBufferDiff(state, changed, tcmTruecolor)
  doAssert patch.len > 0 and patch.find("X") >= 0 and patch.find("\e[5;6H") >= 0
  doAssert patch.len < first.len
  # Platform key/mouse parser: arrows, modifiers, mouse SGR, UTF-8, incomplete.
  var keyEv = TextInputEvent(); var inState = UiInputState()
  var quitReq = false; var used = 0
  var ok = parseTuiInput("\e[A", keyEv, inState, quitReq, used)
  doAssert ok and used == 3 and keyEv.keyAction == kaUp
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[1;5C", keyEv, inState, quitReq, used)
  doAssert ok and used == 6 and keyEv.keyAction == kaRight and keyEv.ctrlDown
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[Z", keyEv, inState, quitReq, used)
  doAssert ok and keyEv.keyAction == kaTab and keyEv.shiftDown
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[5~", keyEv, inState, quitReq, used)
  doAssert ok and keyEv.keyAction == kaPageUp
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[<0;12;8M", keyEv, inState, quitReq, used)
  doAssert ok and inState.mouseJustPressed and inState.mouseDown and
           inState.mouseX == 92.0'f32 and inState.mouseY == 120.0'f32
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[<0;12;8m", keyEv, inState, quitReq, used)
  doAssert ok and inState.mouseJustReleased and not inState.mouseDown
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[<64;12;8M", keyEv, inState, quitReq, used)
  doAssert ok and inState.wheelDeltaY == 1.0'f32
  keyEv = TextInputEvent()
  ok = parseTuiInput("é", keyEv, inState, quitReq, used)
  doAssert ok and used == 2 and keyEv.textInput == "é"
  keyEv = TextInputEvent()
  ok = parseTuiInput("\e[", keyEv, inState, quitReq, used)
  doAssert not ok and used == 0
  keyEv = TextInputEvent()
  ok = parseTuiInput("\x03", keyEv, inState, quitReq, used)
  doAssert ok and quitReq and keyEv.keyAction == kaEscape

  # Ratatui-style TuiStyle helpers, modifiers and NO_COLOR/mono output.
  let accent2 = Color(r: 100'u8, g: 160'u8, b: 240'u8, a: 255'u8)
  var st = tuiStyle(fg = accent2, bg = th.bgApp).withMods([tmBold, tmUnderline, tmCrossedOut])
  doAssert st.hasMod(tmUnderline) and not st.hasMod(tmDim)
  let patched: TuiStyle = patchStyle(st, tuiStyle(bg = th.bgSurface).withMods([tmDim]))
  doAssert patched.bg == th.bgSurface and patched.hasMod(tmBold) and patched.hasMod(tmDim)
  let plain = patchStyle(st, tuiStyle(fg = Color(), bg = Color(), modifiers = modBit(tmItalic)))
  doAssert plain.fg == accent2 and plain.hasMod(tmItalic)
  doAssert not withoutMods(st, [tmUnderline]).hasMod(tmUnderline)
  let sgr = sgrForStyle(st, tcmTruecolor)
  doAssert sgr.contains(";1") and sgr.contains(";4") and sgr.contains(";9") and sgr.contains("38;2;")
  let monoSgr = sgrForStyle(st, tcmMono)
  doAssert not monoSgr.contains("38;") and not monoSgr.contains("48;") and monoSgr.contains(";4")
  var mbuf = initTuiBuffer(8, 2, th.bgApp)
  doAssert writeStyledText(mbuf, 0, 0, "Hi", st) == 2
  doAssert mbuf.cells[tuiCellIndex(mbuf, 0, 0)].bold and
           mbuf.cells[tuiCellIndex(mbuf, 0, 0)].underline and
           mbuf.cells[tuiCellIndex(mbuf, 0, 0)].crossedOut
  fillStyledRect(mbuf, 0, 0, 2, 1, tuiStyle(fg = th.success).withMods([tmDim]))
  doAssert mbuf.cells[tuiCellIndex(mbuf, 0, 0)].dim and
           mbuf.cells[tuiCellIndex(mbuf, 0, 0)].fg == th.success
  let monoAnsi = renderTuiBufferAnsiMode(mbuf, tcmMono)
  doAssert not monoAnsi.contains("38;") and not monoAnsi.contains("48;") and
           monoAnsi.contains(";2") and monoAnsi.contains(";4")
  putEnv("WISP_TUI_COLOR", "")
  putEnv("NO_COLOR", "1")
  doAssert detectTuiColorMode() == tcmMono
  putEnv("NO_COLOR", "")
  # DrawCmd text attributes + decoration rect skip in TUI.
  let attrCmds = @[
    DrawCmd(kind: cmdRect, rect: Rect(x: 0.0'f32, y: 0.0'f32, w: 32.0'f32, h: 16.0'f32),
            fillColor: accent2, isTextDecoration: true),
    DrawCmd(kind: cmdText, x: 0.0'f32, y: 0.0'f32, lineHeight: 16.0'f32, text: "Ab",
            fontSize: 14.0'f32, fontWeight: 400'i32, color: th.textMain,
            underline: true, strikethrough: true, dim: true, inverse: true)
  ]
  let attrBuf = renderCmdsToTuiBuffer(attrCmds, 8, 2, th.bgApp)
  let ac = attrBuf.cells[tuiCellIndex(attrBuf, 0, 0)]
  doAssert ac.bg == th.bgApp, "text decoration rect must not paint TUI background"
  doAssert ac.rune.int32 == ord('A') and ac.underline and ac.crossedOut and
           ac.dim and ac.inverse
  let attrAnsi = renderCmdsToTuiAnsiMode(attrCmds, 8, 2, th.bgApp, tcmTruecolor)
  doAssert attrAnsi.contains(";2") and attrAnsi.contains(";4") and
           attrAnsi.contains(";7") and attrAnsi.contains(";9")

  # Rich text underline emits cmdText.underline + isTextDecoration rect; TUI
  # renders the attribute without painting the decoration rectangle.
  let richTree = richText(id = "richUl", spans = @[
      RichSpan(text: "link", color: accent2, hasColor: true, underline: true)
    ], fixedW = 240.0'f32, fixedH = 24.0'f32, theme = th)
  var rRet = initRetainedStore()
  var rNodes: seq[InteractiveNode] = @[]
  var rInput = UiInputState()
  var rEvs: seq[UiEvent] = @[]
  reconcileAndLayout(richTree, 240.0'f32, 48.0'f32, rRet, rNodes, rInput, rEvs,
                     meas, theme = th)
  var rScreen = ScreenIR(title: "rich", refW1: 240.0'f32, refH1: 48.0'f32,
                         backgroundColor: th.bgApp, nodes: rNodes)
  var rOverlays = initOverlays(rScreen)
  var rAnim = initAnimator(rScreen, rOverlays.openIds)
  var rCmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(rScreen, rInput, initTable[string, seq[string]](),
                     rAnim, rOverlays, meas, rCmds, 240.0'f32, 48.0'f32)
  var sawUlText = false
  var sawDecoRect = false
  for c in rCmds:
    if c.kind == cmdText and c.underline and c.text.contains("link"): sawUlText = true
    if c.kind == cmdRect and c.isTextDecoration: sawDecoRect = true
  doAssert sawUlText, "rich text underline must flag cmdText.underline"
  doAssert sawDecoRect, "native renderers keep the underline decoration rect"
  let richBuf = renderCmdsToTuiBuffer(rCmds, 30, 3, th.bgApp)
  var sawUlCell = false
  var paintedDeco = false
  for i in 0 ..< richBuf.cells.len:
    if richBuf.cells[i].underline: sawUlCell = true
    if richBuf.cells[i].bg == accent2: paintedDeco = true
  doAssert sawUlCell, "TUI cell carries underline modifier"
  doAssert not paintedDeco, "decoration rect skipped in TUI"
  echo "test_tui_render passed (", cols, "x", rows, " cells, ", ansi.len,
       " ANSI bytes, ", ansi256.len, " 256c, ", ansi16.len, " 16c, diff ", patch.len, "B)."

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
