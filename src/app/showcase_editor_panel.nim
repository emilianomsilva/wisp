## Showcase tab: native rich Markdown / Typst editor with live preview,
## IDE-style theme cycle, file open/save/new and persistent session state.
## Layer 4 (app): widgets + editor_typst helper.

import std/[os, strutils, syncio]
import contracts/[events, geometry, style, typography_types, widget_types]
import core/document_view
import widgets/widgets
import ./[showcase_kit_panels, editor_typst]

const IdeThemeCount = 13'i32

proc ideThemeId(i: int32): string =
  let n = ((i mod IdeThemeCount) + IdeThemeCount) mod IdeThemeCount
  case n
  of 0'i32: "one-dark"
  of 1'i32: "dracula"
  of 2'i32: "nord"
  of 3'i32: "catppuccin-mocha"
  of 4'i32: "tokyo-night"
  of 5'i32: "rose-pine"
  of 6'i32: "gruvbox-dark"
  of 7'i32: "solarized-dark"
  of 8'i32: "catppuccin-latte"
  of 9'i32: "gruvbox-light"
  of 10'i32: "nord-light"
  of 11'i32: "solarized-light"
  else: "adwaita-light"

proc ideThemeLabel(i: int32): string =
  let n = ((i mod IdeThemeCount) + IdeThemeCount) mod IdeThemeCount
  case n
  of 0'i32: "One Dark"
  of 1'i32: "Dracula"
  of 2'i32: "Nord"
  of 3'i32: "Catppuccin Mocha"
  of 4'i32: "Tokyo Night"
  of 5'i32: "Rosé Pine"
  of 6'i32: "Gruvbox Dark"
  of 7'i32: "Solarized Dark"
  of 8'i32: "Catppuccin Latte"
  of 9'i32: "Gruvbox Light"
  of 10'i32: "Nord Light"
  of 11'i32: "Solarized Light"
  else: "Adwaita Light"

proc defaultMarkdown(): string =
  "# wisp rich Markdown editor\n\n" &
  "A **pure Nimony** Markdown/Typst editor with live preview, IDE themes and\n" &
  "persistent session state.\n\n" &
  "## Features\n\n" &
  "- Native text area with line numbers and undo/redo\n" &
  "- Live rendered preview (Markdown and Typst subset)\n" &
  "- One Dark, Dracula, Nord, Catppuccin, Tokyo Night, Solarized, Gruvbox...\n" &
  "- Window size, theme, mode, path and draft saved automatically\n\n" &
  "```nim\n" &
  "let theme = themeByName(\"one-dark\")\n" &
  "echo \"hello from wisp editor\"\n" &
  "```\n\n" &
  "> Tip: click the source area and type. Switch to Typst with the toolbar.\n"

proc defaultTypst(): string =
  "= wisp Typst editor\n\n" &
  "A native *Typst* editing mode with live preview and IDE themes.\n\n" &
  "== Highlights\n\n" &
  "- Headings with = and ==\n" &
  "- Lists, quotes and fenced code blocks\n" &
  "- Inline *strong*, _emphasis_, `raw` and $math$\n" &
  "- Links via #link(\"https://wisp.dev\")[wisp]\n\n" &
  "```\n" &
  "let layout = compute(width: 100%)\n" &
  "```\n\n" &
  "> Edit this file and save it with the toolbar.\n"

