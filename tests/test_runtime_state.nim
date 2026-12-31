## Runtime state persistence: roundtrip, types, corrupt-file tolerance.
import std/[assertions, os, syncio]
import app/runtime_state

proc main() {.raises.} =
  let base = "/tmp/opencode/wisp_state_test"
  putEnv("WISP_STATE_DIR", base)
  var st = initAppState("My Test App!")
  doAssert st.appId == "my-test-app"
  st.stateSet("theme.pack", "one-dark")
  st.stateSetBool("theme.light", true)
  st.stateSetInt("window.width", 1280)
  st.stateSetFloat("editor.split", 0.55'f32)
  saveState(st)
  doAssert not st.dirty
  let st2 = initAppState("My Test App!")
  doAssert st2.stateGet("theme.pack") == "one-dark"
  doAssert st2.stateGetBool("theme.light")
  doAssert st2.stateGetInt("window.width") == 1280
  doAssert abs(st2.stateGetFloat("editor.split") - 0.55'f32) < 0.001'f32
  doAssert st2.stateGetBool("missing", true)
  doAssert st2.stateGetInt("missing", 42) == 42
  # Corrupt state falls back to defaults without crashing.
  writeFile(st2.filePath, "{not json")
  let st3 = initAppState("My Test App!")
  doAssert st3.stateGet("theme.pack", "fallback") == "fallback"
  echo "test_runtime_state passed (", st.filePath, ")."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
