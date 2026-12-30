## Public umbrella module for the wisp Nimony GUI package (`import wisp`).
## Re-exports the pure, headless surface only: Layer 1 contracts (the whole
## versioned schema layer), the core engine entry points, and the Layer 2.5
## widget barrel. Native backends (`src/backends/`) and demo apps (`src/app/`)
## are deliberately NOT exported: they need a display or GPU. Consumers that
## need them import the full module path explicitly.
## Deeper core modules remain importable by full path (`wisp/core/...`
## once installed); this umbrella is the curated common path only.

## `core/document_view` is exported here (unlike deeper core modules such as
## `rich_text`/`multiline_text`, which stay full-path only): its DocBlock/
## DocStyles/DocViewHost types are the public props of the wkDocument widget
## catalog entry, so widget consumers need them on the common path. It is
## pure/headless (contracts + sibling core + stdlib), so it passes the
## umbrella boundary above.

## Naming note: both `contracts/widget_types` (Table/Form IR specs) and
## `widgets/widget_types` (declarative Widget) are re-exported; their symbols
## are disjoint, but qualify as `widget_types.TableSpec` vs
## `widgets.widget_types.Widget` if ambiguity ever bites downstream.

import contracts/[animation_types, draw_cmd, events, geometry, i18n_types,
                  layout_ext_types, layout_types, nodes, os_types, reactive_types,
                  scene_types, style, target_types, typography_types, widget_types]
import core/[document_view, draw_builder, i18n, interaction, ir_loader, text_input,
             text_utf8, virtual_list]
import widgets/widgets

export animation_types, draw_cmd, events, geometry, i18n_types, layout_ext_types,
       layout_types, nodes, os_types, reactive_types, scene_types, style,
       target_types, typography_types, widget_types
export document_view, draw_builder, i18n, interaction, ir_loader, text_input, text_utf8,
       virtual_list
export widgets