proc editorEnsureDefaults(kit: ShowcaseKitState) =
  if kit.edPath.len == 0:
    kit.edPath = getHomeDir() / (if kit.edMode == 1'i32: "wisp-note.typ" else: "wisp-note.md")
  if kit.edText.len == 0:
    kit.edText = if kit.edMode == 1'i32: defaultTypst() else: defaultMarkdown()

proc editorOpen(kit: ShowcaseKitState) =
  try:
    if not fileExists(kit.edPath):
      kit.edStatus = "File not found: " & kit.edPath; kit.edStatusError = true
    else:
      kit.edText = readFile(kit.edPath)
      kit.edDirty = false
      kit.edStatus = "Opened " & kit.edPath
      kit.edStatusError = false
  except ErrorCode:
    kit.edStatus = "Could not open " & kit.edPath
    kit.edStatusError = true

proc editorSave(kit: ShowcaseKitState) =
  try:
    writeFile(kit.edPath, kit.edText)
    kit.edDirty = false
    kit.edStatus = "Saved " & kit.edPath
    kit.edStatusError = false
  except ErrorCode:
    kit.edStatus = "Could not save " & kit.edPath
    kit.edStatusError = true

proc editorNew(kit: ShowcaseKitState) =
  kit.edText = if kit.edMode == 1'i32: defaultTypst() else: defaultMarkdown()
  kit.edDirty = true
  kit.edStatus = if kit.edMode == 1'i32: "New Typst document" else: "New Markdown document"
  kit.edStatusError = false

proc editorSelectMode(kit: ShowcaseKitState; mode: int32) =
  kit.edMode = mode
  kit.edStatus = if mode == 1'i32: "Mode: Typst" else: "Mode: Markdown"
  kit.edStatusError = false

proc editorThemeIdx(kit: ShowcaseKitState): int32 =
  let cur = kit.themeFamily.toLowerAscii()
  for i in 0 ..< 13:
    if ideThemeId(int32(i)).toLowerAscii() == cur: return int32(i)
  -1'i32

proc editorCycleTheme(kit: ShowcaseKitState; delta: int32) =
  var idx = editorThemeIdx(kit)
  if idx < 0'i32:
    idx = if delta > 0'i32: -1'i32 else: 0'i32
  idx = ((idx + delta) mod IdeThemeCount + IdeThemeCount) mod IdeThemeCount
  kit.themeFamily = ideThemeId(idx)
  kit.edStatus = "Theme: " & ideThemeLabel(idx)
  kit.edStatusError = false

proc editorThemeName(kit: ShowcaseKitState): string =
  if kit.themeFamily.len == 0: return "Obsidian / Porcelain"
  let info = themePackInfo(kit.themeFamily)
  if info.name.len > 0: info.name else: kit.themeFamily

proc editorCountOccurrences*(text, needle: string): int =
  result = 0
  if needle.len == 0 or text.len < needle.len: return 0
  var i = 0
  while i + needle.len <= text.len:
    if text[i ..< i + needle.len] == needle:
      inc result
      i += needle.len
    else:
      inc i

proc editorReplaceAll*(kit: ShowcaseKitState) =
  if kit.edFind.len == 0:
    kit.edStatus = "Enter text to find first"
    kit.edStatusError = true
    return
  let count = editorCountOccurrences(kit.edText, kit.edFind)
  if count == 0:
    kit.edStatus = "No matches for: " & kit.edFind
    kit.edStatusError = true
    return
  kit.edText = kit.edText.replace(kit.edFind, kit.edReplace)
  kit.edDirty = true
  kit.edStatus = "Replaced " & $count & " occurrence(s)"
  kit.edStatusError = false

proc editorModeButton(kit: ShowcaseKitState; mode: int32; label: string; th: ThemeData): Widget =
  var b = uiButton(label, id = "edMode" & $mode,
    variant = (if kit.edMode == mode: bvPrimary else: bvDefault), theme = th,
    onPress = proc () {.closure.} = editorSelectMode(kit, mode))
  b.fixedW = 104.0'f32
  b

proc editorCountWords(text: string): int =
  result = 0
  var inWord = false
  for ch in text:
    if ch in {' ', '\t', '\n', '\r'}:
      inWord = false
    elif not inWord:
      inWord = true
      inc result

proc buildEditorTab*(kit: ShowcaseKitState; th: ThemeData): Widget =
  editorEnsureDefaults(kit)
  let themeName = editorThemeName(kit)
  let pathField = textInput(id = "edPath", text = kit.edPath,
    placeholder = "path/to/document.md", theme = th,
    onEvent = proc (ev: UiEvent) {.closure.} =
      if ev.kind == evChange:
        kit.edPath = ev.payload)
  let toolbar = wrap(id = "edToolbar", gap = th.spacingSm, crossAlign = caaCenter, children = @[
    editorModeButton(kit, 0'i32, "Markdown", th),
    editorModeButton(kit, 1'i32, "Typst", th),
    uiButton("Prev theme", id = "edThemePrev", variant = bvGhost,
      iconName = "chevron-left", theme = th,
      onPress = proc () {.closure.} = editorCycleTheme(kit, -1'i32)),
    chip(id = "edThemeChip", label = themeName, selected = false, theme = th),
    uiButton("Next theme", id = "edThemeNext", variant = bvGhost,
      iconName = "chevron-right", theme = th,
      onPress = proc () {.closure.} = editorCycleTheme(kit, 1'i32)),
    uiButton(if kit.edPreviewOpen: "Hide preview" else: "Show preview",
      id = "edPreviewToggle", variant = bvDefault, theme = th,
      onPress = proc () {.closure.} = kit.edPreviewOpen = not kit.edPreviewOpen),
    uiButton("New", id = "edNew", variant = bvGhost, theme = th,
      onPress = proc () {.closure.} = editorNew(kit)),
    uiButton("Open", id = "edOpen", variant = bvDefault, theme = th,
      onPress = proc () {.closure.} = editorOpen(kit)),
    uiButton("Save", id = "edSave", variant = bvPrimary, iconName = "save",
      theme = th, onPress = proc () {.closure.} = editorSave(kit))
  ])
  let pathRow = uiHStack(@[
    uiText("FILE", ktrCaption, th.textMuted, theme = th),
    expanded(child = pathField)
  ], gap = kspSm, theme = th)
  let findField = textInput(id = "edFind", text = kit.edFind,
    placeholder = "Find (literal text)", theme = th,
    onEvent = proc (ev: UiEvent) {.closure.} =
      if ev.kind == evChange:
        kit.edFind = ev.payload)
  let replaceField = textInput(id = "edReplace", text = kit.edReplace,
    placeholder = "Replace with", theme = th,
    onEvent = proc (ev: UiEvent) {.closure.} =
      if ev.kind == evChange:
        kit.edReplace = ev.payload)
  let findRow = uiHStack(@[
    uiText("FIND", ktrCaption, th.textMuted, theme = th),
    expanded(child = findField),
    expanded(child = replaceField),
    uiButton("Replace all", id = "edReplaceAll", variant = bvDefault,
      theme = th, onPress = proc () {.closure.} = editorReplaceAll(kit))
  ], gap = kspSm, theme = th)

  let lines = max(1, kit.edText.splitLines().len)
  let words = editorCountWords(kit.edText)
  let srcTitle = uiHStack(@[
    uiText(if kit.edMode == 1'i32: "TYPST SOURCE" else: "MARKDOWN SOURCE",
           ktrCaption, th.textMuted, theme = th),
    expanded(child = sizedBox()),
    uiText($lines & " lines · " & $words & " words", ktrCaption, th.textMuted, theme = th)
  ], gap = kspSm, theme = th)
  let source = textArea(id = "showcaseEdSource", text = kit.edText,
    showLineNumbers = true, wordWrap = true, monospace = true,
    currentLineHighlight = true, theme = th, fixedH = 500.0'f32,
    syntax = (if kit.edMode == 1'i32: slTypst else: slMarkdown),
    onEvent = proc (ev: UiEvent) {.closure.} =
      if ev.kind == evChange and ev.targetId == "showcaseEdSource":
        kit.edText = ev.payload
        kit.edDirty = true
        kit.edStatus = "Editing " & kit.edPath
        kit.edStatusError = false)
  let sourcePane = container(id = "edSourcePane", bg = th.bgSurface,
    border = th.border, borderWidth = th.borderWidth, radius = th.radiusMd,
    padding = padAll(th.spacingSm), theme = th,
    child = column(id = "edSourceCol", gap = th.spacingXs,
      children = @[srcTitle, source]))

  var bodyChildren: seq[Widget] = @[expanded(child = sourcePane)]
  if kit.edPreviewOpen:
    let previewTitle = uiHStack(@[
      uiText(if kit.edMode == 1'i32: "TYPST PREVIEW" else: "MARKDOWN PREVIEW",
             ktrCaption, th.textMuted, theme = th),
      expanded(child = sizedBox()),
      uiText(themeName, ktrCaption, th.textMuted, theme = th)
    ], gap = kspSm, theme = th)
    var previewContent: Widget
    if kit.edMode == 1'i32:
      let blocks = typstBlocks(kit.edText)
      previewContent = documentView(id = "edPreviewTypst", blocks = blocks,
        blocksVersion = markdownContentHash(kit.edText) + 1'i32, theme = th)
    else:
      previewContent = uiMarkdown("edPreviewMd", kit.edText, theme = th)
    let previewPane = container(id = "edPreviewPane", bg = th.bgSurface,
      border = th.border, borderWidth = th.borderWidth, radius = th.radiusMd,
      padding = padAll(th.spacingSm), theme = th,
      child = column(id = "edPreviewCol", gap = th.spacingXs,
        children = @[previewTitle,
          singleChildScroll(id = "edPreviewScroll", fixedH = 500.0'f32,
            theme = th, child = previewContent)]))
    bodyChildren.add(expanded(child = previewPane))
  let bodyRow = row(id = "edBody", gap = th.spacingMd, crossAlign = caaStart,
    children = bodyChildren)
  let statusColor = if kit.edStatusError: th.danger else: th.textMuted
  let statusRow = uiHStack(@[
    uiStatusDot("edStatusDot", if kit.edStatusError: ktnDanger else: ktnSuccess, theme = th),
    uiText((if kit.edMode == 1'i32: "Typst" else: "Markdown") & " · " & themeName,
           ktrCaption, th.textMuted, theme = th),
    uiText("· " & $lines & " lines · " & $words & " words",
           ktrCaption, th.textMuted, theme = th),
    if kit.edDirty: uiText("· unsaved", ktrCaption, th.warning, theme = th)
    else: uiText("· saved", ktrCaption, th.textMuted, theme = th),
    expanded(child = sizedBox()),
    uiText(kit.edStatus, ktrCaption, statusColor, theme = th)
  ], gap = kspSm, theme = th)

  uiSection("edTab", "Rich Markdown / Typst editor",
    description = "Native editor with live preview, IDE-style theme packs, file open/save and automatic state persistence.",
    children = @[
      uiCard("edShell", theme = th, children = @[
        toolbar, pathRow, findRow, bodyRow, statusRow
      ])
    ])
