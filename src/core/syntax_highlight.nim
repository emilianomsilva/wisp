## Lightweight zero-dependency syntax highlighting for editable text areas.
## Pure Nimony lexers for Markdown, Typst and Nim producing colored
## DecorationRuns in document rune coordinates. Rules are inspired by the
## FOSS TextMate grammars (VS Code Markdown, Typst) and highlight.js/prism
## keyword/comment/string rules, transcribed as compact tables (no external
## runtime or grammar files). Layer 2 (core): imports contracts + std only.

import std/strutils
import contracts/[geometry, style, typography_types]

type
  SyntaxPalette* = object
    keyword*, stringColor*, comment*, number*, heading*, link*: Color

func countRunes(line: string; b0, b1: int): int32 =
  result = 0'i32
  let hi = min(b1, line.len)
  var i = b0
  while i < hi:
    if (ord(line[i]) and 0xC0) != 0x80: inc result
    inc i

func runeAt(line: string; bytePos: int): int32 =
  result = countRunes(line, 0, bytePos)

proc addRun(runs: var seq[DecorationRun]; runeBase: int32; line: string;
            b0, b1: int; color: Color) =
  let lo = max(0, b0); let hi = min(b1, line.len)
  if hi <= lo: return
  let start = runeBase + runeAt(line, lo)
  let stop = runeBase + runeAt(line, hi)
  if stop <= start: return
  if runs.len > 0:
    let prev = runs[^1]
    if prev.hasFgColor and prev.fgColor == color and prev.endRune == start and
       prev.bgColor.a == 0'u8 and prev.underlineKind == ukNone:
      runs[^1].endRune = stop
      return
  runs.add(DecorationRun(startRune: start, endRune: stop, hasFgColor: true,
                         fgColor: color))

func isIdentStart(ch: char): bool {.inline.} =
  ch in {'a'..'z', 'A'..'Z', '_'}

func isIdentChar(ch: char): bool {.inline.} =
  ch in {'a'..'z', 'A'..'Z', '0'..'9', '_'}

func isMdKeyword(w: string): bool =
  result = false
  let k = w.toLowerAscii()
  if k in ["let", "set", "show", "import", "include", "if", "else", "for", "while",
        "return", "break", "continue", "context", "def", "type", "proc", "func",
        "var", "const", "when", "case", "of", "object", "ref", "enum", "true",
        "false", "nil", "and", "or", "not", "in", "try", "except", "raise"]:
    result = true

proc skipSpaces(line: string; i0: int): int =
  var i = i0
  while i < line.len and line[i] in {' ', '\t'}: inc i
  i

proc rtrimIndex(line: string): int =
  var i = line.len - 1
  while i >= 0 and line[i] in {' ', '\t', '\r'}: dec i
  i + 1

