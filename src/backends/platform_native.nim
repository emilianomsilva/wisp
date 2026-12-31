## Unified Zero-SDL2 Native OS Platform Facade (Win32, macOS Cocoa, Linux Wayland + X11/GLX).
## Layer 3 (backends): zero libSDL2 linkage or dependency on any OS target!

import contracts/[events, geometry, i18n_types, nodes, os_types, terminal_types]
import ./[native_popup, platform_cocoa, platform_win32, platform_common]
export platform_common.winEdgeTop, platform_common.winEdgeBottom, platform_common.winEdgeLeft, platform_common.winEdgeRight
when defined(windows):
  import ./pty_win32
else:
  import ./pty_posix

when defined(linux) or defined(bsd):
  import std/[os, strutils]
  import ./[platform_wayland, platform_wayland_win, wayland_clipboard,
    wayland_probe, wayland_text_input]
  import ./[desktop_integration, platform_x11, platform_x11_multi, platform_x11_popup,
    platform_x11_win, wayland_abi, wayland_popup, x11_gl_abi]
elif defined(windows):
  import ./[platform_win32_popup, win32_abi]
elif defined(macosx):
  import ./platform_cocoa_popup

export DropFileEvent, describeCocoaBackend, describeWin32Backend,
       NativePopup, NativePopupSpec, PopupAnchorEdge, getPopupSizes,
       makeCurrentPopup, makeCurrentParent, swapPopupBuffers, isPopupDismissed, closePopup
when defined(linux) or defined(bsd):
  export DetachedX11Window, openDetachedWindow, getDetachedSizes, makeCurrentDetached,
         makeCurrentPrimary, swapDetachedBuffers, pumpDetachedEvents, pumpDetachedInput,
         syncDetachedCursor, closeDetachedWindow

type
  NativePlatform* = ref object
    when defined(linux) or defined(bsd):
      useWayland*: bool
      wl*: nil WaylandPlatform
      x11*: nil X11Platform
    elif defined(windows):
      win32*: nil Win32Platform
    elif defined(macosx):
      cocoa*: nil CocoaPlatform
    backendSummary*: string
    lastHoverIdx*: int

when defined(linux) or defined(bsd):
  var gNativeUseWayland {.threadvar.}: bool ## mirrors NativePlatform.useWayland for the cdecl GL-proc callback (no platform ref there); set only in initNativePlatform/destroy

proc nativeGlGetProcAddress*(name: cstring): nil pointer {.cdecl.} =
  when defined(windows):
    wglGetProcAddress(name)
  elif defined(macosx):
    cocoaGlGetProc(name)
  elif defined(linux) or defined(bsd):
    if gNativeUseWayland: waylandGlGetProc(name)
    else: glXGetProcAddressArb(name)
  else:
    discard name; nil

proc initNativePlatform*(title: string; width, height, minW, minH: int32;
                         hidden = false; clientDecorations = false;
                         software = false): NativePlatform {.raises.} =
  ## Initializes pure-Nim native OS window + OpenGL 3.3 Core context with zero SDL2.
  ## Defaults to OS/server-side window controls (min/max/close); pass
  ## `clientDecorations = true` when drawing a custom titlebar on Wayland.
  when defined(windows):
    let w = initWin32Platform(title, width, height, minW, minH, hidden)
    result = NativePlatform(win32: w, backendSummary: "Zero-SDL2 (Win32/WGL dpi=" & $w.dpiScale & ")")
  elif defined(macosx):
    let c = initCocoaPlatform(title, width, height, minW, minH, hidden)
    result = NativePlatform(cocoa: c, backendSummary: "Zero-SDL2 (Cocoa/AppKit scale=" & $c.dpiScale & ")")
  elif defined(linux) or defined(bsd):
    discard ensureDesktopIntegration()
    let wl = probeWaylandSupport()
    let envBackend = getEnv("WISP_BACKEND").toLowerAscii()
    # Prefer native Wayland whenever the compositor socket is actually
    # connectable (probeWaylandSupport verifies it). DISPLAY is set in
    # virtually every Wayland session (XWayland), so gating on it being
    # empty silently forced blurry XWayland windows on GNOME.
    let wantWl = not software and (envBackend == "wayland" or (envBackend != "x11" and wl.available))
    if wantWl and wl.available and wl.hasWaylandEgl and wl.hasEgl:
      let wlPlat = initWaylandPlatform(title, width, height, minW, minH, hidden, clientDecorations)
      gNativeUseWayland = true
      return NativePlatform(useWayland: true, wl: wlPlat,
        backendSummary: "Zero-SDL2 (Native Wayland " & wl.compositorSocket & "/EGL scale=" & $wlPlat.dpiScale & ")")
    let x11 = initX11Platform(title, width, height, minW, minH, hidden, softwareOnly = software)
    gNativeUseWayland = false
    let wlTag = if wl.available: "Wayland=" & wl.compositorSocket & " + X11/GLX" else: "X11/GLX"
    result = NativePlatform(useWayland: false, x11: x11,
      backendSummary: "Zero-SDL2 (" & wlTag & ", dpi=" & $x11.dpiScale & ")")

