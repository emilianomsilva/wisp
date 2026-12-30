## Vulkan 1.x Stage 1: Instance, Physical/Logical Device, Queue, CommandPool & Buffer Allocator.
## Layer 3 (backends): imports ./vulkan_abi ONLY.

import ./vulkan_abi

type
  VulkanDeviceContext* = ref object
    vl*: VulkanLib
    inst*, physDev*, dev*, graphicsQueue*: VkPtr
    cmdPool*: VkHandle
    graphicsFam*: uint32
    gpuName*: string
    memProps*: VkPhysicalDeviceMemoryProperties

proc reqInst[T](getProc: VkGetInstProcAddr; inst: VkPtr; dst: var T; n: cstring): bool =
  let raw = getProc(inst, n)
  if raw == nil: return false
  dst = cast[T](raw)
  true

proc optInst[T](getProc: VkGetInstProcAddr; inst: VkPtr; dst: var T; n: cstring) =
  dst = cast[T](getProc(inst, n))

proc reqDev[T](getProc: VkGetDevProcAddr; dev: VkPtr; dst: var T; n: cstring): bool =
  let raw = getProc(dev, n)
  if raw == nil: return false
  dst = cast[T](raw)
  true

proc optDev[T](getProc: VkGetDevProcAddr; dev: VkPtr; dst: var T; n: cstring) =
  dst = cast[T](getProc(dev, n))