proc lexInlineMarkdown(line: string; b0, b1: int; runeBase: int32;
                       pal: SyntaxPalette; runs: var seq[DecorationRun]) =
  var i = b0
  let hi = min(b1, line.len)
  while i < hi:
    let ch = line[i]
    if ch == '`':
      var j = i + 1
      while j < hi and line[j] != '`': inc j
      if j < hi:
        addRun(runs, runeBase, line, i, j + 1, pal.stringColor)
        i = j + 1; continue
      inc i; continue
    if ch == '[' or (ch == '!' and i + 1 < hi and line[i + 1] == '['):
      let openB = if ch == '!': i + 1 else: i
      var j = openB + 1
      while j + 1 < hi and not (line[j] == ']' and line[j + 1] == '('): inc j
      if j + 1 < hi and line[j] == ']' and line[j + 1] == '(':
        var k = j + 2
        while k < hi and line[k] != ')': inc k
        if k < hi:
          addRun(runs, runeBase, line, i, k + 1, pal.link)
          i = k + 1; continue
      inc i; continue
    if ch == '<' and i + 3 < hi and line[i + 1] == '!' and line[i + 2] == '-' and line[i + 3] == '-':
      var j = i + 4
      while j + 2 < hi and not (line[j] == '-' and line[j + 1] == '-' and line[j + 2] == '>'):
        inc j
      if j + 2 < hi:
        addRun(runs, runeBase, line, i, j + 3, pal.comment)
        i = j + 3; continue
      inc i; continue
    if ch == '*' or ch == '_':
      if i + 1 < hi and line[i + 1] == ch:
        var j = i + 2
        while j + 1 < hi and not (line[j] == ch and line[j + 1] == ch): inc j
        if j + 1 < hi:
          addRun(runs, runeBase, line, i, j + 2, pal.keyword)
          i = j + 2; continue
      else:
        var j = i + 1
        while j < hi and line[j] != ch: inc j
        if j < hi and j > i + 1:
          addRun(runs, runeBase, line, i, j + 1, pal.keyword)
          i = j + 1; continue
      inc i; continue
    if (ch == 'h') and (i + 4 < hi):
      if (i + 7 <= hi and line[i ..< i + 7] == "http://") or
         (i + 8 <= hi and line[i ..< i + 8] == "https://"):
        var j = i
        while j < hi and line[j] notin {' ', '\t', ')', ']', '>', '"'}: inc j
        addRun(runs, runeBase, line, i, j, pal.link)
        i = j; continue
    inc i

proc lexMarkdownLine(line: string; runeBase: int32; pal: SyntaxPalette;
                     runs: var seq[DecorationRun]; fenceOpen: var bool;
                     fenceChar: var char) =
  let hi = rtrimIndex(line)
  if hi <= 0: return
  let st = skipSpaces(line, 0)
  if st >= hi: return
  # Fenced code blocks ``` or ~~~
  if st + 2 < hi and line[st] in {'`', '~'} and
     line[st + 1] == line[st] and line[st + 2] == line[st]:
    addRun(runs, runeBase, line, 0, hi, pal.comment)
    if fenceOpen and line[st] == fenceChar:
      fenceOpen = false
    elif not fenceOpen:
      fenceOpen = true; fenceChar = line[st]
    else:
      discard
    return
  if fenceOpen:
    addRun(runs, runeBase, line, 0, hi, pal.stringColor)
    return
  # Headings
  if line[st] == '#':
    var h = st
    while h < hi and line[h] == '#': inc h
    if h - st <= 6 and (h >= hi or line[h] in {' ', '\t'}):
      addRun(runs, runeBase, line, st, hi, pal.heading)
      return
  # Horizontal rule
  if st + 2 < hi and line[st] in {'-', '*', '_'}:
    var allSame = true
    var h = st
    while h < hi:
      if line[h] != line[st] and line[h] != ' ': allSame = false; break
      inc h
    if allSame and hi - st >= 3:
      addRun(runs, runeBase, line, st, hi, pal.comment)
      return
  # Blockquote
  if line[st] == '>':
    addRun(runs, runeBase, line, st, st + 1, pal.keyword)
    lexInlineMarkdown(line, st + 1, hi, runeBase, pal, runs)
    return
  # List items (unordered / ordered / task)
  var content = st
  var matched = false
  if line[st] in {'-', '*', '+'} and (st + 1 >= hi or line[st + 1] in {' ', '\t'}):
    addRun(runs, runeBase, line, st, st + 1, pal.keyword)
    content = st + 1; matched = true
  elif line[st] in {'0'..'9'}:
    var h = st
    while h < hi and line[h] in {'0'..'9'}: inc h
    if h < hi and line[h] == '.' and (h + 1 >= hi or line[h + 1] in {' ', '\t'}):
      addRun(runs, runeBase, line, st, h + 1, pal.keyword)
      content = h + 1; matched = true
  if matched:
    let c2 = skipSpaces(line, content)
    if c2 + 2 < hi and line[c2] == '[' and line[c2 + 2] == ']' and
       line[c2 + 1] in {' ', 'x', 'X'}:
      addRun(runs, runeBase, line, c2, c2 + 3, pal.keyword)
      content = c2 + 3
    else:
      content = c2
    lexInlineMarkdown(line, content, hi, runeBase, pal, runs)
    return
  lexInlineMarkdown(line, st, hi, runeBase, pal, runs)

