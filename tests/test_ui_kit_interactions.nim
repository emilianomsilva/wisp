## Interaction hooks for new kit/table behavior: motion tokens, overlay scrim,
## interactive table sort/selection/column resize.
import std/[assertions, syncio, tables]
import contracts/[animation_types, events, geometry, nodes, style, widget_types]
import core/widgets_table
import widgets/widgets

proc meas(text: string; fontSize: float32; fontWeight: int32; mono: bool): float32 =
  discard fontWeight; discard mono
  float32(text.len) * fontSize * 0.5'f32

proc main() {.raises.} =
  let th = parseThemeFromJson("""{"themeTokens":{"motionNormal":0.33,"motionSlow":0.44,"overlayScrim":{"r":1,"g":2,"b":3,"a":120}}}""", defaultDarkTheme())
  useKitTheme(th)
  var tree = uiVStack(@[uiButton("Go", id = "go"), uiDialog("dlg", title = "T", content = uiText("body"))], theme = th)
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, 500.0'f32, 400.0'f32, retained, nodes, input, evs,
                     meas, theme = th, layoutRects = addr rects)
  var btnIdx = -1; var dlgIdx = -1
  for i, n in nodes:
    if n.id == "go": btnIdx = i
    if n.id == "dlg": dlgIdx = i
  doAssert btnIdx >= 0 and dlgIdx >= 0
  doAssert nodes[btnIdx].transitions.len > 0
  doAssert abs(nodes[btnIdx].transitions[0].durationSec - 0.33'f32) < 0.001'f32
  doAssert nodes[btnIdx].styleActive.hasTransform
  doAssert nodes[dlgIdx].overlay.kind != okNone
  doAssert nodes[dlgIdx].overlay.backdropColor == Color(r: 1'u8, g: 2'u8, b: 3'u8, a: 120'u8)
  doAssert nodes[dlgIdx].transitions.len > 0
  doAssert abs(nodes[dlgIdx].transitions[0].durationSec - 0.44'f32) < 0.001'f32

  # Table interactive sort, select, column resize.
  var tblTree = table("tbl",
    @[TableColSpec(title: "Name", width: 150.0'f32, align: taLeft, sortable: true),
      TableColSpec(title: "Role", width: 150.0'f32, align: taLeft, sortable: true)],
    @[@["b", "2"], @["a", "1"]], fixedW = 300.0'f32, fixedH = 200.0'f32)
  var r2 = initRetainedStore()
  var n2: seq[InteractiveNode] = @[]
  var inp = UiInputState()
  var e2: seq[UiEvent] = @[]
  var rects2 = initTable[string, Rect]()
  reconcileAndLayout(tblTree, 300.0'f32, 200.0'f32, r2, n2, inp, e2, meas,
                     theme = th, layoutRects = addr rects2)
  doAssert n2.len == 1
  var tn = n2[0]
  inp.hoveredId = "tbl"
  # Click first column header -> ascending sort.
  inp.mouseX = tn.rect.x + 20.0'f32; inp.mouseY = tn.rect.y + 10.0'f32
  inp.mouseJustPressed = true; inp.mouseDown = true
  e2.setLen(0); updateTable(tn, inp, e2)
  doAssert tn.tableState.sortCol == 0'i32
  doAssert tn.tableState.rows[0][0] == "a"
  inp.mouseJustPressed = false; inp.mouseDown = false
  # Click first body row -> selection event.
  inp.mouseX = tn.rect.x + 20.0'f32; inp.mouseY = tn.rect.y + tn.table.headerHeight + 5.0'f32
  inp.mouseJustPressed = true; inp.mouseDown = true
  e2.setLen(0); updateTable(tn, inp, e2)
  doAssert tn.tableState.selectedRow == 0'i32
  var sawSelect = false
  for e in e2:
    if e.kind == evListSelect and e.targetId == "tbl" and e.rowIndex == 0'i32: sawSelect = true
  doAssert sawSelect
  inp.mouseJustPressed = false; inp.mouseDown = false
  # Drag boundary between column 0 and 1 -> column 0 widens.
  let oldW = tn.table.columns[0].width
  let boundaryX = tn.rect.x + 150.0'f32
  inp.mouseX = boundaryX; inp.mouseY = tn.rect.y + 10.0'f32
  inp.mouseJustPressed = true; inp.mouseDown = true
  updateTable(tn, inp, e2)
  doAssert tn.tableState.resizingCol == 0'i32
  inp.mouseJustPressed = false
  inp.mouseX = boundaryX + 40.0'f32
  updateTable(tn, inp, e2)
  doAssert tn.table.columns[0].width > oldW + 30.0'f32
  inp.mouseDown = false
  updateTable(tn, inp, e2)
  doAssert tn.tableState.resizingCol == -1'i32
  echo "test_ui_kit_interactions passed (motion, scrim, table sort/select/resize)."

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
