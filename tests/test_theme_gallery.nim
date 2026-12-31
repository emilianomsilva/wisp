## Theme gallery interaction test: every one of the 17 packs is selectable,
## independent (closure capture per button), and resolves its own palette.
import std/[assertions, strutils, syncio, tables]
import app/showcase_kit_panels
import widgets/[widgets, theme]

proc findWidget(w: Widget; id: string): Widget =
  if w.id == id: return w
  for c in w.children:
    let r = findWidget(c, id)
    if r.id == id: return r
  Widget()

proc main() {.raises.} =
  let kit = initShowcaseKitState()
  let base = defaultDarkTheme()
  let root = uiVStack(children = buildThemeTab(kit, base, false), theme = base)
  let ids = availableThemeIds()
  doAssert ids.len == 17, "expected 17 embedded theme packs"
  var seen: Table[string, bool] = initTable[string, bool]()
  for pid in ids:
    let btn = findWidget(root, kitId("thPack_", pid))
    doAssert btn.id.len > 0, "missing gallery button for " & pid
    doAssert btn.onPress != nil, "missing Apply handler for " & pid
    btn.onPress()
    doAssert kit.themeFamily == pid, "wrong theme applied for " & pid & " got " & kit.themeFamily
    let th = showcaseTheme(kit, base, false)
    let expected = themeByName(pid)
    doAssert th.bgApp == expected.bgApp, "palette mismatch for " & pid
    doAssert th.accent == expected.accent, "accent mismatch for " & pid
    let key = $th.bgApp.r & "," & $th.bgApp.g & "," & $th.bgApp.b
    seen[key] = true
  doAssert seen.len >= 12, "theme packs should have distinct backgrounds"
  let defBtn = findWidget(root, "thPackDefault")
  doAssert defBtn.id.len > 0 and defBtn.onPress != nil
  defBtn.onPress()
  doAssert kit.themeFamily.len == 0, "default button should reset theme override"
  echo "test_theme_gallery passed (", ids.len, " packs, ", seen.len, " distinct backgrounds)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
