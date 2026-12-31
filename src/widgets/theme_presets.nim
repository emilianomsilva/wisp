## Built-in theme pack registry (Adwaita, Breeze, Catppuccin, Nord, Dracula,
## Gruvbox, Tokyo Night, One Dark, Rosé Pine, Solarized, Everforest).
## Pack JSON is embedded by tools/theme_pack_gen.nim so widgets stay pure.
## Layer 2.5 (widgets): imports contracts, ./theme and sibling data ONLY.

import std/strutils
import contracts/[geometry, style]
import ./[theme, theme_presets_data]
export theme_presets_data

type
  ThemePack* = object
    id*: string
    name*: string
    family*: string
    appearance*: string
    json*: string

proc themePackCount*(): int {.inline.} = ThemePackIds.len

proc themePackAt*(i: int): ThemePack =
  if i < 0 or i >= ThemePackIds.len: return ThemePack()
  ThemePack(id: ThemePackIds[i], name: ThemePackNames[i],
            family: ThemePackFamilies[i], appearance: ThemePackAppearances[i],
            json: ThemePackJsons[i])

proc availableThemeIds*(): seq[string] =
  result = @[]
  for i in 0 ..< themePackCount(): result.add(ThemePackIds[i])

proc availableThemeFamilies*(): seq[string] =
  result = @[]
  for i in 0 ..< themePackCount():
    let fam = ThemePackFamilies[i]
    if fam notin result: result.add(fam)

proc findThemePackIndex*(id: string; light = false): int =
  let want = id.strip().toLowerAscii()
  if want.len == 0: return -1
  # Exact pack id first.
  for i in 0 ..< themePackCount():
    if ThemePackIds[i].toLowerAscii() == want: return i
  # Family lookup honoring requested appearance.
  let wantApp = if light: "light" else: "dark"
  var fallback = -1
  for i in 0 ..< themePackCount():
    if ThemePackFamilies[i].toLowerAscii() == want:
      if ThemePackAppearances[i] == wantApp: return i
      if fallback < 0: fallback = i
  fallback

var gThemeNameCacheValid {.threadvar.}: bool
var gThemeNameCacheId {.threadvar.}: string
var gThemeNameCacheLight {.threadvar.}: bool
var gThemeNameCacheTheme {.threadvar.}: ThemeData

proc themeByName*(id: string; light = false): ThemeData =
  ## Resolve a theme pack id (e.g. "catppuccin-mocha", "nord", "adwaita")
  ## to ThemeData. Unknown/empty names resolve to defaultDark/Light.
  ## One-entry thread-local cache avoids re-parsing the same pack JSON on
  ## every UI rebuild (showcase parity for every app using kit themes).
  if gThemeNameCacheValid and gThemeNameCacheId == id and gThemeNameCacheLight == light:
    return gThemeNameCacheTheme
  let idx = findThemePackIndex(id, light)
  if idx < 0:
    result = if light: defaultLightTheme() else: defaultDarkTheme()
  else:
    let pack = themePackAt(idx)
    let base = if pack.appearance == "light": defaultLightTheme() else: defaultDarkTheme()
    result = parseThemeFromJson(pack.json, base)
  gThemeNameCacheValid = true
  gThemeNameCacheId = id
  gThemeNameCacheLight = light
  gThemeNameCacheTheme = result

proc themePackInfo*(id: string): ThemePack =
  let idx = findThemePackIndex(id)
  if idx < 0: ThemePack() else: themePackAt(idx)
