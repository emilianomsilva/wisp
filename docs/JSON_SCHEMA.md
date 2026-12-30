# Native Widget JSON Schema

**wisp** maintains a stable, language-agnostic JSON representation for UI screens and widget trees so external tools and repositories can serialize, inspect, or hydrate interfaces without coupling to Nim internals.

## Schema Files (`spec/`)
- `spec/*.json` — canonical IR, `DrawCmd`, and i18n JSON schemas.
- `spec/conformance/*.json` — conformance test suites covering layout, interaction, text, and rendering contracts.

## Engine Integration
- **Loader**: `src/core/ir_loader*.nim` parses JSON into `ScreenIR` and `InteractiveNode` structures.
- **Hydration**: `src/widgets/ir_hydrate.nim` converts parsed JSON trees into declarative `Widget` trees for editing, theming, and reconciliation.
- **Fixtures**: `tests/fixtures/*.ssir.json` contains committed sample screens used by unit tests and smoke tests.

## Minimal Workflow

```nim
import std/syncio
import wisp

const ScreenJson = slurp("tests/fixtures/main.ssir.json")
var screen = parseScreenIr(ScreenJson)
```
