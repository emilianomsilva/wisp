<p align="center">
  <img src="assets/wisp.svg" alt="wisp logo" width="128" height="128">
</p>

<h1 align="center">wisp</h1>

<p align="center">
  Native compiled GUI library for <strong>Nimony (Nim 3)</strong>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Nimony-6.0.0%2B-3B82F6?style=flat-square" alt="Nimony 6.0.0+">
  <img src="https://img.shields.io/badge/memory-yrc-38BDF8?style=flat-square" alt="Memory: yrc">
  <img src="https://img.shields.io/badge/render-OpenGL%20%7C%20Vulkan%20%7C%20CPU-6366F1?style=flat-square" alt="Render: OpenGL | Vulkan | CPU">
  <img src="https://img.shields.io/badge/platform-Linux%20%7C%20Windows%20%7C%20macOS-0B1220?style=flat-square" alt="Platform: Linux | Windows | macOS">
  <img src="https://img.shields.io/badge/license-MIT-7DD3FC?style=flat-square" alt="License: MIT">
</p>

**wisp** is a zero-SDL2, memory-safe GUI library written from scratch for **Nimony 6.0.0+**. It provides declarative widgets, deterministic constraint layout, UTF-8 text editing, hardware-accelerated 2D/3D viewports, overlays, and an embedded PTY terminal over native Wayland, X11, Win32, and Cocoa backends — with a portable JSON widget schema for external tooling.

---

## Showcase

<p align="center">
  <img src="assets/showcase_overview.png" alt="wisp showcase — Overview" width="880">
</p>

| Forms & Text | Layout & Data |
|---|---|
| ![Forms & Text](assets/showcase_forms.png) | ![Layout & Data](assets/showcase_layout.png) |

| 2D & 3D Scenes | Motion & Overlays |
|---|---|
| ![2D & 3D Scenes](assets/showcase_2d3d.png) | ![Motion & Overlays](assets/showcase_motion.png) |

| Embedded PTY Terminal |
|---|
| ![Embedded PTY Terminal](assets/showcase_terminal.png) |

Run it locally (set `WISP_START_TAB=0..5` to open directly on a tab):

```bash
nimony c -r src/app/wisp_showcase.nim
```

## Benchmarks (`wisp_showcase`)

Measured on Linux x86\_64 with **Nimony 6.0.0** (`--mm:yrc`), Wayland + OpenGL 3.3, `1120×740` window, single-tab mount:

| Backend & Flags | Compile | Binary Size | 1st Frame | VmRSS | RssAnon |
|---|---:|---:|---:|---:|---:|
| GCC · Debug (`--boundchecks:on`) | 0.32s\* | 3.09 MB | 315 ms | 241.7 MB | 151.0 MB |
| GCC · `-d:release` | 35.47s | 3.67 MB | 325 ms | 242.3 MB | 150.8 MB |
| GCC · `-d:release` (stripped) | 35.47s | 3.43 MB | 325 ms | 242.3 MB | 150.8 MB |
| GCC · `-d:danger` | 36.16s | 3.66 MB | **254 ms** | 242.2 MB | 150.8 MB |
| GCC · `-d:danger` (stripped) | 36.16s | 3.42 MB | **254 ms** | 242.2 MB | 150.8 MB |
| GCC · `-d:release -d:wispNoVulkan` | 34.79s | 3.44 MB | **254 ms** | 242.2 MB | 150.8 MB |
| GCC · `-d:danger -d:wispNoVulkan -d:wispNo3D` (stripped) | 33.44s | 3.20 MB | 396 ms | **241.4 MB** | **150.4 MB** |
| **Clang** · `-d:release` | 34.00s | 3.27 MB | 396 ms | 242.1 MB | 151.1 MB |
| **Clang** · `-d:release` (stripped) | 34.00s | 3.04 MB | 396 ms | 242.1 MB | 151.1 MB |
| **Clang** · `-d:danger` | **32.78s** | 3.24 MB | 335 ms | 242.0 MB | 151.1 MB |
| **Clang** · `-d:danger` (stripped) | **32.78s** | **3.01 MB** | 335 ms | 242.0 MB | 151.1 MB |

\* Incremental cached C compile; release/danger times reflect full optimization across all modules.
- **Note on `-d:wispNo3D` alone**: `wisp_showcase` requires 3D unless combined with `-d:wispNoVulkan`.
- **LLVM (`nimony l -d:release`)**: exceeded timeout (>3m) on the full showcase under Nimony 6.0.0.
- **Native (`nimony n -d:release`)**: hits an `arkham` register-allocator `AssertionDefect` on `vulkan_swapchain` under Nimony 6.0.0.
- **RSS breakdown**: ~91 MB is shared OS/OpenGL/Wayland driver libraries (`RssFile`), and ~151 MB is process heap/working memory (`RssAnon`). Idle CPU stays around ~2%.

## Highlights

- **Declarative widgets** — flexbox/constraint layout, theming, keyed reconciliation, and UTF-8 text editing.
- **Swappable backends** — OpenGL 3.3, Vulkan, and a deterministic CPU renderer over Wayland, X11, SDL2, Win32, or Cocoa.
- **Strict safety** — `--mm:yrc`, `--boundchecks:on`, explicit nilability, and `{.raises.}` with `ErrorCode`.
- **Portable JSON schema** — serialize and hydrate widget trees with external tools via `spec/*.json`.
- **Zero runtime browser** — pure native binaries with no WebView overhead.

## Quick Start

```bash
nimony check --fullCheck src/wisp.nim
nimony check --fullCheck src/backends/render_backend.nim
nimony c -r tests/test_package_umbrella.nim
```

```nim
import wisp

let ui = row(id = "toolbar", gap = 8.0'f32, children = @[
  button(id = "saveBtn", text = "Save", variant = bvPrimary),
  button(id = "cancelBtn", text = "Cancel")
])
```

## Layout

| Path | Role |
|---|---|
| `src/wisp.nim` | Public umbrella (`contracts` + `core` + `widgets`) |
| `src/contracts/` | Pure value types matching `spec/*.json` |
| `src/core/` | Headless layout, text, UTF-8, i18n, and IR loader |
| `src/widgets/` | Declarative widget catalog, reconciler, and theme |
| `src/backends/` | OS, GPU, font, image, PTY, and accessibility adapters |
| `src/app/` | Desktop demo applications |
| `pkgs/wisp-lucide-icons/` | Optional 60-icon Lucide companion pack |
| `spec/` | JSON schemas and conformance suites |
| `include/wisp_abi.h` | Portable C11 ABI v2 declarations |

## Docs

[Architecture](docs/ARCHITECTURE.md) · [Widgets](docs/WIDGETS.md) · [JSON Schema](docs/JSON_SCHEMA.md) · [Backends](docs/BACKENDS.md) · [Testing](docs/TESTING.md)

## License

[MIT License](LICENSE) — vendored fonts and single-header C libraries keep their original licenses under `src/vendor/`.

Developed by **Emiliano M. Silva** 🇧🇷
