# Package
version       = "0.2.0"
author        = "Emiliano M. Silva"
description   = "Native compiled GUI library for Nimony (Nim 3) with retained JSON widget schema support. Renamed from shapeshifter_nim / shapeshifter; focus shifted from Nim 2.4 to Nimony 6.0.0+."
license       = "MIT"
srcDir        = "src"

# Rename & Compiler Shift Notice (for Nimble / package indexes)
# - Previous package name: shapeshifter_nim (formerly shapeshifter)
# - New package name:      wisp
# - Focus shift:           Nim 2.4 -> Nimony (Nim 3) 6.0.0+
# - Scope change:          Pure native GUI library; native widget JSON schema
#                          (spec/*.json, ir_loader, ir_hydrate) preserved for
#                          external tooling integration.

# Dependencies
# Zero external packages required for the pure core and widget engine.
# Uses Nimony standard library + pinned src/vendor/stb_*.h + system GPU/window libs.
requires "nimony >= 6.0.0"

# ==============================================================================
# Standardized Tasks (Nimony 6.0.0+)
# ==============================================================================

task check_umbrella, "Typecheck the public wisp umbrella module (contracts + core + widgets)":
  exec "nimony check --fullCheck src/wisp.nim"

task check_backends, "Typecheck all Layer 3 backend modules under Nimony strict profile":
  exec "nimony check --fullCheck src/backends/render_backend.nim"

task test_umbrella, "Run the headless wisp umbrella smoke test via Nimony":
  exec "nimony c -r tests/test_package_umbrella.nim"

task llm_smoke, "Validate LLM catalog/guide template and headless snapshot loop":
  exec "nimony c -r tools/ui_lint.nim"
  exec "nimony check --fullCheck templates/llm_app.nim"
  exec "nimony c -r src/app/ui_snapshot_main.nim build/ui_snapshot.ppm"
