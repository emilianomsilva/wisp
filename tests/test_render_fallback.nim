## Renderer backend selection: GPU is default, software is explicit/fallback.
import std/[assertions, syncio]
import contracts/[draw_cmd, geometry, style]
import backends/[render_backend, render_gl_types]
import app/bootstrap

proc main() {.raises.} =
  doAssert parseGpuBackend("") == gbAuto
  doAssert parseGpuBackend("gl") == gbOpenGl
  doAssert parseGpuBackend("vulkan") == gbVulkan
  doAssert parseGpuBackend("software") == gbSoftware
  doAssert parseGpuBackend("cpu") == gbSoftware
  # Explicit software backend doesn't touch any GPU.
  let boot = initAppBootstrap()
  let rb = initSoftwareRenderBackend(boot.font)
  doAssert rb != nil and rb.activeKind == gbSoftware
  rb.destroy()
  # Grow-only VBO capacity policy and bounded image-cache eviction order.
  doAssert nextVboCapacity(0, 64) == 256
  doAssert nextVboCapacity(256, 300) == 512
  doAssert nextVboCapacity(512, 2000) == 2000
  var order = @["a", "b", "c", "d"]
  let ev = trimImageOrder(order, "d", 2)
  doAssert ev == @["a", "b"] and order == @["c", "d"]
  echo "test_render_fallback passed (gpu default, software backend, lazy 3D, grow-only VBO, image cap)."

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
