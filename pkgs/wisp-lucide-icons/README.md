# wisp-lucide-icons

[Lucide](https://lucide.dev) icons as native wisp `IconSpec`s:
real vector paths (24×24 viewBox, stroke style) instead of wisp's
built-in geometric fallback approximations.

## Install

```bash
nimony install wisp-nim
nimony install wisp-lucide-icons   # once submitted to the registry;
# from this repo instead: cd pkgs/wisp-lucide-icons && nimony install
```

Requires `nim >= 2.4.2` and `wisp >= 0.5.3`.

## Use

```nim
import wisp_lucide_icons

initLucideIcons()  # once at startup: framework fallbacks now render Lucide

let spec = lucideIconSpec("search")          # by Lucide name (60 bundled)
let gear = lucideIconForKind(ikSettings)     # by framework IconKind
for name in LucideIconNames: discard name    # full bundled name list
```

`initLucideIcons()` registers this package as wisp's icon fallback
provider (`core/icon_fallback.fallbackIconProvider`), so every existing
`fallbackIcon(...)` / `fallbackIconButton(...)` widget — and any app icon
resolved through `fallbackIconSpec` — renders the Lucide path. Unmapped or
unknown names fall back to wisp's built-in vectors unchanged.

## Regenerating the icon data

The SVGs in `assets/lucide/` are the source of truth (vendored from
`lucide-static`). To add, remove, or swap icons:

1. Drop/replace/remove `.svg` files in `assets/lucide/` (Lucide names,
   e.g. `arrow-right.svg`). Edit `assets/lucide/kind_map.txt` for the
   `IconKind -> Lucide name` mapping.
2. Regenerate (pure Nim, deterministic, sorted output):

   ```bash
   nim c -r tools/import_lucide.nim -- --src assets/lucide \
     --out src/lucide_data.nim --kinds assets/lucide/kind_map.txt
   ```

3. Run the package test (from the wisp repo root):
   `nimony test_lucide_icons`.

Path data is preserved as `voPolyline`/`voQuad`/`voCubic` ops (arcs and
shapes flattened at import time); coordinates are normalized to `[0..1]`
and stroke width is stored as a viewBox fraction, matching wisp's
built-in icon conventions (`useCurrentColor` recolors at draw time).

## License

Icons: **ISC** (Lucide) with Feather-derived icons under **MIT** — see
[`LICENSE`](LICENSE) at this package root (full upstream texts). The Nim
code in this package (resolver glue + importer tool) is MIT, see the
wisp [`LICENSE`](../../LICENSE). Bundled SVGs keep their upstream
per-file license comment (`<!-- @license lucide-static ... - ISC -->`).
