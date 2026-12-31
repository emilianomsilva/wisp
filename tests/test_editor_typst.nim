## Typst preview subset transformer test for the native editor.
import std/[assertions, syncio]
import core/document_view
import app/editor_typst

proc main() {.raises.} =
  let blocks = typstBlocks("= Title\n\n== Sub\n\n- bullet\n+ number\n> quote\n\n```\nlet x = 1\n```\n\n*strong* _em_ `raw` $a + b$ #link(\"https://wisp.dev\")[wisp]\n")
  var headings, bullets, quotes, codes, paragraphs = 0
  var sawBold = false; var sawItalic = false; var sawLink = false
  for b in blocks:
    case b.kind
    of dbHeading: inc headings
    of dbListItem:
      if b.ordered: inc bullets else: inc bullets
    of dbBlockQuote: inc quotes
    of dbCode: inc codes
    of dbParagraph:
      inc paragraphs
      for sp in b.spans:
        if sp.bold: sawBold = true
        if sp.italic: sawItalic = true
        if sp.href == "https://wisp.dev": sawLink = true
    else: discard
  doAssert headings == 2 and bullets == 2 and quotes == 1 and codes == 1
  doAssert paragraphs >= 1 and sawBold and sawItalic and sawLink
  doAssert blocks[0].kind == dbHeading and blocks[0].headingLevel == 1'i32
  echo "test_editor_typst passed (", blocks.len, " blocks)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
