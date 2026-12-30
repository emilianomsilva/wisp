## Font-render settings discovery (Phase 4): fontconfig + env overrides.
## Layer 3 (backends): stdlib only (os/strutils), no FFI. GTK/Qt read the same
## system settings (hintstyle, antialias, rgba order, gamma, lcd filter);
## wisp previously hardcoded light hinting + grayscale. Precedence:
## WISP_* env > fontconfig XML (~/.config/fontconfig, /etc/fonts
## incl. conf.d) > built-in defaults (slight hinting, AA on, unknown rgba).

import std/[algorithm, dirs, files, os, strutils]

type
  FontRenderSettings* = object
    hinting*: string ## "full" | "medium" | "slight" | "none"
    antialias*: bool
    rgba*: string ## "rgb" | "bgr" | "vrgb" | "vbgr" | "none" | "unknown"
    gamma*: float32 ## display gamma from fontconfig (default 1.0)
    lcdFilter*: string ## "default" | "light" | "legacy" | "legacy1" | "none"
    stemDarkening*: bool
    source*: string ## "env" | "fontconfig" | "default"

const
  DefaultFontSettings* = FontRenderSettings(
    hinting: "slight", antialias: true, rgba: "unknown", gamma: 1.0'f32,
    lcdFilter: "default", stemDarkening: true, source: "default")

func editValue(xml: string; name: string): string =
  ## Extracts the text content of `<edit name="NAME" ...>VALUE</edit>` where
  ## VALUE is a nested `<const>x</const>` / `<bool>x</bool>` / `<double>x</double>`
  ## (or bare text). Returns "" when absent.
  let needle = "<edit"
  var idx = xml.find(needle)
  while idx >= 0:
    let tagEnd = xml.find('>', idx)
    if tagEnd < 0: return ""
    let tag = xml[idx ..< tagEnd]
    if tag.contains("name=\"" & name & "\"") or tag.contains("name='" & name & "'"):
      let closeIdx = xml.find("</edit>", tagEnd)
      if closeIdx < 0: return ""
      let inner = xml[tagEnd + 1 ..< closeIdx]
      var outText = ""
      var inTag = false
      for ch in inner:
        if ch == '<': inTag = true
        elif ch == '>': inTag = false
        elif not inTag: outText.add(ch)
      result = outText.strip().toLowerAscii()
      return result
    let nextIdx = idx + 5
    if nextIdx < 0: break
    idx = xml.find(needle, nextIdx)
  result = ""

func applyFontconfigXml*(s: var FontRenderSettings; xml: string) =
  ## Merges one fontconfig document into `s` (later files win, like fontconfig).
  let rgba = editValue(xml, "rgba")
  if rgba.len > 0: s.rgba = rgba
  let hint = editValue(xml, "hintstyle")
  if hint.len > 0:
    s.hinting = hint.replace("hint", "")
  let aa = editValue(xml, "antialias")
  if aa.len > 0: s.antialias = aa in ["true", "1", "yes"]
  let filt = editValue(xml, "lcdfilter")
  if filt.len > 0:
    s.lcdFilter = filt.replace("lcd", "")
    if s.lcdFilter.len == 0: s.lcdFilter = "default"
  let gam = editValue(xml, "gamma")
  if gam.len > 0:
    try:
      let v = parseFloat(gam)
      if v > 0.1 and v < 10.0: s.gamma = float32(v)
    except ErrorCode:
      discard
  s.source = "fontconfig"

proc applyEnvOverrides*(s: var FontRenderSettings) =
  ## WISP_* env wins over files (explicit user/CI override).
  var anyEnv = false
  let hint = getEnv("WISP_HINTING")
  if hint.len > 0:
    s.hinting = hint.toLowerAscii().replace("hint", ""); anyEnv = true
  for key in ["WISP_AA", "WISP_ANTIALIAS"]:
    let v = getEnv(key)
    if v.len > 0:
      s.antialias = v.toLowerAscii() notin ["0", "false", "no", "off"]; anyEnv = true
  let lcd = getEnv("WISP_LCD")
  if lcd.len > 0:
    let low = lcd.toLowerAscii()
    s.rgba = if low in ["off", "none", "0"]: "none" else: low
    anyEnv = true
  let gam = getEnv("WISP_GAMMA")
  if gam.len > 0:
    try:
      let v = parseFloat(gam)
      if v > 0.1 and v < 10.0: s.gamma = float32(v); anyEnv = true
    except ErrorCode:
      discard
  let filt = getEnv("WISP_LCD_FILTER")
  if filt.len > 0:
    s.lcdFilter = filt.toLowerAscii(); anyEnv = true
  let sd = getEnv("WISP_STEM_DARKENING")
  if sd.len > 0:
    s.stemDarkening = sd.toLowerAscii() notin ["0", "false", "no", "off"]; anyEnv = true
  if anyEnv: s.source = "env"

proc loadFontconfigBase(): FontRenderSettings =
  result = DefaultFontSettings
  var files: seq[string] = @[]
  let xdg = getEnv("XDG_CONFIG_HOME")
  let cfgHome = if xdg.len > 0: xdg else: getHomeDir() / ".config"
  files.add(cfgHome / "fontconfig" / "fonts.conf")
  files.add(getHomeDir() / ".fonts.conf")
  files.add("/etc/fonts/local.conf")
  files.add("/etc/fonts/fonts.conf")
  # conf.d base snippets in glob order (fontconfig's own include order).
  # Only unconditional base files count: size/language-conditional snippets
  # (20-unhint-small-*, 69-language-selector-*) would otherwise poison the
  # global hintstyle with their scoped `hintnone` assignments.
  try:
    var names: seq[string] = @[]
    for kind, p in walkDir(path("/etc/fonts/conf.d")):
      ## conf.d entries are usually symlinks into conf.avail.
      let pathStr = $p
      if kind in {pcFile, pcLinkToFile} and pathStr.endsWith(".conf"):
        let base = pathStr.extractFilename().toLowerAscii()
        if base.contains("hinting") or base.contains("sub-pixel") or
           base.contains("antialias") or base.contains("lcdfilter") or
           base.contains("autohint") or base.contains("noautohint"):
          names.add($p)
    names.sort()
    for n in names: files.add(n)
  except ErrorCode:
    discard
  for f in files:
    if fileExists(f):
      try:
        result.applyFontconfigXml(readFile(path(f)))
      except ErrorCode:
        discard

proc queryFontRenderSettings*(refresh = false): FontRenderSettings =
  ## System font-render settings (fontconfig files + env). Recomputed each
  ## call (cheap, avoids unsynchronized globals in Nimony).
  discard refresh
  result = loadFontconfigBase()
  result.applyEnvOverrides()