proc loadInstProcs(vl: VulkanLib; inst: VkPtr): bool =
  let gp = vl.getInstProc
  if not reqInst(gp, inst, vl.destroyInst, "vkDestroyInstance"): return false
  if not reqInst(gp, inst, vl.enumPhys, "vkEnumeratePhysicalDevices"): return false
  if not reqInst(gp, inst, vl.getPhysProps, "vkGetPhysicalDeviceProperties"): return false
  if not reqInst(gp, inst, vl.getPhysQFams, "vkGetPhysicalDeviceQueueFamilyProperties"): return false
  if not reqInst(gp, inst, vl.getPhysMem, "vkGetPhysicalDeviceMemoryProperties"): return false
  if not reqInst(gp, inst, vl.createDev, "vkCreateDevice"): return false
  if not reqInst(gp, inst, vl.getDevProc, "vkGetDeviceProcAddr"): return false
  optInst(gp, inst, vl.destroySurface, "vkDestroySurfaceKHR")
  optInst(gp, inst, vl.getSurfSupport, "vkGetPhysicalDeviceSurfaceSupportKHR")
  optInst(gp, inst, vl.getSurfCaps, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")
  optInst(gp, inst, vl.getSurfFmts, "vkGetPhysicalDeviceSurfaceFormatsKHR")
  optInst(gp, inst, vl.createWlSurf, "vkCreateWaylandSurfaceKHR")
  optInst(gp, inst, vl.createXlibSurf, "vkCreateXlibSurfaceKHR")
  optInst(gp, inst, vl.createWin32Surf, "vkCreateWin32SurfaceKHR")
  true

proc loadDevProcs(vl: VulkanLib; dev: VkPtr): bool =
  let gp = vl.getDevProc
  if not reqDev(gp, dev, vl.destroyDev, "vkDestroyDevice"): return false
  if not reqDev(gp, dev, vl.getDevQueue, "vkGetDeviceQueue"): return false
  if not reqDev(gp, dev, vl.devWaitIdle, "vkDeviceWaitIdle"): return false
  if not reqDev(gp, dev, vl.createCmdPool, "vkCreateCommandPool"): return false
  if not reqDev(gp, dev, vl.destroyCmdPool, "vkDestroyCommandPool"): return false
  if not reqDev(gp, dev, vl.createBuf, "vkCreateBuffer"): return false
  if not reqDev(gp, dev, vl.destroyBuf, "vkDestroyBuffer"): return false
  if not reqDev(gp, dev, vl.getBufMemReq, "vkGetBufferMemoryRequirements"): return false
  if not reqDev(gp, dev, vl.allocMem, "vkAllocateMemory"): return false
  if not reqDev(gp, dev, vl.freeMem, "vkFreeMemory"): return false
  if not reqDev(gp, dev, vl.bindBufMem, "vkBindBufferMemory"): return false
  if not reqDev(gp, dev, vl.mapMem, "vkMapMemory"): return false
  if not reqDev(gp, dev, vl.unmapMem, "vkUnmapMemory"): return false
  if not reqDev(gp, dev, vl.createImgView, "vkCreateImageView"): return false
  if not reqDev(gp, dev, vl.destroyImgView, "vkDestroyImageView"): return false
  if not reqDev(gp, dev, vl.createRp, "vkCreateRenderPass"): return false
  if not reqDev(gp, dev, vl.destroyRp, "vkDestroyRenderPass"): return false
  if not reqDev(gp, dev, vl.createFb, "vkCreateFramebuffer"): return false
  if not reqDev(gp, dev, vl.destroyFb, "vkDestroyFramebuffer"): return false
  if not reqDev(gp, dev, vl.allocCmdBufs, "vkAllocateCommandBuffers"): return false
  if not reqDev(gp, dev, vl.freeCmdBufs, "vkFreeCommandBuffers"): return false
  if not reqDev(gp, dev, vl.beginCmdBuf, "vkBeginCommandBuffer"): return false
  if not reqDev(gp, dev, vl.endCmdBuf, "vkEndCommandBuffer"): return false
  if not reqDev(gp, dev, vl.resetCmdBuf, "vkResetCommandBuffer"): return false
  if not reqDev(gp, dev, vl.cmdBeginRp, "vkCmdBeginRenderPass"): return false
  if not reqDev(gp, dev, vl.cmdEndRp, "vkCmdEndRenderPass"): return false
  if not reqDev(gp, dev, vl.queueSubmit, "vkQueueSubmit"): return false
  if not reqDev(gp, dev, vl.createSem, "vkCreateSemaphore"): return false
  if not reqDev(gp, dev, vl.destroySem, "vkDestroySemaphore"): return false
  if not reqDev(gp, dev, vl.createFence, "vkCreateFence"): return false
  if not reqDev(gp, dev, vl.destroyFence, "vkDestroyFence"): return false
  if not reqDev(gp, dev, vl.waitFences, "vkWaitForFences"): return false
  if not reqDev(gp, dev, vl.resetFences, "vkResetFences"): return false
  optDev(gp, dev, vl.createSwapchain, "vkCreateSwapchainKHR")
  optDev(gp, dev, vl.destroySwapchain, "vkDestroySwapchainKHR")
  optDev(gp, dev, vl.getSwapImgs, "vkGetSwapchainImagesKHR")
  optDev(gp, dev, vl.acquireNextImg, "vkAcquireNextImageKHR")
  optDev(gp, dev, vl.queuePresent, "vkQueuePresentKHR")
  true

proc destroy*(ctx: nil VulkanDeviceContext) =
  if ctx == nil: return
  let vl = ctx.vl
  if vl != nil and ctx.dev != nil:
    if vl.devWaitIdle != nil: discard vl.devWaitIdle(ctx.dev)
    if ctx.cmdPool != 0'u64 and vl.destroyCmdPool != nil:
      vl.destroyCmdPool(ctx.dev, ctx.cmdPool, cast[pointer](0))
      ctx.cmdPool = 0'u64
    if vl.destroyDev != nil: vl.destroyDev(ctx.dev, cast[pointer](0))
    ctx.dev = cast[VkPtr](0)
  if vl != nil and ctx.inst != nil and vl.destroyInst != nil:
    vl.destroyInst(ctx.inst, cast[pointer](0))
    ctx.inst = cast[VkPtr](0)
  unloadVulkanLib(vl)
  ctx.vl = cast[VulkanLib](0)

proc pickGraphicsQueueFam(vl: VulkanLib; phys: VkPtr): int32 =
  var cnt = 0'u32
  vl.getPhysQFams(phys, addr cnt, cast[ptr VkQueueFamilyProperties](0))
  if cnt == 0'u32: return -1'i32
  var fams = newSeq[VkQueueFamilyProperties](int(cnt))
  vl.getPhysQFams(phys, addr cnt, addr fams[0])
  for i in 0 ..< int(cnt):
    if (fams[i].queueFlags and VkQueueGraphicsBit) != 0'u32 and fams[i].queueCount > 0'u32:
      return int32(i)
  result = -1'i32

proc probeVulkanDeviceInfo*(apiMajor, apiMinor: var uint32;
                            primaryName: var string): int32 =
  ## Probes the Vulkan loader/instance without creating a logical device.
  ## Returns the physical-device count (0 when unavailable).
  let vl = loadVulkanLib()
  if vl == nil: return 0
  defer: unloadVulkanLib(vl)
  var rawVer = makeVkVersion(1, 0, 0)
  if vl.enumVer != nil:
    discard vl.enumVer(addr rawVer)
  apiMajor = (rawVer shr 22) and 0x7F'u32
  apiMinor = (rawVer shr 12) and 0x3FF'u32
  if vl.createInst == nil: return 0
  var appInfo = VkApplicationInfo(
    sType: 0'u32, pNext: cast[pointer](0), pApplicationName: "wisp".cstring,
    applicationVersion: 1'u32, pEngineName: "wisp".cstring,
    engineVersion: 1'u32, apiVersion: makeVkVersion(1, 0, 0)
  )
  var instInfo = VkInstanceCreateInfo(
    sType: 1'u32, pNext: cast[pointer](0), pApplicationInfo: addr appInfo,
    ppEnabledLayerNames: cast[ptr cstring](0),
    ppEnabledExtensionNames: cast[ptr cstring](0)
  )
  var inst: VkPtr = cast[VkPtr](0)
  if vl.createInst(addr instInfo, cast[pointer](0), addr inst) != VkSuccess or inst == cast[VkPtr](0):
    return 0
  if not loadInstProcs(vl, inst):
    if vl.destroyInst != nil: vl.destroyInst(inst, cast[pointer](0))
    return 0
  defer:
    if vl.destroyInst != nil: vl.destroyInst(inst, cast[pointer](0))
  var cnt = 0'u32
  discard vl.enumPhys(inst, addr cnt, cast[ptr VkPtr](0))
  result = int32(cnt)
  if cnt > 0'u32 and vl.getPhysProps != nil:
    var devs: seq[VkPtr] = @[]
    for _ in 0 ..< int(cnt):
      devs.add(cast[VkPtr](0))
    let rc = vl.enumPhys(inst, addr cnt, addr devs[0])
    if rc == VkSuccess or rc == 5'i32:
      var bestName = ""
      for i in 0 ..< int(cnt):
        var props = VkPhysicalDeviceProperties()
        vl.getPhysProps(devs[i], addr props)
        var nameStr = ""
        for ch in props.deviceName:
          if ch == '\0': break
          nameStr.add(ch)
        if bestName.len == 0 or props.deviceType == 2'u32:
          bestName = nameStr
          if props.deviceType == 2'u32: break
      primaryName = bestName

proc initVulkanDevice*(exts: openArray[string] = []; enableSwapchain = false): nil VulkanDeviceContext =
  ## Initializes Vulkan instance, best physical GPU, logical device, graphics queue, and command pool.
  let vl = loadVulkanLib()
  if vl == nil: return nil
  var appInfo = VkApplicationInfo(
    sType: VkStructureTypeAppInfo, pNext: cast[pointer](0),
    pApplicationName: "wisp".cstring,
    applicationVersion: 1'u32, pEngineName: "wisp".cstring,
    engineVersion: 1'u32, apiVersion: makeVkVersion(1, 0, 0)
  )
  var extBufs: seq[string] = @[]
  var extPtrs: seq[cstring] = @[]
  for e in exts:
    extBufs.add(e)
  for i in 0 ..< extBufs.len:
    extPtrs.add(extBufs[i].toCString())
  var instInfo = VkInstanceCreateInfo(
    sType: VkStructureTypeInstanceCreate, pNext: cast[pointer](0),
    pApplicationInfo: addr appInfo,
    ppEnabledLayerNames: cast[ptr cstring](0),
    enabledExtensionCount: uint32(extPtrs.len),
    ppEnabledExtensionNames: (if extPtrs.len > 0: addr extPtrs[0] else: cast[ptr cstring](0))
  )
  var inst: VkPtr = cast[VkPtr](0)
  if vl.createInst(addr instInfo, cast[pointer](0), addr inst) != VkSuccess or inst == cast[VkPtr](0):
    unloadVulkanLib(vl); return nil
  let ctx = VulkanDeviceContext(
    vl: vl, inst: inst,
    physDev: cast[VkPtr](0), dev: cast[VkPtr](0), graphicsQueue: cast[VkPtr](0)
  )
  if not loadInstProcs(vl, inst):
    ctx.destroy(); return nil

  var devCnt = 0'u32
  discard vl.enumPhys(inst, addr devCnt, cast[ptr VkPtr](0))
  if devCnt == 0'u32:
    ctx.destroy(); return nil
  var devs: seq[VkPtr] = @[]
  for _ in 0 ..< int(devCnt):
    devs.add(cast[VkPtr](0))
  discard vl.enumPhys(inst, addr devCnt, addr devs[0])

  var bestDev: VkPtr = cast[VkPtr](0)
  var bestFam = -1'i32
  var bestScore = -1'i32
  var bestName = ""
  for d in devs:
    let fam = pickGraphicsQueueFam(vl, d)
    if fam < 0'i32: continue
    var props = VkPhysicalDeviceProperties()
    vl.getPhysProps(d, addr props)
    let score = case props.deviceType
      of 2'u32: 4'i32 # discrete GPU
      of 1'u32: 3'i32 # integrated GPU
      of 3'u32: 2'i32 # virtual GPU
      else: 1'i32     # CPU / llvmpipe / other
    if score > bestScore:
      bestScore = score; bestDev = d; bestFam = fam
      bestName = ""
      for ch in props.deviceName:
        if ch == '\0': break
        bestName.add(ch)
  if bestDev == cast[VkPtr](0) or bestFam < 0'i32:
    ctx.destroy(); return nil
  ctx.physDev = bestDev; ctx.graphicsFam = uint32(bestFam); ctx.gpuName = bestName
  vl.getPhysMem(bestDev, addr ctx.memProps)

  var prio = 1.0'f32
  var qInfo = VkDeviceQueueCreateInfo(
    sType: VkStructureTypeDeviceQueueCreate, pNext: cast[pointer](0),
    queueFamilyIndex: ctx.graphicsFam, queueCount: 1'u32, pQueuePriorities: addr prio
  )
  var swapExt = "VK_KHR_swapchain".cstring
  var devInfo = VkDeviceCreateInfo(
    sType: VkStructureTypeDeviceCreate, pNext: cast[pointer](0),
    queueCreateInfoCount: 1'u32, pQueueCreateInfos: addr qInfo,
    ppEnabledLayerNames: cast[ptr cstring](0),
    enabledExtensionCount: (if enableSwapchain: 1'u32 else: 0'u32),
    ppEnabledExtensionNames: (if enableSwapchain: addr swapExt else: cast[ptr cstring](0)),
    pEnabledFeatures: cast[pointer](0)
  )
  if vl.createDev(bestDev, addr devInfo, cast[pointer](0), addr ctx.dev) != VkSuccess or ctx.dev == cast[VkPtr](0):
    ctx.destroy(); return nil
  if not loadDevProcs(vl, ctx.dev):
    ctx.destroy(); return nil
  vl.getDevQueue(ctx.dev, ctx.graphicsFam, 0'u32, addr ctx.graphicsQueue)

  var cpInfo = VkCommandPoolCreateInfo(
    sType: VkStructureTypeCommandPoolCreate, pNext: cast[pointer](0),
    flags: 0x00000002'u32, ## VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT
    queueFamilyIndex: ctx.graphicsFam
  )
  if vl.createCmdPool(ctx.dev, addr cpInfo, cast[pointer](0), addr ctx.cmdPool) != VkSuccess:
    ctx.destroy(); return nil
  result = ctx

proc findMemoryType*(ctx: VulkanDeviceContext; typeFilter, propFlags: uint32): int32 =
  if ctx == nil: return -1'i32
  for i in 0 ..< int(ctx.memProps.memoryTypeCount):
    if (typeFilter and (1'u32 shl uint32(i))) != 0'u32 and
       (ctx.memProps.memoryTypes[i].propertyFlags and propFlags) == propFlags:
      return int32(i)
  result = -1'i32

proc createBuffer*(ctx: VulkanDeviceContext; size: uint64; usage, memProps: uint32;
                   buf, mem: var VkHandle): bool =
  if ctx == nil or ctx.dev == nil or size == 0'u64: return false
  var bInfo = VkBufferCreateInfo(
    sType: VkStructureTypeBufferCreate, pNext: cast[pointer](0), size: size,
    usage: usage, sharingMode: VkSharingModeExclusive,
    pQueueFamilyIndices: cast[ptr uint32](0)
  )
  if ctx.vl.createBuf(ctx.dev, addr bInfo, cast[pointer](0), addr buf) != VkSuccess:
    return false
  var req = VkMemoryRequirements()
  ctx.vl.getBufMemReq(ctx.dev, buf, addr req)
  let mt = ctx.findMemoryType(req.memoryTypeBits, memProps)
  if mt < 0'i32:
    ctx.vl.destroyBuf(ctx.dev, buf, cast[pointer](0)); buf = 0'u64; return false
  var aInfo = VkMemoryAllocateInfo(
    sType: VkStructureTypeMemoryAllocate, pNext: cast[pointer](0),
    allocationSize: req.size, memoryTypeIndex: uint32(mt)
  )
  if ctx.vl.allocMem(ctx.dev, addr aInfo, cast[pointer](0), addr mem) != VkSuccess:
    ctx.vl.destroyBuf(ctx.dev, buf, cast[pointer](0)); buf = 0'u64; return false
  if ctx.vl.bindBufMem(ctx.dev, buf, mem, 0'u64) != VkSuccess:
    ctx.vl.freeMem(ctx.dev, mem, cast[pointer](0)); mem = 0'u64
    ctx.vl.destroyBuf(ctx.dev, buf, cast[pointer](0)); buf = 0'u64
    return false
  result = true

proc uploadBufferData*(ctx: VulkanDeviceContext; mem: VkHandle; size: uint64; data: pointer): bool =
  if ctx == nil or ctx.dev == nil or mem == 0'u64 or data == nil or size == 0'u64: return false
  var mapped: pointer = cast[pointer](0)
  if ctx.vl.mapMem(ctx.dev, mem, 0'u64, size, 0'u32, addr mapped) != VkSuccess or mapped == cast[pointer](0):
    return false
  copyMem(mapped, data, int(size))
  ctx.vl.unmapMem(ctx.dev, mem)
  result = true

proc destroyVulkanBuffer*(ctx: VulkanDeviceContext; buf, mem: VkHandle) =
  if ctx == nil or ctx.dev == nil: return
  if buf != 0'u64: ctx.vl.destroyBuf(ctx.dev, buf, cast[pointer](0))
  if mem != 0'u64: ctx.vl.freeMem(ctx.dev, mem, cast[pointer](0))
