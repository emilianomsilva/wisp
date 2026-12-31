## Showcase benchmark tab: Copy button writes report + live stats to clipboard.
import std/[assertions, strutils, syncio]
import contracts/i18n_types
import app/[bootstrap, showcase_kit_panels]
import widgets/widgets

proc findWidget(w: Widget; id: string): Widget =
  if w.id == id: return w
  for c in w.children:
    let r = findWidget(c, id)
    if r.id == id: return r
  Widget()

proc main() {.raises.} =
  let boot = initAppBootstrap()
  let th = defaultDarkTheme()
  let kit = initShowcaseKitState()
  var copied = ""
  kit.clipboard = ClipboardOps(
    getText: proc (): string {.closure, gcsafe, raises: [].} = copied,
    setText: proc (text: string) {.closure, gcsafe, raises: [].} = copied = text)
  kit.benchReport = "RAM stages: boot=1 MB"
  kit.liveStats = "frames=42 presents=42"
  let root = uiVStack(children = buildBenchmarkTab(kit, th, boot.measure, boot.font), theme = th)
  let btn = findWidget(root, "benchCopy")
  doAssert btn.id.len > 0 and btn.onPress != nil, "missing Copy benchmark text button"
  btn.onPress()
  doAssert copied.find("RAM stages: boot=1 MB") >= 0, copied
  doAssert copied.find("frames=42 presents=42") >= 0, copied
  doAssert kit.benchCopyNote.startsWith("Copied "), kit.benchCopyNote
  doAssert benchmarkCopyText(kit) == copied
  # Empty report still copies live stats with a helpful placeholder.
  kit.benchReport = ""
  let payload = benchmarkCopyText(kit)
  doAssert payload.find("not run yet") >= 0 and payload.find("frames=42") >= 0
  echo "test_benchmark_copy passed (", copied.len, " bytes copied)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
