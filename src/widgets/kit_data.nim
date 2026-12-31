## Kit data & content widgets: sortable/paginated grid helpers, tree view,
## breadcrumbs, pagination, code editor, diff viewer, markdown, gallery,
## avatar group, status dot, reorderable list.
## Layer 2.5 (widgets): imports contracts/*, core/document_view and sibling modules ONLY.

import std/strutils
import contracts/[events, geometry, nodes, style, typography_types, widget_types]
import core/document_view
import ./[catalog, catalog_chrome, catalog_icons, catalog_media, catalog_surfaces,
          constraints, gesture_dispatch, kit, kit_feedback, navigator, theme, widget_types]

proc sortRowsByColumn*(rows: seq[seq[string]]; col: int32; asc = true): seq[seq[string]] =
  ## Stable insertion sort (no closures/generics) over string cells.
  result = rows
  for i in 1 ..< result.len:
    let cur = result[i]
    let curKey = if col >= 0'i32 and int(col) < cur.len: cur[int(col)].toLowerAscii() else: ""
    var j = i - 1
    while j >= 0:
      let prevKey = if col >= 0'i32 and int(col) < result[j].len: result[j][int(col)].toLowerAscii() else: ""
      let before = if asc: curKey < prevKey else: curKey > prevKey
      if not before: break
      result[j + 1] = result[j]
      dec j
    result[j + 1] = cur

