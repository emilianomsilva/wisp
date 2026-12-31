## Unified GPU Render Backend Selector: Vulkan 1.x with OpenGL 3.3 Core Fallback (Layer 3 backends).
## Controlled via WISP_BACKEND=vulkan|gl|auto (default: gl/auto, transparent GL fallback).

const
  HasVulkanBackend* = not defined(wispNoVulkan) and not defined(wispTiny)
  Has3DBackend* = not defined(wispNo3D) and not defined(wispTiny)

import std/[os, strutils]
import contracts/[draw_cmd, geometry, nodes, scene_types]
import ./[font_stb, platform_native, render_gl, render_software]
when Has3DBackend:
  import ./render_gl_3d
when HasVulkanBackend:
  import ./render_vulkan

type
  GpuBackendKind* = enum
    gbAuto
    gbOpenGl
    gbVulkan
    gbSoftware

  RenderBackend* = ref object
    activeKind*: GpuBackendKind
    gl*: nil GlRenderer
    when Has3DBackend:
      gl3d*: nil Gl3DRenderer
    when HasVulkanBackend:
      vkCtx*: nil VulkanDeviceContext
      vkSurf*: VkHandle
      vkSw*: nil VulkanSwapchain
      vk*: nil VulkanRenderer
      vk3d*: nil Vulkan3DRenderer
    lastW*, lastH*: int32
    swFont*: nil FontEngine
    swPixels*: seq[uint8]
    swW*, swH*: int32

proc parseGpuBackend*(envVal: string): GpuBackendKind =
  case envVal.strip().toLowerAscii()
  of "vulkan", "vk": gbVulkan
  of "gl", "opengl": gbOpenGl
  of "software", "cpu", "sw": gbSoftware
  else: gbAuto

proc selectGpuBackend*(): GpuBackendKind =
  parseGpuBackend(getEnv("WISP_BACKEND"))

when HasVulkanBackend:
  proc tryInitVulkanForPlatform(plat: nil NativePlatform; font: nil FontEngine): nil RenderBackend =
    if plat == nil or not probeVulkanSupport().available:
      return nil
    let sz = plat.getSizes()
    var ctx: nil VulkanDeviceContext = nil
    var surf: VkHandle = 0'u64
    when defined(linux) or defined(bsd):
      let wl = plat.wl
      let x11 = plat.x11
      if plat.useWayland and wl != nil and wl.dpy != nil:
        ctx = initVulkanDevice(["VK_KHR_surface", "VK_KHR_wayland_surface"], enableSwapchain = true)
        if ctx != nil:
          let wlDpy = wl.dpy
          let wlSurf = wl.wlSurf
          if wlDpy != nil and wlSurf != nil: surf = ctx.createWaylandSurface(wlDpy, wlSurf)
      elif not plat.useWayland and x11 != nil and x11.dpy != nil:
        ctx = initVulkanDevice(["VK_KHR_surface", "VK_KHR_xlib_surface"], enableSwapchain = true)
        if ctx != nil:
          let xDpy = x11.dpy
          if xDpy != nil: surf = ctx.createXlibSurface(xDpy, x11.win)
    elif defined(windows):
      let w32 = plat.win32
      if w32 != nil:
        let hwnd = w32.hwnd
        if hwnd != nil:
          ctx = initVulkanDevice(["VK_KHR_surface", "VK_KHR_win32_surface"], enableSwapchain = true)
          if ctx != nil: surf = ctx.createWin32Surface(cast[pointer](0), hwnd)
    if ctx == nil or surf == 0'u64:
      if ctx != nil: ctx.destroy()
      return nil
    let sw = initVulkanSwapchain(ctx, surf, sz.drawableW, sz.drawableH)
    if sw == nil:
      ctx.destroySurface(surf); ctx.destroy(); return nil
    let vr = initVulkanRenderer(ctx, sw.renderPass, font)
    if vr == nil:
      sw.destroy(); ctx.destroySurface(surf); ctx.destroy(); return nil
    when Has3DBackend:
      let v3d: nil Vulkan3DRenderer = initVulkan3DRenderer()
    else:
      let v3d: nil Vulkan3DRenderer = nil
    result = RenderBackend(
      activeKind: gbVulkan, gl: nil,
      gl3d: (when Has3DBackend: nil else: nil),
      vkCtx: ctx, vkSurf: surf, vkSw: sw,
      vk: vr, vk3d: v3d, lastW: sz.drawableW, lastH: sz.drawableH
    )