proc setWindowTitle*(p: NativePlatform; title: string) =
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: setWindowTitle(w32, title)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: setWindowTitle(cocoa, title)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: setWindowTitle(wl, title)
    else:
      let x11 = p.x11
      if x11 != nil: setWindowTitle(x11, title)

proc capabilities*(p: NativePlatform): PlatformCapabilities =
  ## Reports which window/IME/multi-window features the active backend supports.
  if p == nil:
    return PlatformCapabilities()
  when defined(windows):
    result = PlatformCapabilities(
      canMaximize: true, canMinimize: true, canMoveResize: true,
      canInteractiveMoveResize: true, canImeSync: false,
      canDropFiles: true, canNativePopup: true)
  elif defined(macosx):
    result = PlatformCapabilities(
      canMaximize: true, canFullscreen: true, canMinimize: true,
      canMoveResize: true, canInteractiveMoveResize: true,
      canImeSync: false, canDropFiles: false, canNativePopup: true)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      let wlIme = if wl != nil: wl.textInputObj != nil else: false
      result = PlatformCapabilities(
        canMaximize: true, canFullscreen: true, canMinimize: true,
        canSetAppId: true, canInteractiveMoveResize: true, canShowWindowMenu: true,
        canMoveResize: false, canImeSync: wlIme,
        canMultiWindow: false, canDropFiles: true, canNativePopup: true
      )
    else:
      result = PlatformCapabilities(
        canMaximize: true, canFullscreen: true, canMinimize: true,
        canSetAppId: false, canInteractiveMoveResize: true, canShowWindowMenu: false,
        canMoveResize: true, canImeSync: false, canMultiWindow: true, canDropFiles: true, canNativePopup: true
      )
  else:
    result = PlatformCapabilities()

proc setWindowMaximized*(p: NativePlatform; on: bool) =
  ## Requests maximize/unmaximize (Win32 ShowWindow / Cocoa zoom: /
  ## xdg_toplevel or _NET_WM_STATE).
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: setWindowMaximizedWin32(w32, on)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: setWindowMaximized(cocoa, on)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: setWindowMaximizedWl(wl, on)
    else:
      let x11 = p.x11
      if x11 != nil: setWindowMaximizedX11(x11, on)
  else: discard on

proc setWindowFullscreen*(p: NativePlatform; on: bool) =
  if p == nil: return
  when defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: setWindowFullscreen(cocoa, on)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: setWindowFullscreenWl(wl, on)
    else:
      let x11 = p.x11
      if x11 != nil: setWindowFullscreenX11(x11, on)
  else: discard on

proc minimizeWindow*(p: NativePlatform) =
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: minimizeWindowWin32(w32)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: minimizeWindow(cocoa)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: minimizeWindowWl(wl)
    else:
      let x11 = p.x11
      if x11 != nil: minimizeWindowX11(x11)

proc setWindowAppId*(p: NativePlatform; appId: string) =
  ## Wayland: sets the xdg app_id (desktop-entry id). Other backends: no-op.
  if p == nil: return
  when defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: setWindowAppIdWl(wl, appId)
  else: discard appId

proc startWindowMove*(p: NativePlatform): bool =
  result = false
  ## Starts an OS interactive move from the preceding pointer press (Wayland
  ## xdg_toplevel.move; X11 _NET_WM_MOVERESIZE; Win32 WM_NCLBUTTONDOWN; Cocoa drag).
  if p == nil: return false
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: result = startWindowMoveWin32(w32)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: result = startWindowMoveCocoa(cocoa)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: result = startWindowMoveWl(wl)
    else:
      let x11 = p.x11
      if x11 != nil: result = startWindowMoveX11(x11)