proc paginateRows*(rows: seq[seq[string]]; page: int32; pageSize: int32): seq[seq[string]] =
  if pageSize <= 0'i32: return rows
  let p = max(0'i32, page)
  let start = int(p) * int(pageSize)
  let last = min(rows.len, start + int(pageSize))
  result = @[]
  for i in start ..< last: result.add(rows[i])

proc pageCountOf*(totalRows: int; pageSize: int32): int32 =
  if pageSize <= 0'i32: 1'i32
  else: int32(max(1, (totalRows + int(pageSize) - 1) div int(pageSize)))

proc makePageCb(cb: nil proc (page: int32) {.closure.}; p: int32): nil proc () {.closure.} =
  if cb == nil: return nil
  let cbref = cb
  let target = p
  result = proc () {.closure.} = cbref(target)

proc uiPagination*(id: string; page: int32; pageCount: int32;
                   onPage: nil proc (page: int32) {.closure.} = nil;
                   theme = currentKitTheme()): Widget =
  let total = max(1'i32, pageCount)
  let cur = clamp(page, 0'i32, total - 1'i32)
  var btns: seq[Widget] = @[]
  if cur > 0'i32:
    btns.add(uiButton("‹", id & ":prev", variant = bvGhost,
                      onPress = makePageCb(onPage, cur - 1'i32), theme = theme))
  let startP = max(0'i32, min(cur - 2'i32, total - 5'i32))
  let endP = min(total - 1'i32, startP + 4'i32)
  for p in startP .. endP:
    let activeVariant = if p == cur: bvPrimary else: bvGhost
    btns.add(uiButton($(p + 1'i32), id & ":p:" & $(p + 1'i32), variant = activeVariant,
                      onPress = makePageCb(onPage, p), theme = theme))
  if cur < total - 1'i32:
    btns.add(uiButton("›", id & ":next", variant = bvGhost,
                      onPress = makePageCb(onPage, cur + 1'i32), theme = theme))
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = btns)

proc uiDataGrid*(id: string; columns: seq[TableColSpec]; rows: seq[seq[string]];
                 sortCol = -1'i32; sortAsc = true; page = 0'i32; pageSize = 0'i32;
                 selectedRow = -1'i32; sortable = true; loading = false;
                 emptyText = "No rows";
                 onPage: nil proc (page: int32) {.closure.} = nil;
                 onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                 theme = currentKitTheme()): Widget =
  if loading:
    return uiCard(id = id, theme = theme, children = @[
      uiSpinner(id = id & ":spin", theme = theme),
      uiSkeletonText(id = id & ":skel", lines = 3'i32, theme = theme)
    ])
  if rows.len == 0:
    return uiEmptyState(id = id, title = emptyText, theme = theme)
  var cols: seq[TableColSpec] = @[]
  for c in columns:
    var cc = c
    if sortable: cc.sortable = true
    cols.add(cc)
  var data = rows
  if sortCol >= 0'i32: data = sortRowsByColumn(data, sortCol, sortAsc)
  let totalPages = pageCountOf(data.len, pageSize)
  let cur = clamp(page, 0'i32, max(0'i32, totalPages - 1'i32))
  let shown = paginateRows(data, cur, pageSize)
  var tbl = table(id = id & ":table", columns = cols, rows = shown,
                  selectedIndex = (if selectedRow >= 0'i32: selectedRow + 1'i32 else: 0'i32),
                  onEvent = onEvent, theme = theme)
  var ch: seq[Widget] = @[tbl]
  if pageSize > 0'i32 and totalPages > 1'i32:
    ch.add(uiPagination(id = id & ":pager", page = cur, pageCount = totalPages,
                        onPage = onPage, theme = theme))
  column(id = id, gap = kitSpace(theme, kspSm), crossAlign = caaStretch, children = ch)

type
  KitTreeNode* = object
    id*: string
    label*: string
    children*: seq[KitTreeNode]
    expanded*: bool
  KitDiffKind* = enum
    kdkSame, kdkAdded, kdkRemoved
  KitDiffLine* = object
    text*: string
    kind*: KitDiffKind

proc buildTreeNodes(prefix: string; nodes: seq[KitTreeNode];
                    theme: ThemeData): seq[Widget] =
  result = @[]
  for i, nd in nodes:
    let nid = if nd.id.len > 0: nd.id else: prefix & ":" & $i
    if nd.children.len > 0:
      let body = column(id = nid & ":body", gap = kitSpace(theme, kspXs),
                        padding = padAll(kitSpace(theme, kspSm)),
                        children = buildTreeNodes(nid, nd.children, theme))
      result.add(expansionTile(id = nid, header = text(id = nid & ":label", text = nd.label, theme = theme),
                               body = body, initiallyExpanded = nd.expanded, theme = theme))
    else:
      result.add(text(id = nid & ":label", text = nd.label, theme = theme))

proc uiTree*(id: string; nodes: seq[KitTreeNode]; theme = currentKitTheme()): Widget =
  column(id = id, gap = kitSpace(theme, kspXs), children = buildTreeNodes(id, nodes, theme))

proc uiBreadcrumbs*(id: string; items: seq[string]; theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i, it in items:
    if i > 0:
      ch.add(text(id = id & ":sep:" & $i, text = "/", fontSize = theme.fontSizeSm,
                  color = theme.textMuted, theme = theme))
    ch.add(text(id = id & ":item:" & $i, text = it, fontSize = theme.fontSizeSm,
                color = if i == items.high: theme.textMain else: theme.textMuted,
                theme = theme))
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = ch)

proc isCodeKeyword(w: string): bool =
  let k = w.toLowerAscii()
  k in ["proc", "func", "method", "let", "var", "const", "type", "if", "elif",
        "else", "for", "while", "return", "import", "from", "as", "when", "case",
        "of", "object", "ref", "enum", "true", "false", "nil", "discard", "echo",
        "def", "class", "async", "await", "export", "in", "not", "and", "or",
        "try", "except", "finally", "raise", "yield", "lambda", "pass", "with"]

proc tokenizeCodeLine(line: string; th: ThemeData): seq[RichSpan] =
  ## Lightweight lexical highlighting: keywords, strings, comments, numbers.
  result = @[]
  var i = 0
  var buf = ""
  while i < line.len:
    let ch = line[i]
    if ch in {' ', '\t'}:
      buf.add(ch); inc i; continue
    if buf.len > 0:
      result.add(RichSpan(text: buf)); buf = ""
    if ch == '#' or (ch == '/' and i + 1 < line.len and line[i + 1] == '/'):
      result.add(RichSpan(text: line[i .. ^1], color: th.textMuted, hasColor: true, italic: true))
      return
    if ch in {'"', '\''}:
      let q = ch
      var j = i + 1
      while j < line.len and line[j] != q:
        if line[j] == '\\' and j + 1 < line.len: j += 1
        inc j
      let endI = min(line.len, j + 1)
      result.add(RichSpan(text: line[i ..< endI], color: th.success, hasColor: true))
      i = endI; continue
    if ch in {'0'..'9'}:
      var j = i
      while j < line.len and (line[j] in {'0'..'9', '.', 'x', 'X', 'a'..'f', 'A'..'F', '_'}): inc j
      result.add(RichSpan(text: line[i ..< j], color: th.warning, hasColor: true))
      i = j; continue
    if ch in {'a'..'z', 'A'..'Z', '_'}:
      var j = i
      while j < line.len and (line[j] in {'a'..'z', 'A'..'Z', '0'..'9', '_'}): inc j
      let word = line[i ..< j]
      if isCodeKeyword(word):
        result.add(RichSpan(text: word, color: th.accentFg, hasColor: true, bold: true))
      else:
        result.add(RichSpan(text: word, color: th.textMain, hasColor: true))
      i = j; continue
    result.add(RichSpan(text: $ch, color: th.textMain, hasColor: true))
    inc i
  if buf.len > 0: result.add(RichSpan(text: buf))
  if result.len == 0: result.add(RichSpan(text: " "))

proc uiCodeView*(id: string; code: string; language = "nim";
                 showLineNumbers = true; theme = currentKitTheme()): Widget =
  ## Read-only syntax-highlighted code viewer (keywords/strings/comments/numbers).
  var rows: seq[Widget] = @[]
  let lines = code.splitLines()
  for i, line in lines:
    var ch: seq[Widget] = @[]
    if showLineNumbers:
      ch.add(text(id = id & ":ln:" & $i, text = $((i + 1'i32)), fontSize = theme.fontSizeSm,
                  color = theme.textMuted, theme = theme))
    let spans = tokenizeCodeLine(line, theme)
    var codeW = richText(id = id & ":line:" & $i, spans = spans, theme = theme)
    codeW.styleNormal.fontSize = theme.fontSizeSm
    codeW.styleNormal.monospace = true
    codeW.styleNormal.lineHeight = theme.fontSizeSm * theme.lineHeightRatio
    ch.add(expanded(child = codeW))
    rows.add(row(id = id & ":row:" & $i, gap = kitSpace(theme, kspSm),
                 crossAlign = caaCenter, children = ch))
  container(id = id, bg = theme.bgSurface, border = theme.border,
            borderWidth = theme.borderWidth, radius = theme.radiusMd,
            padding = padAll(kitSpace(theme, kspSm)), theme = theme,
            child = column(id = id & ":col", gap = 0.0'f32, children = rows))

proc uiCodeEditor*(id: string; text = ""; showLineNumbers = true;
                   language = "nim"; readOnly = false;
                   theme = currentKitTheme()): Widget =
  if readOnly:
    return uiCodeView(id = id, code = text, language = language,
                      showLineNumbers = showLineNumbers, theme = theme)
  let lang = language.toLowerAscii()
  let syn = if lang == "markdown" or lang == "md": slMarkdown
            elif lang == "typst" or lang == "typ": slTypst
            elif lang == "nim": slNim
            else: slNone
  textArea(id = id, text = text, showLineNumbers = showLineNumbers,
           wordWrap = false, monospace = true, theme = theme, syntax = syn)

proc uiDiffViewer*(id: string; lines: seq[KitDiffLine]; theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i, ln in lines:
    let bg = case ln.kind
      of kdkAdded: stateLayer(theme.bgSurface, theme.success, 0.14'f32)
      of kdkRemoved: stateLayer(theme.bgSurface, theme.danger, 0.14'f32)
      of kdkSame: theme.bgSurface
    var t = text(id = id & ":line:" & $i, text = ln.text, theme = theme)
    t.styleNormal.monospace = true
    t.styleNormal.fontSize = theme.fontSizeSm
    t.styleNormal.bgColor = bg
    ch.add(container(id = id & ":row:" & $i, bg = bg, border = theme.border,
                     borderWidth = 0.0'f32, padding = padXY(theme.spacingSm, kitSpace(theme, kspXs) / 2.0'f32),
                     theme = theme, child = t))
  container(id = id, bg = theme.bgSurface, border = theme.border,
            borderWidth = theme.borderWidth, radius = theme.radiusMd,
            padding = padAll(kitSpace(theme, kspXs)), theme = theme,
            child = column(id = id & ":col", gap = 0.0'f32, children = ch))

proc parseInlineSpans(text: string): seq[RichSpan] =
  ## Inline markdown: **bold**, `code`, [label](href).
  result = @[]
  var i = 0
  var buf = ""
  while i < text.len:
    if i + 1 < text.len and text[i] == '*' and text[i + 1] == '*':
      if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
      var j = i + 2
      while j + 1 < text.len and not (text[j] == '*' and text[j + 1] == '*'): inc j
      let inner = if j + 1 < text.len: text[i + 2 ..< j] else: text[i + 2 .. ^1]
      result.add(RichSpan(text: inner, bold: true))
      i = if j + 1 < text.len: j + 2 else: text.len
    elif text[i] == '`':
      if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
      var j = i + 1
      while j < text.len and text[j] != '`': inc j
      result.add(RichSpan(text: text[i + 1 ..< min(j, text.len)], code: true))
      i = if j < text.len: j + 1 else: text.len
    elif text[i] == '[':
      if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
      var closeB = -1
      for j in i + 1 ..< text.len:
        if text[j] == ']': closeB = j; break
      if closeB > 0 and closeB + 1 < text.len and text[closeB + 1] == '(':
        var closeP = -1
        for j in closeB + 2 ..< text.len:
          if text[j] == ')': closeP = j; break
        if closeP > 0:
          result.add(RichSpan(text: text[i + 1 ..< closeB],
                              href: text[closeB + 2 ..< closeP], underline: true))
          i = closeP + 1
          continue
      buf.add(text[i]); inc i
    else:
      buf.add(text[i]); inc i
  if buf.len > 0: result.add(RichSpan(text: buf))

proc parseMarkdownBlocks(md: string): seq[DocBlock] =
  ## Markdown -> DocBlock: headings, bullet/ordered/task lists, quotes, code
  ## fences, rules, paragraphs, with inline bold/code/link spans.
  result = @[]
  var inCode = false
  var codeBuf = ""
  for raw in md.splitLines():
    let line = raw.strip(leading = false)
    if line.strip() == "```":
      if inCode:
        result.add(DocBlock(kind: dbCode, spans: @[RichSpan(text: codeBuf)]))
        codeBuf = ""
        inCode = false
      else: inCode = true
      continue
    if inCode:
      if codeBuf.len > 0: codeBuf.add("\n")
      codeBuf.add(line)
      continue
    if line.len == 0: continue
    var i = 0
    while i < line.len and line[i] == '#': inc i
    if i > 0 and i < line.len and line[i] == ' ':
      result.add(DocBlock(kind: dbHeading, headingLevel: int32(i),
                          spans: parseInlineSpans(line[i + 1 .. ^1])))
    elif line.startsWith("- [") and line.len >= 6 and line[5] == ']':
      result.add(DocBlock(kind: dbTaskItem, taskChecked: line[3] == 'x' or line[3] == 'X',
                          spans: parseInlineSpans(line[6 .. ^1])))
    elif line.startsWith("- ") or line.startsWith("* "):
      result.add(DocBlock(kind: dbListItem, spans: parseInlineSpans(line[2 .. ^1])))
    elif line.len > 3 and line[0] in {'0'..'9'} and line[1] == '.' and line[2] == ' ':
      result.add(DocBlock(kind: dbListItem, ordered: true, spans: parseInlineSpans(line[3 .. ^1])))
    elif line.startsWith("> "):
      result.add(DocBlock(kind: dbBlockQuote, spans: parseInlineSpans(line[2 .. ^1])))
    elif line.strip() == "---":
      result.add(DocBlock(kind: dbHorizontalRule))
    else:
      result.add(DocBlock(kind: dbParagraph, spans: parseInlineSpans(line)))
  if inCode and codeBuf.len > 0:
    result.add(DocBlock(kind: dbCode, spans: @[RichSpan(text: codeBuf)]))

proc markdownContentHash*(markdown: string): int32 =
  ## Stable FNV-1a content hash for document cache keys (avoids stale previews
  ## when block count is unchanged but text changed).
  var h = 2166136261'u32
  for ch in markdown:
    h = (h xor uint32(ord(ch))) * 16777619'u32
  int32(h and 0x7fffffff'u32)

proc uiMarkdown*(id: string; markdown: string; theme = currentKitTheme()): Widget =
  let blocks = parseMarkdownBlocks(markdown)
  documentView(id = id, blocks = blocks,
               blocksVersion = markdownContentHash(markdown) + 1'i32, theme = theme)

proc uiGallery*(id: string; imageIds: seq[string]; thumbW = 120.0'f32;
                thumbH = 80.0'f32; theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i, imgId in imageIds:
    ch.add(imageWidget(id = id & ":img:" & $i, imgId = imgId, w = thumbW, h = thumbH,
                       fit = bfCover, semanticLabel = "Image " & $(i + 1), theme = theme))
  wrap(id = id, gap = kitSpace(theme, kspSm), children = ch)

proc uiLightbox*(id: string; imgId: string; open = true;
                 theme = currentKitTheme()): Widget =
  uiDialog(id = id, title = "", content = imageWidget(id = id & ":img", imgId = imgId,
           semanticLabel = "Image preview", theme = theme), open = open, theme = theme)

proc uiAvatarGroup*(id: string; initials: seq[string]; maxVisible = 4'i32;
                    theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  let lim = min(int32(initials.len), max(0'i32, maxVisible))
  let r = theme.controlHeightSm * 0.5'f32
  for i in 0 ..< int(lim):
    ch.add(avatar(id = id & ":av:" & $i, initials = initials[i], radius = r, theme = theme))
  if int32(initials.len) > lim:
    ch.add(uiText("+" & $(int32(initials.len) - lim), ktrCaption, theme.textMuted, theme = theme))
  row(id = id, gap = kitSpace(theme, kspXs), crossAlign = caaCenter, children = ch)

proc uiStatusDot*(id: string; tone = ktnSuccess; theme = currentKitTheme()): Widget =
  let (bg, brd, fg) = kitToneColors(theme, tone)
  discard brd; discard fg
  let d = theme.spacingSm
  container(id = id, bg = bg, border = theme.border, borderWidth = 0.0'f32,
            radius = d * 0.5'f32, fixedW = d, fixedH = d, theme = theme)

type
  ReorderTracker* = object
    activeFrom*: int32
    accY*: float32
    active*: bool

proc dragReorderStep*(ev: UiEvent; fromIdx: int32; tracker: var ReorderTracker;
                      rowHeight: float32; count: int): tuple[toIdx: int32, moved: bool] =
  ## Pure pointer-drag reorder helper: accumulates vertical pan deltas and
  ## reports a new row index when crossing half a row height.
  result = (toIdx: fromIdx, moved: false)
  if count <= 1 or rowHeight <= 0.0'f32: return
  case ev.kind
  of evPanStart:
    tracker.active = true
    tracker.activeFrom = fromIdx
    tracker.accY = 0.0'f32
  of evPanUpdate:
    if not tracker.active:
      tracker.active = true
      tracker.activeFrom = fromIdx
      tracker.accY = 0.0'f32
    tracker.accY += ev.deltaY
    let steps = int(tracker.accY / rowHeight)
    if steps != 0:
      let target = clamp(int32(int(fromIdx) + steps), 0'i32, int32(count - 1))
      tracker.accY = 0.0'f32
      if target != fromIdx:
        result = (toIdx: target, moved: true)
  of evPanEnd:
    tracker.active = false
    tracker.accY = 0.0'f32
  else: discard

proc moveRow*[T](rows: seq[T]; fromIdx, toIdx: int): seq[T] =
  ## Pure reorder helper for drag/reorder lists.
  result = rows
  if fromIdx < 0 or fromIdx >= rows.len or toIdx < 0 or toIdx >= rows.len or fromIdx == toIdx:
    return
  let item = result[fromIdx]
  var tmp: seq[T] = @[]
  for i in 0 ..< result.len:
    if i != fromIdx: tmp.add(result[i])
  result = @[]
  var ti = 0
  for i in 0 ..< rows.len:
    if i == toIdx:
      result.add(item)
    else:
      if ti < tmp.len: result.add(tmp[ti])
      inc ti

proc uiSortableList*(id: string; rows: seq[string];
                     onMove: nil proc (fromIdx, toIdx: int32) {.closure.} = nil;
                     theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i, r in rows:
    let upCb: nil proc () {.closure.} =
      if onMove != nil and i > 0:
        let cb = onMove
        proc () {.closure.} = cb(int32(i), int32(i - 1))
      else: nil
    let downCb: nil proc () {.closure.} =
      if onMove != nil and i < rows.high:
        let cb = onMove
        proc () {.closure.} = cb(int32(i), int32(i + 1))
      else: nil
    var rowCard = uiCard(id = id & ":row:" & $i, theme = theme, children = @[
      row(id = id & ":r:" & $i, gap = kitSpace(theme, kspSm), crossAlign = caaCenter, children = @[
        fallbackIcon(id = id & ":grip:" & $i, kind = ikMoreVertical, size = theme.iconSizeSm, theme = theme),
        expanded(child = text(id = id & ":t:" & $i, text = r, theme = theme)),
        uiIconButton(ikArrowUp, "Move up", id & ":up:" & $i, onPress = upCb, theme = theme),
        uiIconButton(ikArrowDown, "Move down", id & ":down:" & $i, onPress = downCb, theme = theme)
      ])
    ])
    if onMove != nil and rows.len > 1:
      let cb = onMove
      let ridx = int32(i)
      let rowH = theme.controlHeightMd + theme.spacingSm
      rowCard = gestureDetector(id = id & ":drag:" & $i, child = rowCard,
        onGesture = proc (ev: UiEvent) {.closure.} =
          if ev.kind == evPanUpdate and abs(ev.deltaY) >= rowH * 0.5'f32:
            let target = clamp(ridx + (if ev.deltaY > 0.0'f32: 1'i32 else: -1'i32),
                               0'i32, int32(rows.len - 1))
            if target != ridx: cb(ridx, target))
    ch.add(rowCard)
  column(id = id, gap = kitSpace(theme, kspXs), children = ch)
