## Text inputs and text areas must emit evChange with the new text payload
## (used by the native editor and any stateful form).
import std/[assertions, syncio, unicode]
import contracts/[events, geometry, i18n_types, nodes, style, typography_types]
import core/[multiline_text, text_input]
import widgets/widgets

proc meas(text: string; fontSize: float32; fontWeight: int32; mono: bool): float32 {.closure, gcsafe, raises: [].} =
  discard fontWeight; discard mono
  float32(text.runeLen) * fontSize * 0.55'f32

proc main() {.raises.} =
  let clip = ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} = "",
    setText: proc (text: string) {.closure, gcsafe, raises: [].} = discard text)
  # Text area
  var ta = InteractiveNode(id: "ta", kind: nkTextArea, visible: true,
    rect: Rect(x: 0.0'f32, y: 0.0'f32, w: 320.0'f32, h: 160.0'f32),
    text: "abc", caretRuneIdx: 3'i32, selectionAnchor: 3'i32,
    styleNormal: baseVisualStyle(defaultDarkTheme(), defaultDarkTheme().bgSurface,
      defaultDarkTheme().border, defaultDarkTheme().textMain, 400'i32,
      14.0'f32, 1.0'f32, 4.0'f32, EdgeInsets()),
    textArea: TextAreaSpec(showLineNumbers: true, wordWrap: true, gutterWidth: 36.0'f32))
  var ist = UiInputState(focusedId: "ta")
  var evs: seq[UiEvent] = @[]
  processTextAreaInput(ta, ist, TextInputEvent(textInput: "X"), clip, meas, evs)
  doAssert evs.len > 0 and evs[0].kind == evChange and evs[0].targetId == "ta"
  doAssert evs[0].payload == "abcX", evs[0].payload
  # Single-line text input
  var nodes: seq[InteractiveNode] = @[
    InteractiveNode(id: "ti", kind: nkTextInput, visible: true,
      rect: Rect(x: 0.0'f32, y: 0.0'f32, w: 240.0'f32, h: 40.0'f32),
      text: "hi", caretRuneIdx: 2'i32, selectionAnchor: 2'i32,
      styleNormal: baseVisualStyle(defaultDarkTheme(), defaultDarkTheme().bgSurface,
        defaultDarkTheme().border, defaultDarkTheme().textMain, 400'i32,
        14.0'f32, 1.0'f32, 4.0'f32, EdgeInsets()))
  ]
  evs.setLen(0)
  ist.focusedId = "ti"
  processTextInput(nodes, ist, TextInputEvent(textInput: "!"), clip, 0.016'f32, evs)
  doAssert evs.len > 0 and evs[0].kind == evChange and evs[0].payload == "hi!",
           (if evs.len > 0: evs[0].payload else: "no event")
  echo "test_text_change_payload passed (textarea/textinput payloads)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
