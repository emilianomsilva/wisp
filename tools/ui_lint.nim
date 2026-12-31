## UI design-system lint (Phase 6): keeps ThemeData, the strict JSON schema,
## the parser and the shipped theme assets in sync, and guards the high-level
## kit/showcase against raw colors.
## Usage: ui_lint [repo-root]

import std/[json, os, strutils, syncio]
{.feature: "assumeSync".}

proc getFieldJ(j: JsonNode; key: string): JsonNode =
  var t = parseJson("null")
  result = t.root
  if kind(j) != JObject: return
  for (k, v) in pairs(j):
    if k == key:
      result = v
      return

proc hasFieldJ(j: JsonNode; key: string): bool =
  kind(getFieldJ(j, key)) != JNull

proc addKeys(obj: JsonNode; outKeys: var seq[string]) =
  if obj.kind != JObject: return
  for k, v in pairs(obj):
    discard v
    outKeys.add(k)

proc fail(errors: var seq[string]; msg: string) =
  errors.add(msg)

proc run(root: string): int {.raises.} =
  var errors: seq[string] = @[]
  let schemaPath = root / "spec" / "ir_schema_v2.json"
  let themesPath = root / "assets" / "wisp_themes.json"
  let parserPath = root / "src" / "widgets" / "theme_reskin_inc.nim"
  let kitPaths = ["kit.nim", "kit_feedback.nim", "kit_forms.nim",
                  "kit_data.nim", "kit_charts.nim", "kit_nav.nim", "kit_state.nim", "kit_icon_map.nim"]
  let showcasePath = root / "src" / "app" / "wisp_showcase.nim"
  let catalogPath = root / "assets" / "ui_catalog.json"
  var schemaTree = parseJson(readFile(schemaPath))
  let defs = getFieldJ(schemaTree.root, "$defs")
  let themeProps = getFieldJ(getFieldJ(defs, "ThemeTokens"), "properties")
  let wcProps = getFieldJ(getFieldJ(defs, "WindowControlTokens"), "properties")
  var themesTree = parseJson(readFile(themesPath))
  let themes = themesTree.root
  let parserSrc = readFile(parserPath)
  let showcaseSrc = readFile(showcasePath)
  var catalogTree = parseJson(readFile(catalogPath))
  let catalog = catalogTree.root

  var schemaKeys: seq[string] = @[]
  addKeys(themeProps, schemaKeys)
  var wcKeys: seq[string] = @[]
  addKeys(wcProps, wcKeys)

  # 1. Assets <-> schema parity for both palettes.
  for palette in ["themeTokens", "lightThemeTokens"]:
    let pal = getFieldJ(themes, palette)
    var assetKeys: seq[string] = @[]
    addKeys(pal, assetKeys)
    for k in schemaKeys:
      if not hasFieldJ(pal, k):
        fail(errors, "assets/wisp_themes.json " & palette & " missing token: " & k)
    for k in assetKeys:
      if not hasFieldJ(themeProps, k):
        fail(errors, "assets/wisp_themes.json " & palette & " has unknown token: " & k)
    if hasFieldJ(pal, "windowControl"):
      let wc = getFieldJ(pal, "windowControl")
      var assetWcKeys: seq[string] = @[]
      addKeys(wc, assetWcKeys)
      for k in wcKeys:
        if not hasFieldJ(wc, k):
          fail(errors, "assets/wisp_themes.json " & palette & ".windowControl missing: " & k)
      for k in assetWcKeys:
        if not hasFieldJ(wcProps, k):
          fail(errors, "assets/wisp_themes.json " & palette & ".windowControl unknown: " & k)

  # 1b. Theme packs: validate token keys against schema and generated data.
  let themesIndexPath = root / "assets" / "themes" / "index.json"
  if fileExists(themesIndexPath):
    var idxTree = parseJson(readFile(themesIndexPath))
    let arr = getFieldJ(idxTree.root, "themes")
    let genSrc = readFile(root / "src" / "widgets" / "theme_presets_data.nim")
    var packCount = 0
    if arr.kind == JArray:
      for item in items(arr):
        let fid = getFieldJ(item, "id")
        if fid.kind == JString:
          let id = fid.getStr()
          inc packCount
          if genSrc.find("\"" & id & "\"") < 0:
            fail(errors, "theme_presets_data.nim missing theme pack: " & id)
        let fnode = getFieldJ(item, "file")
        if fnode.kind == JString:
          let packPath = root / "assets" / "themes" / fnode.getStr()
          if fileExists(packPath):
            var pt = parseJson(readFile(packPath))
            let toks = getFieldJ(pt.root, "themeTokens")
            var pkeys: seq[string] = @[]
            addKeys(toks, pkeys)
            for k in pkeys:
              if not hasFieldJ(themeProps, k):
                fail(errors, "assets/themes/" & fnode.getStr() & " unknown token: " & k)
            for k in schemaKeys:
              if k == "windowControl": continue
              if not hasFieldJ(toks, k):
                discard
    if packCount == 0:
      fail(errors, "assets/themes/index.json has no theme packs")

  # 2. Every schema token must be parsed by theme_reskin_inc.nim.
  for k in schemaKeys:
    if k == "windowControl": continue
    if parserSrc.find("\"" & k & "\"") < 0:
      fail(errors, "theme_reskin_inc.nim does not parse schema token: " & k)
  for k in wcKeys:
    if parserSrc.find("\"" & k & "\"") < 0:
      fail(errors, "theme_reskin_inc.nim does not parse windowControl token: " & k)

  # 3. Kit modules must not use raw Color(r:...) constructors, and only
  #    kit.nim's initializer may name defaultDarkTheme().
  var kitDeclared: seq[string] = @[]
  for fname in kitPaths:
    let src = readFile(root / "src" / "widgets" / fname)
    var themeUses = 0
    for line in src.splitLines():
      if line.find("ui-lint-allow-color") < 0 and
         (line.find("Color(r:") >= 0 or line.find("rgbC(") >= 0):
        fail(errors, "src/widgets/" & fname & " contains raw color literal; use ThemeData tokens")
      if line.find("defaultDarkTheme()") >= 0: inc themeUses
      let st = line.strip()
      if st.startsWith("proc ui") and st.find("*(") >= 0:
        var nm = ""
        for ch in st[5 ..< st.len]:
          if ch in {'a'..'z', 'A'..'Z', '0'..'9', '_'}: nm.add(ch)
          else: break
        if nm.len > 0: kitDeclared.add(nm)
    if fname != "kit.nim" and themeUses > 0:
      fail(errors, "src/widgets/" & fname & " should use currentKitTheme(), not defaultDarkTheme()")
    if fname == "kit.nim" and themeUses > 1:
      fail(errors, "src/widgets/kit.nim should use currentKitTheme(), not defaultDarkTheme()")

  # 3b. Catalog coverage: every exported ui* proc must be listed.
  let comps = getFieldJ(catalog, "components")
  var catalogNames: seq[string] = @[]
  if comps.kind == JArray:
    for item in items(comps):
      let nm = getFieldJ(item, "name")
      if nm.kind == JString:
        let name = nm.getStr()
        catalogNames.add(name)
        let sig = getFieldJ(item, "signature")
        if sig.kind != JString or not sig.getStr().startsWith(name & "("):
          fail(errors, "assets/ui_catalog.json component " & name & " has malformed signature")
        let purpose = getFieldJ(item, "purpose")
        if purpose.kind != JString or purpose.getStr().strip().len == 0:
          fail(errors, "assets/ui_catalog.json component " & name & " needs a purpose")
  for nm in kitDeclared:
    if nm notin catalogNames:
      fail(errors, "assets/ui_catalog.json missing kit component: " & nm)
  for nm in catalogNames:
    if nm notin kitDeclared:
      fail(errors, "assets/ui_catalog.json lists unknown kit component: " & nm)
  # Catalog theme token list must mirror the schema ThemeTokens keys.
  let catTokens = getFieldJ(getFieldJ(catalog, "theme"), "tokens")
  var catTokenNames: seq[string] = @[]
  if catTokens.kind == JArray:
    for item in items(catTokens):
      if item.kind == JString: catTokenNames.add(item.getStr())
  for k in schemaKeys:
    if k notin catTokenNames:
      fail(errors, "assets/ui_catalog.json theme.tokens missing: " & k)
  for k in catTokenNames:
    if not hasFieldJ(themeProps, k):
      fail(errors, "assets/ui_catalog.json theme.tokens unknown: " & k)
  # Required params of each kit proc must appear in its catalog signature.
  for fname in kitPaths:
    let src = readFile(root / "src" / "widgets" / fname)
    var curName = ""
    var curSig = ""
    var inSig = false
    for line in src.splitLines():
      let st = line.strip()
      if st.startsWith("proc ui") and st.find("*(") >= 0:
        curName = ""
        for ch in st[5 ..< st.len]:
          if ch in {'a'..'z', 'A'..'Z', '0'..'9', '_'}: curName.add(ch)
          else: break
        curSig = if st.find("(") >= 0: st[st.find("(") + 1 .. ^1] else: ""
        inSig = st.find(")") < 0
      elif inSig and curName.len > 0:
        curSig.add(" " & st)
        if st.find(")") >= 0: inSig = false
      else:
        continue
      if not inSig and curName.len > 0:
        # find catalog entry
        for item in items(comps):
          let nm = getFieldJ(item, "name")
          if nm.kind == JString and nm.getStr() == curName:
            let csig = getFieldJ(item, "signature").getStr()
            # extract required parameter names (before '=' at top level)
            var depth = 0
            var part = ""
            var parts: seq[string] = @[]
            for ch in curSig:
              if ch in {'(', '[', '{'}: inc depth
              elif ch in {')', ']', '}'}: dec depth
              if ch == ';' and depth == 0:
                parts.add(part); part = ""
              else:
                part.add(ch)
            if part.strip().len > 0: parts.add(part)
            for p in parts:
              let ps = p.strip()
              if ps.len == 0 or ps.find('=') >= 0: continue
              let colon = ps.find(':')
              if colon <= 0: continue
              let pname = ps[0 ..< colon].strip()
              var valid = pname.len > 0
              for ch in pname:
                if ch notin {'a'..'z', 'A'..'Z', '0'..'9', '_'}: valid = false
              if valid and csig.find(pname) < 0:
                fail(errors, "assets/ui_catalog.json " & curName &
                     " signature missing required param: " & pname)
            break

  # 4. Showcase must not hardcode raw Color(r,g,b,a) literals.
  if showcaseSrc.find("Color(r:") >= 0:
    fail(errors, "src/app/wisp_showcase.nim contains raw Color(r:...) literal; use a theme token")

  if errors.len > 0:
    for e in errors:
      stderr.writeLine("UI LINT: " & e)
    return 1
  echo "ui_lint passed: theme schema/parser/assets in sync; catalog signatures/tokens in sync; kit/showcase token-clean."
  result = 0

proc main() {.raises.} =
  var root = "."
  for p in commandLineParams():
    if p.len > 0 and not p.startsWith("-"): root = p
  let rc = run(root)
  if rc != 0: quit(rc)

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(2)
