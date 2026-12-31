## Lightweight Typst-subset -> DocBlock preview transformer for the native
## wisp Markdown/Typst editor. Supports headings (=), bullets (-), numbered
## (+) lists, quotes, fenced code, rules, *strong*, _emphasis_, `raw`, $math$
## and #link("url")[label] / #raw("..."). Layer 4 (app): stdlib + core/widgets.

import std/strutils
import contracts/[geometry, style, typography_types]
import core/document_view

proc typstInline(text: string): seq[RichSpan] =
  result = @[]
  var buf = ""
  var i = 0
  while i < text.len:
    let ch = text[i]
    if ch == '\\' and i + 1 < text.len:
      buf.add(text[i + 1]); i += 2; continue
    if ch == '*' or ch == '_':
      let mark = ch
      if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
      var j = i + 1
      while j < text.len and text[j] != mark: inc j
      if j < text.len:
        let inner = text[i + 1 ..< j]
        if mark == '*': result.add(RichSpan(text: inner, bold: true))
        else: result.add(RichSpan(text: inner, italic: true))
        i = j + 1
      else:
        buf.add(mark); inc i
      continue
    if ch == '`' or ch == '$':
      let mark = ch
      if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
      var j = i + 1
      while j < text.len and text[j] != mark: inc j
      if j < text.len:
        result.add(RichSpan(text: text[i + 1 ..< j], code: true))
        i = j + 1
      else:
        buf.add(mark); inc i
      continue
    if ch == '#' and i + 5 < text.len and text[i ..< i + 6] == "#link(":
      var q0 = i + 6
      while q0 < text.len and text[q0] != '"': inc q0
      var q1 = q0 + 1
      while q1 < text.len and text[q1] != '"': inc q1
      var lb = q1 + 1
      while lb < text.len and text[lb] != '[': inc lb
      if q0 < text.len and q1 < text.len and lb < text.len:
        var rb = lb + 1
        while rb < text.len and text[rb] != ']': inc rb
        if rb < text.len:
          if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
          result.add(RichSpan(text: text[lb + 1 ..< rb],
                              href: text[q0 + 1 ..< q1], underline: true))
          i = rb + 1
          continue
    if ch == '#' and i + 5 < text.len and text[i ..< i + 6] == "#raw(":
      var q0 = i + 5
      while q0 < text.len and text[q0] != '"': inc q0
      var q1 = q0 + 1
      while q1 < text.len and text[q1] != '"': inc q1
      if q0 < text.len and q1 < text.len:
        if buf.len > 0: result.add(RichSpan(text: buf)); buf = ""
        result.add(RichSpan(text: text[q0 + 1 ..< q1], code: true))
        var endP = q1 + 1
        while endP < text.len and text[endP] != ')': inc endP
        i = if endP < text.len: endP + 1 else: text.len
        continue
    buf.add(ch)
    inc i
  if buf.len > 0: result.add(RichSpan(text: buf))
  if result.len == 0: result.add(RichSpan(text: " "))

proc typstBlocks*(src: string): seq[DocBlock] =
  ## Converts a Typst subset into document-view blocks for live preview.
  result = @[]
  var inCode = false
  var codeBuf = ""
  for raw in src.splitLines():
    let line = raw.strip(leading = false)
    let trimmed = line.strip()
    if trimmed.startsWith("```"):
      if inCode:
        result.add(DocBlock(kind: dbCode, spans: @[RichSpan(text: codeBuf)]))
        codeBuf = ""
        inCode = false
      else:
        inCode = true
      continue
    if inCode:
      if codeBuf.len > 0: codeBuf.add("\n")
      codeBuf.add(line)
      continue
    if trimmed.len == 0: continue
    if trimmed.startsWith("//") or trimmed.startsWith("#set ") or
       trimmed.startsWith("#show ") or trimmed.startsWith("#let ") or
       trimmed.startsWith("#import ") or trimmed.startsWith("#include "):
      continue
    var i = 0
    while i < line.len and line[i] == '=': inc i
    if i > 0 and i < line.len and line[i] == ' ':
      result.add(DocBlock(kind: dbHeading, headingLevel: int32(min(6, i)),
                          spans: typstInline(line[i + 1 .. ^1])))
    elif trimmed == "---" or trimmed == "***":
      result.add(DocBlock(kind: dbHorizontalRule))
    elif trimmed.startsWith("- "):
      let rest = trimmed[2 .. ^1]
      if rest.len >= 4 and rest[0] == '[' and rest[2] == ']' and rest[3] == ' ' and
         rest[1] in {' ', 'x', 'X'}:
        result.add(DocBlock(kind: dbTaskItem, taskId: "typstTask" & $result.len,
                            taskChecked: rest[1] in {'x', 'X'},
                            spans: typstInline(rest[4 .. ^1])))
      else:
        result.add(DocBlock(kind: dbListItem, ordered: false,
                            spans: typstInline(rest)))
    elif trimmed.startsWith("+ "):
      result.add(DocBlock(kind: dbListItem, ordered: true,
                          spans: typstInline(trimmed[2 .. ^1])))
    elif trimmed.startsWith("> "):
      result.add(DocBlock(kind: dbBlockQuote, spans: typstInline(trimmed[2 .. ^1])))
    else:
      result.add(DocBlock(kind: dbParagraph, spans: typstInline(trimmed)))
  if inCode and codeBuf.len > 0:
    result.add(DocBlock(kind: dbCode, spans: @[RichSpan(text: codeBuf)]))
