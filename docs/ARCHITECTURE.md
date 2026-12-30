# wisp Architecture

**wisp** is a native compiled GUI library for **Nimony (Nim 3) 6.0.0+** designed around strict layer isolation, deterministic headless layout/logic, and swappable OS/GPU backends.

## Layers

```text
src/
├── wisp.nim        # Public umbrella (re-exports contracts + core + widgets)
├── contracts/      # Layer 1 — Pure value types matching spec/*.json
├── core/           # Layer 2 — Headless engine (no OS/GPU/FFI)
├── widgets/        # Layer 2.5 — Declarative widget engine & keyed reconciler
├── backends/       # Layer 3 — OS/GPU/font/FFI adapters
└── app/            # Layer 4 — Native desktop demo applications
```

### Dependency Rules
- `contracts/` imports only pure Nimony stdlib types (zero OS, display, GPU, or C imports).
- `core/` imports `contracts/` and pure stdlib modules.
- `widgets/` imports `contracts/` and `core/`.
- `wisp.nim` re-exports only `contracts/`, `core/`, and `widgets/` so downstream headless consumers never pull in display or GPU libraries.
- `backends/` owns all windowing, OpenGL/Vulkan, software rasterization, font rasterization/shaping, PTY, and accessibility bindings.
- `app/` wires everything together into runnable desktop applications.

## Design Principles
1. **Memory safety**: `--mm:yrc` (thread-safe reference counting with cycle collection), explicit nilability (`nil T`, `nil pointer`, `nil proc`), and `--boundchecks:on`.
2. **Simplicity & speed**: flat value types, deterministic frame stepping, and zero runtime browser or WebView overhead.
3. **Cross-platform**: pure-Nim core/widgets plus swappable platform/GPU backends for Linux (Wayland/X11/SDL2), Windows (Win32), and macOS (Cocoa).
4. **Explicit errors**: `{.raises.}` and `ErrorCode` throughout (no bare `except:` or string-heavy exception objects).