proc lexTypstLine(line: string; runeBase: int32; pal: SyntaxPalette;
                  runs: var seq[DecorationRun]; fenceOpen: var bool;
                  inBlockComment: var bool) =
  let hi = rtrimIndex(line)
  if hi <= 0: return
  let st = skipSpaces(line, 0)
  if st >= hi: return
  if st + 2 < hi and line[st] == '`' and line[st + 1] == '`' and line[st + 2] == '`':
    addRun(runs, runeBase, line, 0, hi, pal.comment)
    fenceOpen = not fenceOpen
    return
  if fenceOpen:
    addRun(runs, runeBase, line, 0, hi, pal.stringColor)
    return
  if not inBlockComment:
    if line[st] == '=':
      var h = st
      while h < hi and line[h] == '=': inc h
      if h < hi and line[h] in {' ', '\t'}:
        addRun(runs, runeBase, line, st, hi, pal.heading)
        return
  var i = 0
  while i < hi:
    if i == st and not inBlockComment:
      if line[st] in {'-', '+'} and (st + 1 >= hi or line[st + 1] in {' ', '\t'}):
        addRun(runs, runeBase, line, st, st + 1, pal.keyword)
        i = st + 1; continue
      if line[st] in {'0'..'9'}:
        var h = st
        while h < hi and line[h] in {'0'..'9'}: inc h
        if h < hi and line[h] == '.' and (h + 1 >= hi or line[h + 1] in {' ', '\t'}):
          addRun(runs, runeBase, line, st, h + 1, pal.keyword)
          i = h + 1; continue
    if inBlockComment:
      var j = i
      while j + 1 < hi and not (line[j] == '*' and line[j + 1] == '/'): inc j
      if j + 1 < hi:
        addRun(runs, runeBase, line, i, j + 2, pal.comment)
        inBlockComment = false; i = j + 2
      else:
        addRun(runs, runeBase, line, i, hi, pal.comment)
        return
      continue
    let ch = line[i]
    if ch == '/' and i + 1 < hi and line[i + 1] == '/':
      addRun(runs, runeBase, line, i, hi, pal.comment)
      return
    if ch == '/' and i + 1 < hi and line[i + 1] == '*':
      inBlockComment = true; inc i; continue
    if ch == '"':
      var j = i + 1
      while j < hi and line[j] != '"':
        if line[j] == '\\' and j + 1 < hi: inc j
        inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.stringColor)
      i = e; continue
    if ch == '`':
      var j = i + 1
      while j < hi and line[j] != '`': inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.stringColor)
      i = e; continue
    if ch == '$':
      var j = i + 1
      while j < hi and line[j] != '$': inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.number)
      i = e; continue
    if ch == '#':
      var j = i + 1
      while j < hi and (isIdentChar(line[j]) or line[j] == '-'): inc j
      if j > i + 1:
        let word = line[i + 1 ..< j]
        let col = if isMdKeyword(word): pal.keyword else: pal.link
        addRun(runs, runeBase, line, i, j, col)
        i = j; continue
      inc i; continue
    if ch == '<':
      var j = i + 1
      while j < hi and isIdentChar(line[j]): inc j
      if j < hi and line[j] == '>' and j > i + 1:
        addRun(runs, runeBase, line, i, j + 1, pal.link)
        i = j + 1; continue
      inc i; continue
    if ch == '@' and i + 1 < hi and isIdentStart(line[i + 1]):
      var j = i + 1
      while j < hi and (isIdentChar(line[j]) or line[j] in {'-', '.'}): inc j
      addRun(runs, runeBase, line, i, j, pal.link)
      i = j; continue
    if ch in {'*', '_'}:
      var j = i + 1
      while j < hi and line[j] != ch: inc j
      if j < hi and j > i + 1:
        addRun(runs, runeBase, line, i, j + 1, pal.keyword)
        i = j + 1; continue
      inc i; continue
    if ch in {'0'..'9'} and (i == 0 or line[i - 1] notin {'a'..'z', 'A'..'Z', '_'}):
      var j = i
      while j < hi and line[j] in {'0'..'9', '.', 'x', 'X', 'a'..'f', 'A'..'F', '_'}: inc j
      addRun(runs, runeBase, line, i, j, pal.number)
      i = j; continue
    inc i

