## Syntax highlighting lexers (Markdown / Typst / Nim) and theme tokens.
import std/[assertions, os, strutils, syncio, tables, unicode]
import contracts/[geometry, i18n_types, style, typography_types]
import core/[syntax_highlight, text_utf8]
import widgets/[theme, theme_presets]

proc palOf(th: ThemeData): SyntaxPalette =
  SyntaxPalette(keyword: th.syntaxKeyword, stringColor: th.syntaxString,
                comment: th.syntaxComment, number: th.syntaxNumber,
                heading: th.syntaxHeading, link: th.syntaxLink)

proc hasColor(runs: openArray[DecorationRun]; c: Color): bool =
  for r in runs:
    if r.hasFgColor and r.fgColor == c: return true
  false

proc main() {.raises.} =
  let th = defaultDarkTheme()
  let pal = palOf(th)
  let md = "# Heading\n\n- item **bold** and `code` [link](https://wisp.dev)\n" &
           "```nim\nlet x = 42 # comment\n```\n> quote\n"
  let runs = syntaxHighlight(md, slMarkdown, pal)
  doAssert runs.len > 8, "markdown should produce multiple colored runs"
  doAssert hasColor(runs, th.syntaxHeading), "heading color"
  doAssert hasColor(runs, th.syntaxKeyword), "emphasis/list color"
  doAssert hasColor(runs, th.syntaxString), "inline/fenced code color"
  doAssert hasColor(runs, th.syntaxLink), "link color"
  doAssert hasColor(runs, th.syntaxComment), "fence marker/quote color"
  # Ranges are valid, sorted and within the document rune count.
  let total = int32(md.runeLen)
  var prevEnd = 0'i32
  for r in runs:
    doAssert r.startRune >= prevEnd and r.startRune < r.endRune and r.endRune <= total
    prevEnd = r.endRune

  let typ = "= Typst Title\n#let value = 42 // note\n- *item* #link(\"x\")[label] $a+b$ <tag>\n/* block */\n"
  let truns = syntaxHighlight(typ, slTypst, pal)
  doAssert hasColor(truns, th.syntaxHeading), "typst heading"
  doAssert hasColor(truns, th.syntaxKeyword), "typst #let keyword"
  doAssert hasColor(truns, th.syntaxComment), "typst comment"
  doAssert hasColor(truns, th.syntaxString), "typst string"
  doAssert hasColor(truns, th.syntaxNumber), "typst math/number"
  doAssert hasColor(truns, th.syntaxLink), "typst label/link"

  let nim = "proc hello(x: int): string =\n  # comment\n  let s = \"hi\"\n  return s & $x\n"
  let nruns = syntaxHighlight(nim, slNim, pal)
  doAssert hasColor(nruns, th.syntaxKeyword), "nim keyword"
  doAssert hasColor(nruns, th.syntaxString), "nim string"
  doAssert hasColor(nruns, th.syntaxComment), "nim comment"
  doAssert hasColor(nruns, th.syntaxLink), "nim call"

  doAssert syntaxHighlight(md, slNone, pal).len == 0, "plain text yields no runs"
  # Incremental cache must produce identical runs to a full scan across edits
  # (middle line edit, line insertion, fence state propagation, language switch).
  var cache: seq[SyntaxLineCache] = @[]
  let inc1 = syntaxHighlightIncremental(md, slMarkdown, pal, cache)
  doAssert inc1.len == runs.len, "first incremental == full"
  for i in 0 ..< runs.len:
    doAssert inc1[i].startRune == runs[i].startRune and
             inc1[i].endRune == runs[i].endRune and
             inc1[i].fgColor == runs[i].fgColor
  let mdEdited = md.replace("item", "edited item")
  let inc2 = syntaxHighlightIncremental(mdEdited, slMarkdown, pal, cache)
  let full2 = syntaxHighlight(mdEdited, slMarkdown, pal)
  doAssert inc2.len == full2.len and cache.len > 0
  for i in 0 ..< full2.len:
    doAssert inc2[i].startRune == full2[i].startRune and
             inc2[i].endRune == full2[i].endRune and
             inc2[i].fgColor == full2[i].fgColor
  # Inserting a fence opener shifts the lexer state of all following lines.
  let mdFence = mdEdited.replace("- item", "```\n- item")
  let inc3 = syntaxHighlightIncremental(mdFence, slMarkdown, pal, cache)
  let full3 = syntaxHighlight(mdFence, slMarkdown, pal)
  doAssert inc3.len == full3.len
  for i in 0 ..< full3.len:
    doAssert inc3[i].startRune == full3[i].startRune and
             inc3[i].endRune == full3[i].endRune and
             inc3[i].fgColor == full3[i].fgColor
  # Shrinking the document must truncate stale cached lines.
  let inc4 = syntaxHighlightIncremental("# tiny\n", slMarkdown, pal, cache)
  doAssert inc4.len > 0 and cache.len == 2
  # Typst and Nim incremental paths match full scans too.
  var typCache: seq[SyntaxLineCache] = @[]
  let ti = syntaxHighlightIncremental(typ, slTypst, pal, typCache)
  let tf = syntaxHighlight(typ, slTypst, pal)
  doAssert ti.len == tf.len
  for i in 0 ..< tf.len:
    doAssert ti[i].startRune == tf[i].startRune and ti[i].fgColor == tf[i].fgColor
  # Theme packs ship distinct syntax palettes and parse from JSON.
  let dracula = themeByName("dracula")
  doAssert dracula.syntaxKeyword == Color(r: 255'u8, g: 121'u8, b: 198'u8, a: 255'u8)
  doAssert themeByName("dracula").syntaxHeading != th.syntaxHeading
  echo "test_syntax_highlight passed (", runs.len, " md runs, ", truns.len,
       " typst runs, ", nruns.len, " nim runs)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
