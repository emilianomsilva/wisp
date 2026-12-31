## Downstream-package umbrella smoke (Phase A): `import wisp` must
## expose contracts + core engine entry points + widgets barrel with no
## backends/extractor imports, and drive a widget tree + a baked screen
## headlessly. Run as part of the contracts suite (no extra suite count).

import std/[assertions, syncio, tables, unicode]
import wisp
import ./repo_root_helper

const MainScreenJson = slurp("./fixtures/main.ssir.json")

proc umbrellaMeasurer(text: string; fontSize: float32; fontWeight: int32;
                      mono: bool): float32 =
  discard fontWeight
  discard mono
  result = float32(text.runeLen) * (fontSize * 0.5'f32)

proc testUmbrellaWidgetTree() {.raises.} =
  let root = row(id = "r1", children = @[button(id = "b1", text = "Ação")])
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  reconcileAndLayout(root, 400.0'f32, 120.0'f32, retained, nodes, input, evs, umbrellaMeasurer)
  doAssert nodes.len == 2, "umbrella widget tree must produce row+button nodes"

proc testUmbrellaBakedScreen() {.raises.} =
  var screen = parseScreenIr(MainScreenJson)
  var input = UiInputState()
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](), umbrellaMeasurer, cmds)
  ## 25 = 24 prior cmds + the itemList viewport's style shadow (WF-04 shared emitter).
  doAssert cmds.len == 25, "umbrella baked screen must produce the pinned 25 DrawCmds"