proc lexNimLine(line: string; runeBase: int32; pal: SyntaxPalette;
                runs: var seq[DecorationRun]; inBlockComment: var bool) =
  let hi = rtrimIndex(line)
  if hi <= 0: return
  var i = 0
  while i < hi:
    if inBlockComment:
      var j = i
      while j + 1 < hi and not (line[j] == ']' and line[j + 1] == '#'): inc j
      if j + 1 < hi:
        addRun(runs, runeBase, line, i, j + 2, pal.comment)
        inBlockComment = false; i = j + 2
      else:
        addRun(runs, runeBase, line, i, hi, pal.comment); return
      continue
    let ch = line[i]
    if ch == '#' and i + 1 < hi and line[i + 1] == '[':
      inBlockComment = true; addRun(runs, runeBase, line, i, i + 2, pal.comment)
      i += 2; continue
    if ch == '#':
      addRun(runs, runeBase, line, i, hi, pal.comment); return
    if ch == '"':
      if i + 2 < hi and line[i + 1] == '"' and line[i + 2] == '"':
        var j = i + 3
        while j + 2 < hi and not (line[j] == '"' and line[j + 1] == '"' and line[j + 2] == '"'): inc j
        let e = if j + 2 < hi: j + 3 else: hi
        addRun(runs, runeBase, line, i, e, pal.stringColor)
        i = e; continue
      var j = i + 1
      while j < hi and line[j] != '"':
        if line[j] == '\\' and j + 1 < hi: inc j
        inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.stringColor)
      i = e; continue
    if ch == '\'':
      var j = i + 1
      while j < hi and line[j] != '\'':
        if line[j] == '\\' and j + 1 < hi: inc j
        inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.stringColor)
      i = e; continue
    if ch == '`':
      var j = i + 1
      while j < hi and line[j] != '`': inc j
      let e = if j < hi: j + 1 else: hi
      addRun(runs, runeBase, line, i, e, pal.stringColor)
      i = e; continue
    if ch in {'0'..'9'} and (i == 0 or line[i - 1] notin {'a'..'z', 'A'..'Z', '_'}):
      var j = i
      while j < hi and line[j] in {'0'..'9', '.', 'x', 'X', 'a'..'f', 'A'..'F', '_'}: inc j
      addRun(runs, runeBase, line, i, j, pal.number)
      i = j; continue
    if isIdentStart(ch):
      var j = i + 1
      while j < hi and isIdentChar(line[j]): inc j
      let word = line[i ..< j]
      if isMdKeyword(word):
        addRun(runs, runeBase, line, i, j, pal.keyword)
      elif word[0] in {'A'..'Z'}:
        addRun(runs, runeBase, line, i, j, pal.heading)
      else:
        let k = skipSpaces(line, j)
        if k < hi and line[k] == '(':
          addRun(runs, runeBase, line, i, j, pal.link)
      i = j; continue
    inc i

