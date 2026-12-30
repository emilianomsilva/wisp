## Widget-tree inspector: deterministic JSON snapshots of the declared
## widget tree and the emitted interactive node stream. Intended for debugging,
## golden tests and the showcase's inspector dump.
## Layer 2.5 (widgets): imports contracts/* and sibling widget modules ONLY.

import std/json
import contracts/[nodes, os_types, style]
import ./widget_types

proc widgetToJson*(w: Widget; depth = 0; maxDepth = 64): string =
  ## Serializes a widget subtree: id, kind, text, flags and children.
  var s = "{\"id\":" & escapeJson(w.id) & ",\"kind\":" & escapeJson($w.kind) &
          ",\"visible\":" & (if w.visible: "true" else: "false")
  if w.text.len > 0: s = s & ",\"text\":" & escapeJson(w.text)
  if w.disabled: s = s & ",\"disabled\":true"
  if w.cursor != ckDefault: s = s & ",\"cursor\":" & escapeJson($w.cursor)
  if w.children.len > 0:
    if depth >= maxDepth:
      s = s & ",\"truncated\":" & $w.children.len
    else:
      s = s & ",\"children\":["
      for i, c in w.children:
        if i > 0: s = s & ","
        s = s & widgetToJson(c, depth + 1, maxDepth)
      s = s & "]"
  s = s & "}"
  result = s

proc nodesToJson*(nodes: openArray[InteractiveNode]): string =
  ## Serializes the emitted node stream in painter order (flat).
  var s = "["
  for i, n in nodes:
    if i > 0: s = s & ","
    s = s & "{\"id\":" & escapeJson(n.id) & ",\"kind\":" & escapeJson($n.kind) &
        ",\"rect\":{\"x\":" & $n.rect.x & ",\"y\":" & $n.rect.y &
        ",\"w\":" & $n.rect.w & ",\"h\":" & $n.rect.h & "}" &
        ",\"visible\":" & (if n.visible: "true" else: "false")
    if n.parentId.len > 0: s = s & ",\"parent\":" & escapeJson(n.parentId)
    if n.cursor != ckDefault: s = s & ",\"cursor\":" & escapeJson($n.cursor)
    s = s & "}"
  s = s & "]"
  result = s

proc a11yToJson*(tree: A11yTree): string =
  ## Serializes the accessibility tree: roles, names, values, focus state and
  ## child ids. This is the data an AT-SPI2/UIA/NSAccessibility adapter needs.
  var s = "{\"rootTitle\":" & escapeJson(tree.rootTitle) &
          ",\"focusedId\":" & escapeJson(tree.focusedId)
  if tree.announcement.len > 0: s = s & ",\"announcement\":" & escapeJson(tree.announcement)
  s = s & ",\"nodes\":["
  for i, n in tree.nodes:
    if i > 0: s = s & ","
    s = s & "{\"id\":" & escapeJson(n.id) & ",\"role\":" & escapeJson($n.role)
    if n.parentId.len > 0: s = s & ",\"parent\":" & escapeJson(n.parentId)
    if n.name.len > 0: s = s & ",\"name\":" & escapeJson(n.name)
    if n.value.len > 0: s = s & ",\"value\":" & escapeJson(n.value)
    if n.hint.len > 0: s = s & ",\"hint\":" & escapeJson(n.hint)
    s = s & ",\"rect\":{\"x\":" & $n.rect.x & ",\"y\":" & $n.rect.y &
        ",\"w\":" & $n.rect.w & ",\"h\":" & $n.rect.h & "}" &
        ",\"focusable\":" & (if n.focusable: "true" else: "false") &
        ",\"focused\":" & (if n.focused: "true" else: "false") &
        ",\"disabled\":" & (if n.disabled: "true" else: "false") &
        ",\"hidden\":" & (if n.hidden: "true" else: "false")
    if n.children.len > 0:
      s = s & ",\"children\":["
      for j, c in n.children:
        if j > 0: s = s & ","
        s = s & $c
      s = s & "]"
    s = s & "}"
  s = s & "]}"
  result = s