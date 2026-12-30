## Pure-Nim Vulkan WSI, Swapchain, RenderPass, Framebuffer & Sync ABI types (Layer 3 backends).

type
  VkHandle* = uint64
  VkPtr* = pointer

  VkExtent2D* {.bycopy.} = object
    width*, height*: uint32

  VkOffset2D* {.bycopy.} = object
    x*, y*: int32

  VkRect2D* {.bycopy.} = object
    offset*: VkOffset2D
    extent*: VkExtent2D

  VkViewport* {.bycopy.} = object
    x*, y*, width*, height*, minDepth*, maxDepth*: float32

  VkClearColorValue* {.bycopy.} = object
    float32*: array[4, float32]

  VkClearDepthStencilValue* {.bycopy.} = object
    depth*: float32
    stencil*: uint32

  VkClearValue* {.bycopy, union.} = object
    color*: VkClearColorValue
    depthStencil*: VkClearDepthStencilValue

  VkSurfaceCapabilitiesKHR* {.bycopy.} = object
    minImageCount*, maxImageCount*: uint32
    currentExtent*, minImageExtent*, maxImageExtent*: VkExtent2D
    maxImageArrayLayers*, supportedTransforms*, currentTransform*: uint32
    supportedCompositeAlpha*, supportedUsageFlags*: uint32

  VkSurfaceFormatKHR* {.bycopy.} = object
    format*, colorSpace*: int32

  VkSwapchainCreateInfoKHR* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    surface*: VkHandle
    minImageCount*: uint32
    imageFormat*, imageColorSpace*: int32
    imageExtent*: VkExtent2D
    imageArrayLayers*, imageUsage*: uint32
    imageSharingMode*: int32
    queueFamilyIndexCount*: uint32
    pQueueFamilyIndices*: nil ptr uint32
    preTransform*, compositeAlpha*: uint32
    presentMode*: int32
    clipped*: uint32
    oldSwapchain*: VkHandle

  VkPresentInfoKHR* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    waitSemaphoreCount*: uint32
    pWaitSemaphores*: nil ptr VkHandle
    swapchainCount*: uint32
    pSwapchains*: nil ptr VkHandle
    pImageIndices*: nil ptr uint32
    pResults*: nil ptr int32

  VkComponentMapping* {.bycopy.} = object
    r*, g*, b*, a*: int32

  VkImageSubresourceRange* {.bycopy.} = object
    aspectMask*, baseMipLevel*, levelCount*, baseArrayLayer*, layerCount*: uint32

  VkImageViewCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    image*: VkHandle
    viewType*, format*: int32
    components*: VkComponentMapping
    subresourceRange*: VkImageSubresourceRange

  VkAttachmentDescription* {.bycopy.} = object
    flags*: uint32
    format*, samples*, loadOp*, storeOp*, stencilLoadOp*, stencilStoreOp*: int32
    initialLayout*, finalLayout*: int32

  VkAttachmentReference* {.bycopy.} = object
    attachment*: uint32
    layout*: int32

  VkSubpassDescription* {.bycopy.} = object
    flags*: uint32
    pipelineBindPoint*: int32
    inputAttachmentCount*: uint32
    pInputAttachments*: nil pointer
    colorAttachmentCount*: uint32
    pColorAttachments*: nil ptr VkAttachmentReference
    pResolveAttachments*, pDepthStencilAttachment*: nil pointer
    preserveAttachmentCount*: uint32
    pPreserveAttachments*: nil pointer

  VkSubpassDependency* {.bycopy.} = object
    srcSubpass*, dstSubpass*, srcStageMask*, dstStageMask*, srcAccessMask*, dstAccessMask*, dependencyFlags*: uint32

  VkRenderPassCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, attachmentCount*: uint32
    pAttachments*: nil ptr VkAttachmentDescription
    subpassCount*: uint32
    pSubpasses*: nil ptr VkSubpassDescription
    dependencyCount*: uint32
    pDependencies*: nil ptr VkSubpassDependency

  VkFramebufferCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    renderPass*: VkHandle
    attachmentCount*: uint32
    pAttachments*: nil ptr VkHandle
    width*, height*, layers*: uint32

  VkCommandBufferBeginInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    pInheritanceInfo*: nil pointer

  VkRenderPassBeginInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    renderPass*, framebuffer*: VkHandle
    renderArea*: VkRect2D
    clearValueCount*: uint32
    pClearValues*: nil ptr VkClearValue

  VkSubmitInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    waitSemaphoreCount*: uint32
    pWaitSemaphores*: nil ptr VkHandle
    pWaitDstStageMask*: nil ptr uint32
    commandBufferCount*: uint32
    pCommandBuffers*: nil ptr VkPtr
    signalSemaphoreCount*: uint32
    pSignalSemaphores*: nil ptr VkHandle

  VkWaylandSurfaceCreateInfoKHR* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    display*, surface*: nil pointer

  VkXlibSurfaceCreateInfoKHR* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    dpy*: nil pointer
    window*: uint64

  VkWin32SurfaceCreateInfoKHR* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    hinstance*, hwnd*: nil pointer

  VkDestroySurfaceKhrProc* = nil proc (inst: VkPtr; surf: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkGetSurfSupportProc* = nil proc (phys: VkPtr; qFam: uint32; surf: VkHandle; pSup: ptr uint32): int32 {.cdecl.}
  VkGetSurfCapsProc* = nil proc (phys: VkPtr; surf: VkHandle; pCaps: ptr VkSurfaceCapabilitiesKHR): int32 {.cdecl.}
  VkGetSurfFmtsProc* = nil proc (phys: VkPtr; surf: VkHandle; pCnt: ptr uint32; pFmts: ptr VkSurfaceFormatKHR): int32 {.cdecl.}
  VkCreateWlSurfProc* = nil proc (inst: VkPtr; pInfo: ptr VkWaylandSurfaceCreateInfoKHR; pAlloc: nil pointer; pSurf: ptr VkHandle): int32 {.cdecl.}
  VkCreateXlibSurfProc* = nil proc (inst: VkPtr; pInfo: ptr VkXlibSurfaceCreateInfoKHR; pAlloc: nil pointer; pSurf: ptr VkHandle): int32 {.cdecl.}
  VkCreateWin32SurfProc* = nil proc (inst: VkPtr; pInfo: ptr VkWin32SurfaceCreateInfoKHR; pAlloc: nil pointer; pSurf: ptr VkHandle): int32 {.cdecl.}
  VkCreateSwapchainProc* = nil proc (dev: VkPtr; pInfo: ptr VkSwapchainCreateInfoKHR; pAlloc: nil pointer; pSw: ptr VkHandle): int32 {.cdecl.}
  VkDestroySwapchainProc* = nil proc (dev: VkPtr; sw: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkGetSwapImgsProc* = nil proc (dev: VkPtr; sw: VkHandle; pCnt: ptr uint32; pImgs: ptr VkHandle): int32 {.cdecl.}
  VkAcquireNextImgProc* = nil proc (dev: VkPtr; sw: VkHandle; timeout: uint64; sem, fence: VkHandle; pIdx: ptr uint32): int32 {.cdecl.}
  VkQueuePresentProc* = nil proc (q: VkPtr; pInfo: ptr VkPresentInfoKHR): int32 {.cdecl.}
  VkCreateImgViewProc* = nil proc (dev: VkPtr; pInfo: ptr VkImageViewCreateInfo; pAlloc: nil pointer; pView: ptr VkHandle): int32 {.cdecl.}
  VkDestroyImgViewProc* = nil proc (dev: VkPtr; view: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkCreateRpProc* = nil proc (dev: VkPtr; pInfo: ptr VkRenderPassCreateInfo; pAlloc: nil pointer; pRp: ptr VkHandle): int32 {.cdecl.}
  VkDestroyRpProc* = nil proc (dev: VkPtr; rp: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkCreateFbProc* = nil proc (dev: VkPtr; pInfo: ptr VkFramebufferCreateInfo; pAlloc: nil pointer; pFb: ptr VkHandle): int32 {.cdecl.}
  VkDestroyFbProc* = nil proc (dev: VkPtr; fb: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkBeginCmdBufProc* = nil proc (cmd: VkPtr; pInfo: ptr VkCommandBufferBeginInfo): int32 {.cdecl.}
  VkEndCmdBufProc* = nil proc (cmd: VkPtr): int32 {.cdecl.}
  VkResetCmdBufProc* = nil proc (cmd: VkPtr; flags: uint32): int32 {.cdecl.}
  VkCmdBeginRpProc* = nil proc (cmd: VkPtr; pInfo: ptr VkRenderPassBeginInfo; contents: int32) {.cdecl.}
  VkCmdEndRpProc* = nil proc (cmd: VkPtr) {.cdecl.}
  VkQueueSubmitProc* = nil proc (q: VkPtr; cnt: uint32; pSubmits: ptr VkSubmitInfo; fence: VkHandle): int32 {.cdecl.}
  VkDestroySemProc* = nil proc (dev: VkPtr; sem: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkDestroyFenceProc* = nil proc (dev: VkPtr; fence: VkHandle; pAlloc: nil pointer) {.cdecl.}
  VkWaitFencesProc* = nil proc (dev: VkPtr; cnt: uint32; pFences: ptr VkHandle; waitAll: uint32; timeout: uint64): int32 {.cdecl.}
  VkResetFencesProc* = nil proc (dev: VkPtr; cnt: uint32; pFences: ptr VkHandle): int32 {.cdecl.}
