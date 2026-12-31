## Linux desktop integration: .desktop entry + hicolor icons for dock matching.
import std/[assertions, dirs, os, paths, strutils, syncio]
import backends/desktop_integration

proc main() {.raises.} =
  let root = "/tmp/opencode/wisp_desktop_test"
  if dirExists(root): removeDir(path(root))
  putEnv("XDG_DATA_HOME", root)
  putEnv("WISP_NO_DESKTOP_INTEGRATION", "")
  putEnv("WISP_APP_ID", "")
  doAssert desktopAppId() == "wisp"
  doAssert ensureDesktopIntegration(execPath = "/opt/wisp/bin/wisp showcase")
  let png = root / "icons" / "hicolor" / "64x64" / "apps" / "wisp.png"
  let svg = root / "icons" / "hicolor" / "scalable" / "apps" / "wisp.svg"
  let desktop = root / "applications" / "wisp.desktop"
  doAssert fileExists(png) and fileExists(svg) and fileExists(desktop)
  doAssert readFile(png).len > 100
  let entry = readFile(desktop)
  doAssert entry.contains("Type=Application")
  doAssert entry.contains("Icon=wisp")
  doAssert entry.contains("StartupWMClass=wisp")
  doAssert entry.contains("Exec=\"/opt/wisp/bin/wisp showcase\"")
  doAssert entry.contains("Terminal=false")
  # Idempotent second call keeps files and returns true.
  doAssert ensureDesktopIntegration(execPath = "/opt/wisp/bin/wisp showcase")
  doAssert readFile(desktop) == entry
  # Opt-out leaves no files and returns false.
  let off = root & "_off"
  if dirExists(off): removeDir(path(off))
  putEnv("XDG_DATA_HOME", off)
  putEnv("WISP_NO_DESKTOP_INTEGRATION", "1")
  doAssert not ensureDesktopIntegration()
  doAssert not fileExists(off / "applications" / "wisp.desktop")
  # Custom WISP_APP_ID is reflected in names and StartupWMClass.
  putEnv("WISP_NO_DESKTOP_INTEGRATION", "")
  putEnv("WISP_APP_ID", "my-app")
  doAssert desktopAppId() == "my-app"
  doAssert ensureDesktopIntegration(execPath = "/tmp/my app")
  doAssert fileExists(off / "applications" / "my-app.desktop")
  doAssert readFile(off / "applications" / "my-app.desktop").contains("StartupWMClass=my-app")
  echo "test_desktop_integration passed (", desktop, ")."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
