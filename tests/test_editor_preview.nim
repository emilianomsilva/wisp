## Showcase Markdown/Typst editor: preview document hosts render and update live.
import std/[assertions, os, strutils, syncio, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, style]
import core/[animator, draw_builder, multiline_text, overlay, syntax_highlight]
import widgets/widgets
import app/[bootstrap, showcase_kit_panels, showcase_editor_panel]

proc collectTexts(cmds: openArray[DrawCmd]): string =
  result = ""
  for c in cmds:
    if c.kind == cmdText: result.add(c.text); result.add("\n")

proc renderEditor(kit: ShowcaseKitState; th: ThemeData; boot: AppBootstrap): string {.raises.} =
  let w = 1280'i32
  let h = 900'i32
  var tree = buildEditorTab(kit, th)
  var retained = initRetainedStore()
  var nodes: seq[InteractiveNode] = @[]
  var input = UiInputState()
  var evs: seq[UiEvent] = @[]
  var rects = initTable[string, Rect]()
  reconcileAndLayout(tree, float32(w), float32(h), retained, nodes, input, evs,
                     boot.measure, theme = th, layoutRects = addr rects,
                     metrics = boot.metrics)
  var screen = ScreenIR(title: "editor", refW1: float32(w), refH1: float32(h),
                        backgroundColor: th.bgApp, nodes: nodes)
  let docHosts = collectDocumentHosts(screen.nodes, retained, boot.measure, ldLtr)
  doAssert docHosts.len >= 1, "editor preview must register a document host"
  var overlays = initOverlays(screen, th.tooltipDelay, th.tooltipDismiss)
  var animator = initAnimator(screen, overlays.openIds)
  var cmds: seq[DrawCmd] = @[]
  buildFrameDrawCmds(screen, input, initTable[string, seq[string]](), animator,
                     overlays, boot.measure, cmds, float32(w), float32(h),
                     docHosts = docHosts)
  result = collectTexts(cmds)
  # Source text area carries syntax highlighted runs (colored text commands).
  var colored = 0
  for i in 0 ..< screen.nodes.len:
    if screen.nodes[i].id == "showcaseEdSource":
      var ta = screen.nodes[i]
      let sty = screen.nodes[i].styleNormal
      var dcmds: seq[DrawCmd] = @[]
      emitTextAreaDrawCmds(ta, input, sty, 1.0'f32, boot.measure, dcmds)
      for c in dcmds:
        if c.kind == cmdText and c.color == th.syntaxHeading: inc colored
  doAssert colored > 0, "source area should emit syntax-highlighted text"

proc main() {.raises.} =
  let boot = initAppBootstrap()
  let th = themeByName("one-dark")
  var kit = initShowcaseKitState()
  kit.edText = "# Hello Preview\n\nSome **bold** text."
  kit.edMode = 0'i32
  kit.edPreviewOpen = true
  let mdOut = renderEditor(kit, th, boot)
  doAssert mdOut.contains("Hello Preview"), "markdown preview heading rendered"
  doAssert mdOut.contains("Some") and mdOut.contains("bold")
  # Live update with same block count must invalidate the host cache key.
  kit.edText = "# Changed Title\n\nSome **bold** text."
  let mdOut2 = renderEditor(kit, th, boot)
  doAssert mdOut2.contains("Changed Title"), "preview updates when text changes"
  doAssert not mdOut2.contains("Hello Preview")
  # Typst preview branch renders through typstBlocks.
  kit.edMode = 1'i32
  kit.edText = "= Typst Title\n\n*Strong* text with $a+b$."
  let tpOut = renderEditor(kit, th, boot)
  doAssert tpOut.contains("Typst Title") and tpOut.contains("Strong")
  # Literal find/replace-all updates draft state.
  doAssert editorCountOccurrences("foo bar foo", "foo") == 2
  kit.edText = "foo bar foo"
  kit.edFind = "foo"
  kit.edReplace = "baz"
  kit.edDirty = false
  editorReplaceAll(kit)
  doAssert kit.edText == "baz bar baz" and kit.edDirty and not kit.edStatusError
  echo "test_editor_preview passed (markdown + typst previews render/update + replace-all)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