proc testUmbrellaSurface() =
  ## One live symbol per umbrella-exported module (dropping a module from
  ## src/wisp.nim must break this test, auditor E-L4).
  doAssert abs(BezierEase.x1 - 0.25'f32) < 0.001'f32        # animation_types
  doAssert DrawCmdSchemaVersionV2 == "2.0.0"                 # draw_cmd
  doAssert ord(lmFlex) == 1                                  # layout_types
  doAssert ord(spClamping) == 0                              # layout_ext_types
  doAssert ord(arButton) == 2                                # os_types (A11yRole)
  doAssert ord(btValue) == 1                                 # reactive_types (BindTarget)
  let v2 = Vec2(x: 1.0'f32, y: 2.0'f32)                       # scene_types
  doAssert v2.x == 1.0'f32
  doAssert ord(tlNim) == 0                                   # target_types
  let span = RichSpan(text: "héllo", bold: true)             # typography_types
  doAssert span.text.runeLen == 5
  discard TableSpec()                                        # contracts/widget_types
  discard VisualStyle()                                      # style
  let store = initI18nStore()                                # core/i18n
  doAssert store.activeLocale == "en-US"
  doAssert hitTest(newSeq[InteractiveNode](), 0.0'f32, 0.0'f32) == "" # core/interaction
  let field = InteractiveNode(kind: nkTextInput, text: "héllo",
                              caretRuneIdx: 2'i32, selectionAnchor: 0'i32) # core/text_input
  doAssert getSelectedText(field) == "hé"
  doAssert runeSlice("héllo", 0'i32, 2'i32) == "hé"          # core/text_utf8
  let metrics = computeVirtualListMetrics(                   # core/virtual_list
    Rect(x: 0.0'f32, y: 0.0'f32, w: 100.0'f32, h: 100.0'f32), 20.0'f32, 3'i32, 0.0'f32)
  doAssert metrics.lastIdx >= metrics.firstIdx
  doAssert sizeof(TextMeasurer) > 0                          # i18n_types

proc testThemeDetailTokens() {.raises.} =
  ## Phase 1/2: strict-JSON detail tokens flow into widget styles.
  let partial = """{"themeTokens":{"borderWidth":0.5,"borderWidthFocus":1.5,"focusRingWidth":3,"focusRingOffset":1,"spacingSm":6,"spacingMd":18,"controlHeightMd":44,"fontWeightSemiBold":650,"windowControl":{"width":28,"height":24,"iconSize":12,"borderWidth":0}}}"""
  let th = parseThemeFromJson(partial, defaultDarkTheme())
  doAssert th.borderWidth == 0.5'f32 and th.borderWidthFocus == 1.5'f32
  doAssert th.focusRingWidth == 3.0'f32 and th.focusRingOffset == 1.0'f32
  doAssert th.spacingSm == 6.0'f32 and th.spacingMd == 18.0'f32
  doAssert th.fontWeightSemiBold == 650'i32
  doAssert th.windowControl.width == 28.0'f32 and th.windowControl.height == 24.0'f32
  doAssert th.windowControl.iconSize == 12.0'f32 and th.windowControl.borderWidth == 0.0'f32
  let btn = button(id = "tokBtn", text = "Go", theme = th)
  doAssert btn.styleNormal.borderWidth == 0.5'f32
  doAssert btn.styleNormal.padding.top == 6.0'f32
  doAssert btn.styleNormal.padding.right == 18.0'f32
  doAssert btn.styleFocus.borderWidth == 1.5'f32
  doAssert btn.styleFocus.outlineWidth == 3.0'f32
  let ti = textInput(id = "tokIn", theme = th)
  doAssert ti.fixedH == 44.0'f32
  doAssert ti.styleNormal.borderWidth == 0.5'f32
  let shipped = readFile("assets/wisp_themes.json")
  let dark = parseThemeFromJson(shipped, defaultDarkTheme())
  let light = parseThemeFromJson(shipped, defaultLightTheme(), useLightKey = true)
  doAssert dark.borderWidth == 1.0'f32 and dark.windowControl.height == 22.0'f32
  doAssert dark.windowControl.iconSize == 11.0'f32 and dark.spacingLg == 24.0'f32
  doAssert light.borderWidth == 1.0'f32 and light.windowControl.width == 26.0'f32
  doAssert light.fontWeightBold == 700'i32 and light.shadowLowAlpha == 70'u8
  doAssert dark.motionFast > 0.0'f32 and dark.overlayScrim.a == 120'u8
  doAssert themePackCount() >= 15
  doAssert "catppuccin-mocha" in availableThemeIds()
  doAssert "Nord" in availableThemeFamilies()
  let mocha = themeByName("catppuccin-mocha")
  doAssert mocha.bgApp.r == 30'u8 and mocha.accent.b == 247'u8
  let latte = themeByName("catppuccin", light = true)
  doAssert latte.bgApp.r == 239'u8 and latte.border.r == 188'u8
  doAssert themeByName("does-not-exist").bgApp == defaultDarkTheme().bgApp

proc testKitSurface() {.raises.} =
  ## Phase 4: kit builds token-only widgets with scoped theme + draggable header.
  let th = defaultDarkTheme()
  useKitTheme(th)
  let b = uiButton("Save", variant = bvPrimary)
  doAssert b.id == "btn_save"
  doAssert b.styleNormal.borderWidth == th.borderWidth
  doAssert b.styleNormal.padding.right == th.spacingMd
  doAssert b.styleFocus.borderWidth == th.borderWidthFocus
  let sample = uiVStack(@[
    uiStatCard("stat1", "Users", "12,480", "active today"),
    uiSection("sec", "Profile", @[
      uiTextField("Name", placeholder = "Ada"),
      uiSelect("Role", @["Admin", "User"], 0),
      uiSwitch("Active", true),
      uiCheckbox("Notify", true),
      uiSlider("volume", 50.0'f32)
    ]),
    uiBanner("warn1", "Heads up", tone = ktnWarning),
    uiEmptyState("empty1", "Nothing here"),
    uiHStack(@[uiIconButton(ikSettings, "Settings"), uiButton("Save", variant = bvPrimary)])
  ])
  var sret = initRetainedStore()
  var snodes: seq[InteractiveNode] = @[]
  var sinp = UiInputState()
  var sevs: seq[UiEvent] = @[]
  reconcileAndLayout(sample, 640.0'f32, 480.0'f32, sret, snodes, sinp, sevs, umbrellaMeasurer)
  doAssert snodes.len > 0
  let page = uiPage(title = "Demo", content = uiVStack(@[uiButton("Go")]))
  doAssert page.children.len == 1
  doAssert page.children[0].children[0].dragRegion
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  reconcileAndLayout(page, 640.0'f32, 480.0'f32, retained, nodes, input, evs,
                     umbrellaMeasurer)
  doAssert nodes.len > 0

proc testKitExtended() {.raises.} =
  ## Phase update: semantic roles, density/motion, shortcuts and all new kit
  ## widget modules build and reconcile headlessly.
  let th = defaultDarkTheme()
  useKitTheme(th)
  doAssert kitTextStyle(th, ktrDisplay).fontSize > kitTextStyle(th, ktrBody).fontSize
  doAssert kitTextStyle(th, ktrCode).monospace
  doAssert kitMotionDuration(th, kmNormal) == th.motionNormal
  let compact = withDensity(th, true)
  doAssert compact.spacingMd < th.spacingMd
  doAssert kitIconKindByName("settings") == ikSettings
  doAssert kitIconKindByName("sun") == ikNone
  var q: ToastQueue = ToastQueue()
  addToast(q, "t1", "Saved", ktnSuccess, 1.0'f32)
  doAssert q.items.len == 1
  doAssert not stepToastQueue(q, 0.4'f32) and q.items[0].ttl < 1.0'f32
  doAssert stepToastQueue(q, 0.8'f32) and q.items.len == 0
  let narrowPage = uiPage(id = "np", title = "N", content = uiText("c"),
                          sidebar = uiText("s"), width = 500.0'f32)
  doAssert narrowPage.children[0].children[2].children[0].children.len == 1
  let widePage = uiPage(id = "wp", title = "W", content = uiText("c"),
                        sidebar = uiText("s"), width = 900.0'f32)
  doAssert widePage.children[0].children[2].children[0].children.len == 2
  let sc = [KitShortcut(key: "s", ctrl: true, shift: false, action: "save")]
  doAssert matchKitShortcut(TextInputEvent(textInput: "s", ctrlDown: true), sc) == "save"
  doAssert matchKitShortcut(TextInputEvent(textInput: "s"), sc) == ""
  doAssert filterOptions(@["Save As", "Open", "Save"], "as") == @["Save As"]
  doAssert nextListIndex(0'i32, 3'i32, 1'i32) == 1'i32
  var selIdx = 2'i32
  doAssert handlePopupKey(TextInputEvent(keyAction: kaUp), selIdx, 3'i32) and selIdx == 1'i32
  let c = hexToColor("#FF8000")
  doAssert c.r == 255'u8 and c.g == 128'u8 and c.b == 0'u8 and c.a == 255'u8
  doAssert colorToHex(c, false) == "#FF8000"
  var tracker = ReorderTracker()
  let mv = dragReorderStep(UiEvent(kind: evPanUpdate, deltaY: 60.0'f32), 1'i32, tracker, 32.0'f32, 4)
  doAssert mv.moved and mv.toIdx == 2'i32
  var st = initKitState()
  doAssert applyKitReducer(st, UiEvent(kind: evChange, targetId: "name", payload: "Ada"))
  doAssert kitValue(st, "name") == "Ada"
  doAssert applyKitReducer(st, UiEvent(kind: evListSelect, rowIndex: 2'i32))
  doAssert st.selectedRow == 2'i32
  kitToast(st, "t", "Saved", ktnSuccess, 0.5'f32)
  doAssert st.toasts.items.len == 1
  doAssert stepKitState(st, 1.0'f32) and st.toasts.items.len == 0
  let rows = @[@["b", "2"], @["a", "1"]]
  doAssert sortRowsByColumn(rows, 0'i32, true)[0][0] == "a"
  doAssert paginateRows(rows, 1'i32, 1'i32)[0][0] == "a"
  doAssert moveRow(@["a", "b", "c"], 0, 2) == @["b", "c", "a"]
  let big = uiVStack(@[
    uiText("Heading", role = ktrTitle),
    uiButton("Save", variant = bvPrimary, iconName = "check"),
    uiPasswordField("Password"),
    uiNumberField("num", "Seats", 2.0'f32),
    uiTagInput("tags", @["nim", "gui"]),
    uiForm("form", @[uiTextField("Email")], @["Email is required"]),
    uiCombobox("combo", "Role", @["Admin", "User"], 0),
    uiAutocomplete("auto", @["Ada", "Linus"]),
    uiCommandPalette("palette", @["Open", "Save"]),
    uiDropZone("drop"),
    uiColorPicker("colors", @[th.accent, th.danger], 0),
    uiDateRange("range", 2026, 1, 1, 2026, 1, 31),
    uiDataGrid("grid", @[TableColSpec(title: "A", width: 80.0'f32)],
               rows, sortCol = 0'i32, pageSize = 1'i32),
    uiPagination("pager", 0'i32, 3'i32),
    uiTree("tree", @[KitTreeNode(id: "n1", label: "root", expanded: true,
                                 children: @[KitTreeNode(id: "n2", label: "leaf")])]),
    uiBreadcrumbs("crumbs", @["Home", "Docs"]),
    uiCodeEditor("code", "echo 1"),
    uiCodeView("codev", "proc main() =\n  echo \"hi\" # note", language = "nim"),
    uiDiffViewer("diff", @[KitDiffLine(text: "+ x", kind: kdkAdded)]),
    uiMarkdown("md", "# Title\n- item"),
    uiSortableList("sort", @["one", "two"]),
    uiBarChart("bars", @[1.0'f32, 3.0'f32]),
    uiSparkline("spark", @[1.0'f32, 2.0'f32]),
    uiGauge("gauge", 0.5'f32, label = "50%"),
    uiToast("toast", "Saved", tone = ktnSuccess),
    uiSpinner("spin"), uiSkeleton("skel"),
    uiToolbar("tb", "Title", @[uiButton("A")]),
    uiMenuBar("mb", @["File", "Edit"]),
    uiSplitPane("sp", uiText("L"), uiText("R"), 0.4'f32),
    uiResponsive(500.0'f32, uiText("N"), uiText("W"))
  ])
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  reconcileAndLayout(big, 800.0'f32, 1200.0'f32, retained, nodes, input, evs,
                     umbrellaMeasurer)
  doAssert nodes.len > 10

proc runPackageUmbrellaTests*() {.raises.} =
  ensureRepoRoot()
  testUmbrellaWidgetTree()
  testUmbrellaBakedScreen()
  testUmbrellaSurface()
  testThemeDetailTokens()
  testKitSurface()
  testKitExtended()
  echo "test_package_umbrella passed (import wisp headless smoke)."

when isMainModule:
  try:
    runPackageUmbrellaTests()
  except ErrorCode:
    quit(1)
