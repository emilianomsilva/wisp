# Rendering & Platform Backends

All OS, GPU, font, media, TUI, and accessibility code lives under `src/backends/` behind swappable interfaces.

## Linux Desktop Integration (Ubuntu dock/GNOME icons)

`src/backends/desktop_integration.nim` installs `$XDG_DATA_HOME/applications/wisp.desktop` and hicolor 64px PNG + scalable SVG icons on Linux startup (only when missing/changed; `WISP_NO_DESKTOP_INTEGRATION=1` disables, `WISP_APP_ID` overrides the id; default `wisp`). Wayland sets `xdg_toplevel.app_id`; X11 sets `WM_CLASS`, `_GTK_APPLICATION_ID`, and `_NET_WM_ICON` so the Ubuntu dock/taskbar matches the desktop entry. `initNativePlatform` runs this automatically for every app built on the native platform.

## Default App Icon

`src/backends/app_icon_data.nim` embeds transparent 16/32px RGBA frames, a 16/24/32px ICO and a 64px PNG rendered from `assets/wisp.svg`:
- X11: multi-frame `_NET_WM_ICON` before map + `requestedIcon` override via `setWindowIconX11`.
- Win32: parses ICO entries and sends `WM_SETICON` small/big (`CreateIconFromResourceEx`).
- Cocoa: `NSApplication.setApplicationIconImage:` from the embedded PNG.
- Wayland: `xdg_toplevel.app_id` (`wisp` by default; `WISP_APP_ID` overrides) matched against the installed `.desktop` entry.

## Bundled C Headers / Packaging

The stb single-header implementations are compiled once per project from dedicated translation units:
- `src/vendor/stb_truetype_impl.c` (`#define STB_TRUETYPE_IMPLEMENTATION` + include)
- `src/vendor/stb_image_impl.c` (`STB_IMAGE_IMPLEMENTATION` + PNG/JPEG/GIF only + no stdio)

`font_stb_ffi.nim` and `image_stb.nim` use module-relative `{.compile: "${path}/../vendor/...".}` and `header: "${path}/../vendor/...`; `font_stb.nim` has no `{.passC: "-Isrc/vendor".}`. This makes downstream apps compile without copying headers, without `-Isrc/vendor`, and without a `src/vendor` symlink. Apps under `/home/emiliano/github` resolve Wisp through the shared `/home/emiliano/github/nimony.paths` (`wisp/src`, `wisp/pkgs/wisp-lucide-icons/src`).

## Windows Cross-Target Validation

Win32 platform/popup/WGL/ConPTY/runtime/showcase/template pass `nimony check --fullCheck --os:windows` (CI enforces the cross-check). `runtime_metrics.nim` reads RAM/peak via `GetProcessMemoryInfo` on Windows and `/proc/self/status` on Linux. PTY terminal uses ConPTY dynamically on Windows 10 1809+ (graceful unavailable message otherwise). `runtime_state.nim` uses `%APPDATA%` on Windows, `~/Library/Application Support` on macOS, and `$XDG_CONFIG_HOME`/`~/.config` on Linux.