proc syntaxHighlight*(text: string; lang: SyntaxLang;
                      palette: SyntaxPalette): seq[DecorationRun] =
  ## Returns colored decoration runs in document rune coordinates. The scan is
  ## a single pass over lines; callers cache the result and recompute only
  ## when the text, language or palette changes.
  result = @[]
  if lang == slNone or text.len == 0: return
  var fenceOpen = false
  var fenceChar = '`'
  var inBlockComment = false
  var runeBase = 0'i32
  var pos = 0
  while pos <= text.len:
    var eol = pos
    while eol < text.len and text[eol] != '\n': inc eol
    var lineEnd = eol
    if lineEnd > pos and text[lineEnd - 1] == '\r': dec lineEnd
    let line = text[pos ..< lineEnd]
    case lang
    of slMarkdown:
      lexMarkdownLine(line, runeBase, palette, result, fenceOpen, fenceChar)
    of slTypst:
      lexTypstLine(line, runeBase, palette, result, fenceOpen, inBlockComment)
    of slNim:
      lexNimLine(line, runeBase, palette, result, inBlockComment)
    of slNone:
      discard
    runeBase += countRunes(line, 0, line.len)
    if eol < text.len:
      runeBase += 1'i32
      pos = eol + 1
    else:
      break


func lineHash32(line: string): uint32 =
  result = 2166136261'u32
  for ch in line:
    result = (result xor uint32(ord(ch))) * 16777619'u32

func packSyntaxState(fenceOpen: bool; fenceChar: char; blockComment: bool): int32 =
  var v: int32 = 0
  if fenceOpen: v = v or 1
  if fenceChar == '~': v = v or 2
  if blockComment: v = v or 4
  result = v

proc syntaxHighlightIncremental*(text: string; lang: SyntaxLang;
                                 palette: SyntaxPalette;
                                 cache: var seq[SyntaxLineCache]): seq[DecorationRun] =
  ## Incremental variant of `syntaxHighlight`: caches per-line lexer state and
  ## line-local runs keyed by line hash + incoming state. Unchanged lines
  ## (and lines after a localized edit whose state did not change) are reused;
  ## only changed lines are lexed again. Results are identical to the full scan.
  result = @[]
  if lang == slNone or text.len == 0:
    if cache.len != 0: cache.setLen(0)
    return
  var idx = 0
  var runeBase = 0'i32
  var state = 0'i32
  var pos = 0
  while pos <= text.len:
    var eol = pos
    while eol < text.len and text[eol] != '\n': inc eol
    var lineEnd = eol
    if lineEnd > pos and text[lineEnd - 1] == '\r': dec lineEnd
    let line = text[pos ..< lineEnd]
    let h = lineHash32(line)
    let lLen = int32(line.len)
    var reused = false
    if idx < cache.len:
      let c = cache[idx]
      if c.lineLen == lLen and c.lineHash == h and c.stateIn == state:
        for r in c.runs:
          var rr = r
          rr.startRune += runeBase
          rr.endRune += runeBase
          result.add(rr)
        state = c.stateOut
        reused = true
    if not reused:
      var localRuns: seq[DecorationRun] = @[]
      var fenceOpen = (state and 1) != 0
      var fenceChar = if (state and 2) != 0: '~' else: '`'
      var inBlockComment = (state and 4) != 0
      case lang
      of slMarkdown:
        lexMarkdownLine(line, 0'i32, palette, localRuns, fenceOpen, fenceChar)
      of slTypst:
        lexTypstLine(line, 0'i32, palette, localRuns, fenceOpen, inBlockComment)
      of slNim:
        lexNimLine(line, 0'i32, palette, localRuns, inBlockComment)
      of slNone:
        discard
      let newState = packSyntaxState(fenceOpen, fenceChar, inBlockComment)
      if idx < cache.len:
        cache[idx] = SyntaxLineCache(lineHash: h, lineLen: lLen, stateIn: state,
                                     stateOut: newState, runs: localRuns)
      else:
        cache.add(SyntaxLineCache(lineHash: h, lineLen: lLen, stateIn: state,
                                  stateOut: newState, runs: localRuns))
      for r in localRuns:
        var rr = r
        rr.startRune += runeBase
        rr.endRune += runeBase
        result.add(rr)
      state = newState
    inc idx
    runeBase += countRunes(line, 0, line.len)
    if eol < text.len:
      runeBase += 1'i32
      pos = eol + 1
    else:
      break
  if cache.len > idx:
    cache.setLen(idx)
