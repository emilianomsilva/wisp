# Native Widget JSON Schema

**wisp** maintains a stable, language-agnostic JSON representation for UI screens, themes, draw commands and i18n catalogs so external tools can serialize, inspect, or hydrate interfaces without coupling to Nim internals.

## Schema Files (`spec/`)
- `spec/ir_schema_v2.json` — canonical ScreenIR/widget/tree schema; also defines `$defs.ThemeTokens` and `$defs.WindowControlTokens` used by the theme JSON loader and `tools/ui_lint.nim`.
- `spec/draw_cmd_schema_v2.json` — backend-agnostic `DrawCmd` frame schema. Additive fields remain zero-default and keep schemaVersion `2.0.0`.
- `spec/*_schema_v1.json` — legacy v1 schemas retained for compatibility tests.
- `spec/widgets_catalog.json` — widget kind catalog used by anti-drift checks.
- `spec/conformance/*.json` — conformance suites covering layout, interaction, text, and rendering contracts.

## Theme Tokens (v2 schema)

`assets/wisp_themes.json` has `themeTokens` (dark) and `lightThemeTokens` (light); `assets/themes/*.json` are strict schemaVersion `2.0.0` packs. Every token key must exist in `$defs.ThemeTokens` and be parsed by `src/widgets/theme_reskin_inc.nim` (`tools/ui_lint.nim` enforces this).

Recent additions:
- `windowControl` (`$defs.WindowControlTokens`): `width`, `height`, `iconSize`, `borderWidth` (defaults 26/22/11/0).
- Syntax palette colors: `syntaxKeyword`, `syntaxString`, `syntaxComment`, `syntaxNumber`, `syntaxHeading`, `syntaxLink` (fallback defaults exist; all 17 packs customize them).
- Existing tokens cover surfaces, text, accents/status colors, typography scale, spacing/radii, strokes/focus, controls/icons, shadows, motion durations, tooltip timing and `overlayScrim`.

Partial theme JSON overrides are allowed; missing keys fall back to `defaultDarkTheme()`/`defaultLightTheme()`. Unknown keys fail schema validation.

## DrawCmd Additive Fields (v2)

- `cmdRect`: `isTextDecoration` (boolean) marks thin underline decoration rects; native renderers paint them, TUI uses `cmdText.underline` instead and skips the rect.
- `cmdText`: `underline`, `strikethrough`, `dim`, `inverse` (booleans) map to TUI SGR attributes 4/9/2/7; existing fields include `fontRole`, `letterSpacing`, `monospace`, `italic`.
- All extension fields are optional/zero-default so older v2 frames still parse.

## Engine Integration
- **Loader**: `src/core/ir_loader*.nim` parses JSON into `ScreenIR` and `InteractiveNode` structures.
- **Hydration**: `src/widgets/ir_hydrate.nim` converts parsed JSON trees into declarative `Widget` trees for editing, theming, and reconciliation.
- **Fixtures**: `tests/fixtures/*.ssir.json` contains committed sample screens used by unit tests and smoke tests.
- **Schema/parser/asset parity**: `tools/ui_lint.nim` checks schema keys ↔ `theme_reskin_inc.nim` parser ↔ `assets/wisp_themes.json` ↔ theme packs ↔ `assets/ui_catalog.json` signatures/tokens.

## Minimal Workflow

```nim
import std/syncio
import wisp

const ScreenJson = slurp("tests/fixtures/main.ssir.json")
var screen = parseScreenIr(ScreenJson)
```

## Notes for external tools
- `DrawCmd` is also projected into the flat C ABI v2 (`include/wisp_abi.h`, `tools/wasm/`); new fields are additive.
- Runtime-only fields (caret/selection state, retained caches, `docHosts`, `termHosts`) are never serialized in widget/theme JSON.
- Prefer `import wisp` and kit widgets for new UIs; the JSON IR is the portable external-tooling path and remains maintained.