proc startWindowResize*(p: NativePlatform; edges: uint32): bool =
  result = false
  ## Starts an OS interactive resize along `edges` (winEdge* bits) on every
  ## backend: Wayland resize, X11 _NET_WM_MOVERESIZE, Win32 hit test, Cocoa frame.
  if p == nil: return false
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: result = startWindowResizeWin32(w32, edges)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: result = startWindowResizeCocoa(cocoa, edges)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: result = startWindowResizeWl(wl, edges)
    else:
      let x11 = p.x11
      if x11 != nil: result = startWindowResizeX11(x11, edges)

proc showWindowMenu*(p: NativePlatform; x, y: int32): bool =
  result = false
  ## Wayland: asks the compositor for its window menu at surface coords.
  if p == nil: return false
  when defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil:
        showWindowMenuWl(wl, x, y); result = true
  else: discard (x, y)

proc moveResizeWindow*(p: NativePlatform; x, y, w, h: int32): bool =
  result = false
  ## Win32/X11: absolute placement (the WM may adjust). Wayland/Cocoa: false —
  ## the compositor owns placement.
  if p == nil: return false
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: result = moveResizeWindowWin32(w32, x, y, w, h)
  elif defined(linux) or defined(bsd):
    if not p.useWayland:
      let x11 = p.x11
      if x11 != nil: result = moveResizeWindowX11(x11, x, y, w, h)
  else: discard (x, y, w, h)

proc getSizes*(p: NativePlatform): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: getSizes(w32) else: (1'i32, 1'i32, 1'i32, 1'i32)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: getSizes(cocoa) else: (1'i32, 1'i32, 1'i32, 1'i32)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: getSizes(wl) else: (1'i32, 1'i32, 1'i32, 1'i32)
    else:
      let x11 = p.x11
      if x11 != nil: getSizes(x11) else: (1'i32, 1'i32, 1'i32, 1'i32)
  else: (1000'i32, 700'i32, 1000'i32, 700'i32)

proc presentSoftwareFrame*(p: NativePlatform; w, h: int32; rgba: openArray[uint8];
                           dirty = Rect()): bool =
  ## CPU framebuffer present hook: X11 blits via XPutImage; other backends
  ## currently keep the frame in RenderBackend.swPixels (headless fallback).
  if p == nil: return false
  when defined(linux) or defined(bsd):
    if not p.useWayland:
      let x11 = p.x11
      if x11 != nil: return presentSoftwareFrameX11(x11, w, h, rgba, dirty)
  discard w; discard h; discard rgba; discard dirty
  false

proc swapBuffers*(p: NativePlatform) =
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: swapBuffers(w32)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: swapBuffers(cocoa)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: swapBuffers(wl)
    else:
      let x11 = p.x11
      if x11 != nil: swapBuffers(x11)

proc makeClipboardOps*(p: NativePlatform): ClipboardOps =
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: makeWin32ClipboardOps(w32)
    else: ClipboardOps(getText: proc (): string = "", setText: proc (t: string) = discard t)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: makeCocoaClipboardOps(cocoa)
    else: ClipboardOps(getText: proc (): string = "", setText: proc (t: string) = discard t)
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: makeWaylandClipboardOps(wl)
      else: ClipboardOps(getText: proc (): string = "", setText: proc (t: string) = discard t)
    else:
      let x11 = p.x11
      if x11 != nil: makeX11ClipboardOps(x11)
      else: ClipboardOps(getText: proc (): string = "", setText: proc (t: string) = discard t)
  else:
    ClipboardOps(getText: proc (): string = "", setText: proc (t: string) = discard t)

proc makeTerminalOps*(): TerminalPtyOps =
  ## Embedded-terminal PTY service (ADR-019): POSIX forkpty on Linux/macOS/BSD,
  ## Windows ConPTY on Windows (dynamic kernel32 lookup), unavailable elsewhere.
  when defined(windows): makeWin32PtyOps()
  else: makePtyOps()