## Graphics Backends
- **OpenGL 3.3 Core**: `render_gl.nim`, `render_gl_init.nim`, `render_gl_3d.nim`, `render_gl_layer.nim`, `gl_loader.nim`.
- **Vulkan 1.x**: `render_vulkan.nim`, `vulkan_abi*.nim`, `vulkan_device.nim`, `vulkan_swapchain.nim`, `vulkan_pipeline.nim`, `vulkan_renderer*.nim`, `vulkan_upload.nim`, `vulkan_3d.nim`.
- **Software RGBA8 Renderer**: `render_software.nim`, `render_software_raster.nim`, `render_software_text.nim`, `render_software_layer.nim`. Deterministic headless CPU rendering with aligned-fill/rounded-core fast paths, glyph coverage LUTs and shadow interior early-outs (≈37 ms/frame at 640×480 on the showcase benchmark, down from ≈89 ms).
- **Terminal TUI**: `render_tui_types.nim` (cells, diff state, `tcmMono`, Ratatui-style `TuiStyle`/`TuiModifier` bitset, `withMods`/`patchStyle`/`putStyledRune`/`writeStyledText`/`fillStyledRect`), `render_tui.nim` (DrawCmd → grid, box-drawing junctions, Unicode width, clipping, `cmdText` underline/strikethrough/dim/inverse, `cmdRect.isTextDecoration` skip), `render_tui_ansi.nim` (truecolor/256/16/mono SGR, stateful diff frames). `cmdText` carries text attributes; rich-text underline emits `cmdText.underline` + an `isTextDecoration` rect so native renderers keep drawing the rect while TUI applies SGR 4 instead.
- **Backend Selector**: `render_backend.nim` chooses OpenGL or Vulkan via `WISP_BACKEND` / runtime capability probing; falls back to software/TUI.
- **EGL vendor filtering & memory trim**: `platform_wayland.nim` calls `preferPrimaryEglVendor()` before loading EGL so unused NVIDIA compiler/runtime libraries are not mapped on Mesa-primary systems (`__EGL_VENDOR_LIBRARY_FILENAMES`, `WISP_EGL_VENDORS=all`, `__NV_PRIME_RENDER_OFFLOAD`, `DRI_PRIME` override/skip). `src/app/runtime_metrics.nim` exposes `trimRuntimeMemory()` (yrc `GC_fullCollect()` + `releaseFreePages()` + Linux `madvise(MADV_DONTNEED)` over clean read-only shared-library smaps mappings); all apps call it after bootstrap/platform/renderer init and first frame (`runWispApp`, showcase, legacy demos) and the software renderer reuses its surface via `renderToRgbaInto`.

## Platform & Windowing
- **Linux**: native Wayland (`platform_wayland*.nim`), X11 (`platform_x11*.nim`), and legacy SDL2 (`platform_sdl.nim`).
- **TUI**: `platform_tui.nim` (termios raw mode, pending-sequence UTF-8/escape decoding, arrows/Home/End/PageUp/PageDown/Delete/Insert/Tab/Shift+Tab/modifiers, SGR mouse, alternate screen, `WISP_TUI_COLOR`).
- **Windows / macOS**: Win32 (`win32_abi.nim`, WGL 3.3, ConPTY) and Cocoa adapters.
- **Default window capabilities (all backends)**: pressing a `dragRegion` (`wkAppBar` or `Widget.dragRegion`) starts interactive window move; pressing the 8px edge band starts interactive resize — Wayland via `xdg_toplevel.move`/`resize`, X11 via EWMH `_NET_WM_MOVERESIZE`, Win32 via `WM_NCLBUTTONDOWN`, macOS via pointer-tracked `setFrame:display:`. Hovering an edge shows the matching resize cursor; `platform_common.nim` holds shared edge/drag-region/frame math. `capabilities()` reports `canInteractiveMoveResize`/`canMoveResize` per backend.
- **Popups & OS Services**: `native_popup.nim`, `os_appearance.nim`, `os_services.nim`.

## Text, Media & System Services
- **Fonts & Shaping**: `font_stb.nim` (+ `stb_truetype_impl.c`), optional FreeType hinter (`font_ft_hinter.nim`) and HarfBuzz shaping (`font_harfbuzz.nim`), shelf-packed glyph atlas with persistent CPU software atlas.
- **Images & SVG Paths**: `image_stb.nim` (+ `stb_image_impl.c`), `image_webp.nim`, `svg_path*.nim`.
- **Embedded Terminal**: `pty_posix.nim` / `pty_win32.nim` paired with `src/core/terminal_grid.nim` and `src/widgets/terminal_widget.nim`.
- **Accessibility**: `a11y_linux.nim`, `a11y_atspi*.nim`, `a11y_uia.nim`.

## Portable C ABI
`include/wisp_abi.h` declares the flat C11 ABI v2 for embedding or WASM host integration (`tools/wasm/`).
