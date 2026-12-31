## Linux desktop integration: installs the default wisp icon and a matching
## .desktop entry under $XDG_DATA_HOME (default ~/.local/share) so GNOME Shell,
## KDE, Xfce and other launchers/docks resolve the Wisp icon from app_id /
## WM_CLASS. Files are only written when missing or changed (cheap stat/read).
## Opt out with WISP_NO_DESKTOP_INTEGRATION=1; override id with WISP_APP_ID.
## Layer 3 (backends): imports std/[os, syncio, strutils] + app_icon_data only.

import std/[dirs, os, paths, strutils, syncio]
import ./app_icon_data

const WispDesktopSvg = slurp("../../assets/wisp.svg")
const WispDesktopEntryComment = "Native compiled GUI for Nimony (wisp)"

proc desktopIntegrationEnabled*(): bool =
  getEnv("WISP_NO_DESKTOP_INTEGRATION").strip() != "1"

proc desktopAppId*(): string =
  let id = getEnv("WISP_APP_ID").strip()
  if id.len > 0: id else: "wisp"

proc desktopQuoteExec(path: string): string =
  var needsQuote = false
  for ch in path:
    if ch in {' ', '\t', '"', '\'', '\\'}: needsQuote = true; break
  if not needsQuote: return path
  result = "\""
  for ch in path:
    if ch in {'"', '\\', '`', '$'}: result.add('\\')
    result.add(ch)
  result.add("\"")

proc desktopEntryText*(appId, execPath: string;
                       name = "wisp";
                       comment = WispDesktopEntryComment): string =
  result = "[Desktop Entry]\n" &
    "Type=Application\n" &
    "Version=1.0\n" &
    "Name=" & name & "\n" &
    "Comment=" & comment & "\n" &
    "Exec=" & desktopQuoteExec(execPath) & "\n" &
    "Icon=" & appId & "\n" &
    "Terminal=false\n" &
    "Categories=Development;Utility;\n" &
    "StartupNotify=true\n" &
    "StartupWMClass=" & appId & "\n"

proc writeIfChanged(path, content: string; wrote: var bool): bool {.raises: [].} =
  try:
    if fileExists(path):
      let old = readFile(path)
      if old == content: return true
    let dir = parentDir(path)
    if dir.len > 0 and not dirExists(dir): createDir(path(dir))
    writeFile(path, content)
    wrote = true
    return true
  except ErrorCode:
    return false

proc ensureDesktopIntegration*(appId = ""; name = "wisp";
                               execPath = ""): bool {.raises: [].} =
  ## Installs hicolor icons (64px PNG + scalable SVG) and the .desktop entry
  ## for `appId`. Returns true when all files exist (or were written) after
  ## the call; silently false on filesystem errors. Zero in-memory retention.
  if not desktopIntegrationEnabled(): return false
  let id = if appId.len > 0: appId else: desktopAppId()
  var root = getEnv("XDG_DATA_HOME").strip()
  if root.len == 0:
    let home = getEnv("HOME").strip()
    if home.len == 0: return false
    root = home / ".local" / "share"
  let exe = if execPath.len > 0: execPath
            else:
              try: getAppFilename()
              except ErrorCode: "wisp"
  var wrote = false
  let pngPath = root / "icons" / "hicolor" / "64x64" / "apps" / (id & ".png")
  let svgPath = root / "icons" / "hicolor" / "scalable" / "apps" / (id & ".svg")
  let desktopPath = root / "applications" / (id & ".desktop")
  let okPng = writeIfChanged(pngPath, wispIconPng(), wrote)
  let okSvg = writeIfChanged(svgPath, WispDesktopSvg, wrote)
  let okDesktop = writeIfChanged(desktopPath,
    desktopEntryText(id, exe, name = name), wrote)
  result = okPng and okSvg and okDesktop