proc initSoftwareRenderBackend*(font: FontEngine): RenderBackend =
  ## CPU rasterizer backend (deterministic fallback / headless).
  RenderBackend(activeKind: gbSoftware, swFont: font)

proc initRenderBackend*(plat: nil NativePlatform; font: FontEngine;
                        want = selectGpuBackend()): RenderBackend {.raises.} =
  ## GPU-first: Vulkan when explicitly requested falls back to OpenGL 3.3
  ## Core; OpenGL is the default (`WISP_BACKEND=auto|gl`). `WISP_BACKEND=software`
  ## selects the CPU rasterizer; GL init failure falls back to CPU when possible.
  if want == gbSoftware:
    return initSoftwareRenderBackend(font)
  when HasVulkanBackend:
    if want == gbVulkan:
      let vkRb = tryInitVulkanForPlatform(plat, font)
      if vkRb != nil:
        return vkRb
  let getProc = cast[proc (name: cstring): pointer {.cdecl.}](nativeGlGetProcAddress)
  try:
    let gl = initGlRenderer(getProc, font)
    ## 3D subsystem is initialized lazily on first Scene3DFrame.
    result = RenderBackend(activeKind: gbOpenGl, gl: gl, gl3d: nil)
  except ErrorCode:
    if want == gbAuto or want == gbOpenGl:
      result = initSoftwareRenderBackend(font)
    else:
      raise

proc registerImages*(rb: RenderBackend; assets: openArray[ImageAsset]) =
  if rb == nil: return
  case rb.activeKind
  of gbVulkan:
    when HasVulkanBackend:
      let vk = rb.vk
      if vk != nil: vk.registerImages(assets)
    else:
      discard
  of gbSoftware:
    discard
  of gbOpenGl, gbAuto:
    let gl = rb.gl
    if gl != nil: gl.registerImages(assets)

