## Universal runtime defaults: cached themes + WISP_THEME_FILE reload +
## runtime window controls for any app built with runWispApp.
import std/[assertions, os, strutils, syncio]
import contracts/[geometry, style, widget_types]
import widgets/widgets
import app/[runtime_state, wisp_runtime]
import ./repo_root_helper

proc main() {.raises.} =
  ensureRepoRoot()
  let base = getEnv("TMPDIR", "/tmp") & "/wisp_runtime_universal_test"
  putEnv("WISP_STATE_DIR", base)
  putEnv("WISP_THEME", "")
  let fallbackJson = readFile("assets/wisp_themes.json")
  # Shared cached theme resolver + live WISP_THEME_FILE override.
  let f1 = base & "_theme1.json"
  let f2 = base & "_theme2.json"
  writeFile(f1, "{\"themeTokens\":{\"accent\":{\"r\":1,\"g\":2,\"b\":3,\"a\":255}}}")
  writeFile(f2, "{\"themeTokens\":{\"accent\":{\"r\":9,\"g\":8,\"b\":7,\"a\":255}}}")
  putEnv("WISP_THEME_FILE", f1)
  let t1 = runtimeTheme(fallbackJson, false)
  doAssert t1.accent == Color(r: 1'u8, g: 2'u8, b: 3'u8, a: 255'u8), "t1 accent"
  let t1b = runtimeTheme(fallbackJson, false)
  doAssert t1b.accent == t1.accent
  putEnv("WISP_THEME_FILE", f2)
  let t2 = runtimeTheme(fallbackJson, false)
  doAssert t2.accent == Color(r: 9'u8, g: 8'u8, b: 7'u8, a: 255'u8), "t2 accent"
  # WISP_THEME pack wins over the file fallback (same precedence as showcase).
  putEnv("WISP_THEME", "dracula")
  let td = runtimeTheme(fallbackJson, false)
  doAssert td.syntaxKeyword == Color(r: 255'u8, g: 121'u8, b: 198'u8, a: 255'u8)
  putEnv("WISP_THEME", "")
  putEnv("WISP_THEME_FILE", "")
  # themeByName uses a thread-local parse cache and still resolves correctly.
  let d1 = themeByName("dracula")
  let d2 = themeByName("dracula")
  doAssert d1.bgApp == d2.bgApp and d1.syntaxKeyword == d2.syntaxKeyword
  let nord = themeByName("nord", true)
  doAssert nord.bgApp != d1.bgApp
  # Runtime window-control helpers for any app's custom chrome.
  let st = initAppState("test-runtime-universal")
  let rt = WispRuntime(quit: false, width: 800.0'f32, height: 600.0'f32,
                       stats: RuntimeStats(), state: st)
  rtMinimize(rt)
  doAssert rt.wantMinimize
  rtToggleMaximize(rt)
  doAssert rt.wantMaximizeToggle
  rtClose(rt)
  doAssert rt.quit
  let controls = rtWindowControls(rt, defaultDarkTheme())
  doAssert controls.kind == wkRow and controls.id == "winCtrls"
  echo "test_runtime_universal passed (theme cache/file reload/pack priority + runtime window controls)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