proc pollEvents*(p: NativePlatform; timeoutMs: int32; input: var UiInputState;
                 keyEv: var TextInputEvent; dt: var float32; hadInput: var bool): bool =
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: pollEvents(w32, timeoutMs, input, keyEv, dt, hadInput) else: false
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: pollEvents(cocoa, timeoutMs, input, keyEv, dt, hadInput) else: false
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: pollEvents(wl, timeoutMs, input, keyEv, dt, hadInput) else: false
    else:
      let x11 = p.x11
      if x11 != nil: pollEvents(x11, timeoutMs, input, keyEv, dt, hadInput) else: false
  else: false

proc popDroppedFiles*(p: NativePlatform): seq[DropFileEvent] =
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: popDroppedFiles(w32) else: @[]
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: popDroppedFiles(wl) else: @[]
    else:
      let x11 = p.x11
      if x11 != nil: popDroppedFiles(x11) else: @[]
  else: @[]

proc popF12Pressed*(p: NativePlatform): bool =
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: popF12Pressed(w32) else: false
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: popF12Pressed(cocoa) else: false
  elif defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: popF12Pressed(wl) else: false
    else:
      let x11 = p.x11
      if x11 != nil: popF12Pressed(x11) else: false
  else: false

proc setSwapInterval*(p: NativePlatform; interval: int32) =
  if p == nil: return
  when defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl != nil: setSwapInterval(wl, interval)
    else:
      let x11 = p.x11
      if x11 != nil: setSwapInterval(x11, interval)
  else: discard interval

proc syncCursor*(p: NativePlatform; hoveredId: string; nodes: openArray[InteractiveNode]) =
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: syncCursor(w32, hoveredId, nodes)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: syncCursor(cocoa, hoveredId, nodes)
  elif defined(linux) or defined(bsd):
    if not p.useWayland:
      let x11 = p.x11
      if x11 != nil: syncCursor(x11, hoveredId, nodes)
    else:
      let wl = p.wl
      if wl != nil:
        let wantKind = hoveredCursor(hoveredId, nodes, p.lastHoverIdx)
        syncWaylandCursor(wl, wantKind)
        syncWaylandWindowControls(wl, hoveredId, nodes)

proc syncIme*(p: NativePlatform; focusedId: string; nodes: openArray[InteractiveNode]) =
  when defined(linux) or defined(bsd):
    if p != nil:
      if p.useWayland:
        let wl = p.wl
        if wl != nil: syncWaylandIme(wl, focusedId, nodes)
      else:
        let x11 = p.x11
        if x11 != nil: syncIme(x11, focusedId, nodes)
  else:
    discard p; discard focusedId; discard nodes

proc openPopup*(p: NativePlatform; spec: NativePopupSpec): NativePopup =
  ## Opens a native OS popup surface (xdg_popup / X11 override_redirect / WS_POPUP / NSPanel).
  if p == nil: return nil
  when defined(linux) or defined(bsd):
    if p.useWayland:
      let wl = p.wl
      if wl == nil: return nil
      let wlPop = openWaylandPopup(wl, spec)
      if wlPop == nil: return nil
      result = NativePopup(useWayland: true, wl: wlPop)
    else:
      let x11 = p.x11
      if x11 == nil: return nil
      let xPop = openX11Popup(x11, spec)
      if xPop == nil: return nil
      result = NativePopup(useWayland: false, x11: xPop)
  elif defined(windows):
    let w32 = p.win32
    if w32 == nil: return nil
    let wPop = openWin32Popup(w32, spec)
    if wPop == nil: return nil
    result = NativePopup(win32: wPop)
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa == nil: return nil
    let cPop = openCocoaPopup(cocoa, spec)
    if cPop == nil: return nil
    result = NativePopup(cocoa: cPop)

proc destroy*(p: NativePlatform) =
  if p == nil: return
  when defined(windows):
    let w32 = p.win32
    if w32 != nil: destroy(w32); p.win32 = nil
  elif defined(macosx):
    let cocoa = p.cocoa
    if cocoa != nil: destroy(cocoa); p.cocoa = nil
  elif defined(linux) or defined(bsd):
    let wl = p.wl
    let x11 = p.x11
    if p.useWayland and wl != nil:
      destroy(wl); p.wl = nil
    elif not p.useWayland and x11 != nil:
      destroy(x11); p.x11 = nil
    if p.useWayland: gNativeUseWayland = false