proc renderFrame*(rb: RenderBackend; plat: NativePlatform;
                  logicalW, logicalH, drawableW, drawableH: int32;
                  clearColor: Color; cmds: openArray[DrawCmd];
                  scenes3d: openArray[tuple[frame: Scene3DFrame, clipRect: Rect]] = [];
                  dirty = Rect()) =
  if rb == nil: return
  case rb.activeKind
  of gbVulkan:
    when HasVulkanBackend:
      let vkSw = rb.vkSw
      if vkSw == nil: return
      if drawableW != rb.lastW or drawableH != rb.lastH:
        if vkSw.recreate(drawableW, drawableH):
          rb.lastW = drawableW; rb.lastH = drawableH
        else:
          return
      let vk = rb.vk
      if vk != nil:
        ## preDrawCb runs synchronously inside renderFrame; borrow the
        ## openArray via pointer instead of deep-copying every Scene3DFrame.
        ## Build it once and reuse it on the out-of-date retry so the second
        ## attempt keeps the 3D scenes instead of dropping the callback.
        var preDraw: nil proc (vr: VulkanRenderer) {.closure.} = nil
        when Has3DBackend:
          let vk3d = rb.vk3d
          if scenes3d.len > 0 and vk3d != nil:
            type SceneItem = tuple[frame: Scene3DFrame, clipRect: Rect]
            let p3d = cast[ptr UncheckedArray[SceneItem]](unsafeAddr scenes3d[0])
            let n3d = scenes3d.len
            let vk3dRef = vk3d
            preDraw = proc (vr: VulkanRenderer) {.closure.} =
              let r3 = vk3dRef
              if r3 == nil: return
              for i in 0 ..< n3d:
                if p3d[i].clipRect.w > 2.0'f32 and p3d[i].clipRect.h > 2.0'f32:
                  r3.renderScene3D(vr, p3d[i].frame, p3d[i].clipRect)
        else:
          discard
        proc noopPreDraw(vr: VulkanRenderer) {.closure.} = discard
        let cb: proc (vr: VulkanRenderer) {.closure.} =
          if preDraw != nil: preDraw else: noopPreDraw
        var ok = vk.renderFrame(vkSw, logicalW, logicalH, drawableW, drawableH,
                                clearColor, cmds, cb)
        if not ok and vkSw.outOfDate:
          if vkSw.recreate(drawableW, drawableH):
            rb.lastW = drawableW; rb.lastH = drawableH
            ok = vk.renderFrame(vkSw, logicalW, logicalH, drawableW, drawableH,
                                clearColor, cmds, cb)
        discard ok
    else:
      discard
  of gbSoftware:
    var surf = SoftwareSurface(width: rb.swW, height: rb.swH, rgba: rb.swPixels)
    renderToRgbaInto(surf, logicalW, logicalH, clearColor, cmds, rb.swFont)
    rb.swPixels = surf.rgba
    rb.swW = surf.width; rb.swH = surf.height
    discard presentSoftwareFrame(plat, surf.width, surf.height, rb.swPixels, dirty)
  of gbOpenGl, gbAuto:
    let gl = rb.gl
    if gl != nil:
      ## GL render-order contract (BE-05/BE-06): 2D main pass -> 3D scenes ->
      ## 2D overlay pass -> single final encode blit (finishFrame). 3D targets
      ## the shared frame FBO and linear pipeline so encodeFinal never erases it.
      gl.beginFrame(logicalW, logicalH, drawableW, drawableH, clearColor)
      gl.submitFrameCmds(cmds)
      when Has3DBackend:
        if scenes3d.len > 0 and rb.gl3d == nil:
          let gp = cast[proc (name: cstring): pointer {.cdecl.}](nativeGlGetProcAddress)
          try:
            rb.gl3d = initGl3DRenderer(gp)
          except ErrorCode:
            rb.gl3d = nil
        let gl3d = rb.gl3d
        if gl3d != nil:
          let targetFbo = gl.renderTargetFbo()
          let targetIsMsaa = targetFbo == gl.surfaceMsaaFbo and gl.surfaceMsaaFbo != 0'u32
          for s in scenes3d:
            if s.clipRect.w > 2.0'f32 and s.clipRect.h > 2.0'f32:
              gl3d.renderScene3D(s.frame, logicalW, logicalH, drawableW, drawableH,
                                 s.clipRect, targetFbo, gl.linearOn, targetIsMsaa)
      else:
        discard scenes3d
      gl.finishFrame()
    else:
      discard scenes3d
    if plat != nil: plat.swapBuffers()

proc estimatedVramBytes*(rb: nil RenderBackend): int64 =
  ## Estimated GPU/CPU framebuffer memory in bytes (0 when unavailable).
  if rb == nil: return 0
  case rb.activeKind
  of gbOpenGl, gbAuto:
    let gl = rb.gl
    if gl != nil: return gl.estimatedVramBytes()
    0'i64
  of gbSoftware:
    int64(rb.swPixels.len)
  of gbVulkan:
    0'i64

proc destroy*(rb: nil RenderBackend) =
  if rb == nil: return
  case rb.activeKind
  of gbVulkan:
    when HasVulkanBackend:
      let vk = rb.vk
      if vk != nil: vk.destroy(); rb.vk = nil
      let vkSw = rb.vkSw
      if vkSw != nil: vkSw.destroy(); rb.vkSw = nil
      let vkCtx = rb.vkCtx
      if vkCtx != nil:
        if rb.vkSurf != 0'u64: vkCtx.destroySurface(rb.vkSurf); rb.vkSurf = 0'u64
        vkCtx.destroy(); rb.vkCtx = nil
    else:
      discard
  of gbSoftware:
    rb.swPixels.setLen(0)
  of gbOpenGl, gbAuto:
    let gl = rb.gl
    if gl != nil: gl.destroy(); rb.gl = nil
    when Has3DBackend:
      let gl3d = rb.gl3d
      if gl3d != nil: gl3d.destroy(); rb.gl3d = nil
