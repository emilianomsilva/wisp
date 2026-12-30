# Rendering & Platform Backends

All OS, GPU, font, media, and accessibility code lives under `src/backends/` behind swappable interfaces.

## Graphics Backends
- **OpenGL 3.3 Core**: `render_gl.nim`, `render_gl_init.nim`, `render_gl_3d.nim`, `render_gl_layer.nim`, `gl_loader.nim`.
- **Vulkan 1.x**: `render_vulkan.nim`, `vulkan_abi*.nim`, `vulkan_device.nim`, `vulkan_swapchain.nim`, `vulkan_pipeline.nim`, `vulkan_renderer*.nim`, `vulkan_upload.nim`, `vulkan_3d.nim`.
- **Software RGBA8 Renderer**: `render_software.nim`, `render_software_raster.nim`, `render_software_text.nim`, `render_software_layer.nim` (deterministic headless CPU rendering).
- **Backend Selector**: `render_backend.nim` chooses OpenGL or Vulkan via `WISP_BACKEND` / runtime capability probing.

## Platform & Windowing
- **Linux**: native Wayland (`platform_wayland*.nim`), X11 (`platform_x11*.nim`), and SDL2 (`platform_sdl.nim`).
- **Windows / macOS**: Win32 (`win32_abi.nim`) and Cocoa adapters.
- **Popups & OS Services**: `native_popup.nim`, `os_appearance.nim`, `os_services.nim`.

## Text, Media & System Services
- **Fonts & Shaping**: `font_stb.nim` (`src/vendor/stb_truetype.h`), optional FreeType hinter (`font_ft_hinter.nim`) and HarfBuzz shaping (`font_harfbuzz.nim`), shelf-packed glyph atlas.
- **Images & SVG Paths**: `image_stb.nim`, `image_webp.nim`, `svg_path*.nim`.
- **Embedded Terminal**: `pty_posix.nim` paired with `src/core/terminal_grid.nim` and `src/widgets/terminal_widget.nim`.
- **Accessibility**: `a11y_linux.nim`, `a11y_atspi*.nim`, `a11y_uia.nim`.

## Portable C ABI
`include/wisp_abi.h` declares the flat C11 ABI v2 for embedding or WASM host integration (`tools/wasm/`).
