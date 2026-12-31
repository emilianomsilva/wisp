## Default per-app persistent state (settings, theme, window size, drafts).
## Stores a flat string map as JSON under XDG_CONFIG_HOME/wisp/<id>.json
## (WISP_STATE_DIR overrides the root; macOS/Windows use their config dirs).
## Layer 4 (app): stdlib only.

import std/[dirs, json, monotimes, os, paths, strutils, syncio, tables]

const
  StateDirEnv = "WISP_STATE_DIR"
  StateAutosaveIntervalNs* = 500_000_000'i64

type
  AppState* = ref object
    appId*: string
    dir*: string
    filePath*: string
    values*: Table[string, string]
    dirty*: bool

proc sanitizeAppId(id: string): string =
  var s = id.strip().toLowerAscii()
  result = ""
  for ch in s:
    if ch in {'a'..'z', '0'..'9'}: result.add(ch)
    elif result.len == 0 or result[^1] != '-': result.add('-')
  while result.len > 0 and result[^1] == '-': result.setLen(result.len - 1)
  if result.len == 0: result = "wisp-app"

proc stateRootDir(): string =
  let override = getEnv(StateDirEnv).strip()
  if override.len > 0: return override
  when defined(windows):
    let appdata = getEnv("APPDATA").strip()
    if appdata.len > 0: return appdata / "wisp"
  elif defined(macosx):
    let home = getHomeDir()
    if home.len > 0: return home / "Library" / "Application Support" / "wisp"
  let xdg = getEnv("XDG_CONFIG_HOME").strip()
  if xdg.len > 0: return xdg / "wisp"
  let home = getHomeDir()
  if home.len > 0: return home / ".config" / "wisp"
  getEnv("TMPDIR", "/tmp") / "wisp"

proc stateFilePath*(appId: string): string =
  stateRootDir() / (sanitizeAppId(appId) & ".json")

proc initAppState*(appId: string): AppState =
  let id = sanitizeAppId(appId)
  let dir = stateRootDir()
  let file = dir / (id & ".json")
  var values = initTable[string, string]()
  if fileExists(file):
    try:
      var tree = parseJson(readFile(file))
      let root = tree.root
      if kind(root) == JObject:
        for (k, v) in pairs(root):
          values[k] = v.getStr("")
    except ErrorCode: discard
  AppState(appId: id, dir: dir, filePath: file, values: values, dirty: false)

proc stateGet*(s: AppState; key: string; default = ""): string =
  if s == nil: return default
  s.values.getOrDefault(key, default)

proc stateSet*(s: AppState; key, value: string) =
  if s == nil: return
  if s.values.getOrDefault(key, "") != value or key notin s.values:
    s.values[key] = value
    s.dirty = true

proc stateGetInt*(s: AppState; key: string; default: int64 = 0): int64 =
  let raw = stateGet(s, key, "")
  if raw.len == 0: return default
  try:
    int64(parseInt(raw))
  except ErrorCode:
    default

proc stateSetInt*(s: AppState; key: string; value: int64) =
  stateSet(s, key, $value)

proc stateGetFloat*(s: AppState; key: string; default: float32 = 0.0'f32): float32 =
  let raw = stateGet(s, key, "")
  if raw.len == 0: return default
  try:
    float32(parseFloat(raw))
  except ErrorCode:
    default

proc stateSetFloat*(s: AppState; key: string; value: float32) =
  stateSet(s, key, $value)

proc stateGetBool*(s: AppState; key: string; default = false): bool =
  let raw = stateGet(s, key, "")
  if raw.len == 0: return default
  raw == "1" or raw == "true"

proc stateSetBool*(s: AppState; key: string; value: bool) =
  stateSet(s, key, if value: "1" else: "0")

proc utf8RuneCount*(s: string): int32 =
  ## Code-point count for caret placement without importing std/unicode.
  result = 0'i32
  for ch in s:
    if (ord(ch) and 0xC0) != 0x80: inc result

proc stateWindowSize*(s: AppState; defaultW, defaultH, minW, minH: int32;
                      maxW = 7680'i32; maxH = 4320'i32): tuple[w, h: int32] =
  ## Standard persisted window geometry with min/max clamping.
  var w = defaultW
  var h = defaultH
  if s != nil:
    w = int32(s.stateGetInt("window.width", int64(defaultW)))
    h = int32(s.stateGetInt("window.height", int64(defaultH)))
  if w < minW: w = minW
  if h < minH: h = minH
  if w > maxW: w = maxW
  if h > maxH: h = maxH
  result = (w, h)

proc stateTrackWindow*(s: AppState; w, h: int32): bool =
  ## Records window size under the standard keys; returns true when it changed.
  if s == nil: return false
  let before = s.dirty
  s.stateSetInt("window.width", int64(w))
  s.stateSetInt("window.height", int64(h))
  result = not before and s.dirty

proc maybeAutosaveState*(s: nil AppState; lastSaveNs: var int64;
                         nowNs = getMonoTime().ticks) =
  ## Cheap per-loop autosave: writes only when dirty and >=500 ms elapsed.
  if s == nil or not s.dirty: return
  if nowNs - lastSaveNs >= StateAutosaveIntervalNs:
    saveState(s)
    lastSaveNs = nowNs

proc saveState*(s: nil AppState; force = false) =
  if s == nil: return
  if not s.dirty and not force: return
  var body = "{\n"
  var first = true
  let vals = s.values
  for k, v in vals.pairs:
    if not first: body.add(",\n")
    first = false
    body.add("  "); body.add(escapeJson(k)); body.add(": ")
    body.add(escapeJson(v))
  body.add("\n}\n")
  try:
    createDir(path(s.dir))
    writeFile(s.filePath, body)
    s.dirty = false
  except ErrorCode:
    discard
