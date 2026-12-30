## Pure-Nim Vulkan Graphics Pipeline, Descriptor, Image & Draw Command ABI (Layer 3 backends).

import ./vulkan_abi

const
  VkStructureTypeShaderModuleCreate* = 16'u32
  VkStructureTypePipelineShaderStageCreate* = 18'u32
  VkStructureTypePipelineVertexInputCreate* = 19'u32
  VkStructureTypePipelineInputAsmCreate* = 20'u32
  VkStructureTypePipelineViewportCreate* = 22'u32
  VkStructureTypePipelineRasterCreate* = 23'u32
  VkStructureTypePipelineMsaaCreate* = 24'u32
  VkStructureTypePipelineColorBlendCreate* = 26'u32
  VkStructureTypePipelineDynamicCreate* = 27'u32
  VkStructureTypeGraphicsPipelineCreate* = 28'u32
  VkStructureTypePipelineLayoutCreate* = 30'u32
  VkStructureTypeSamplerCreate* = 31'u32
  VkStructureTypeDescSetLayoutCreate* = 32'u32
  VkStructureTypeDescPoolCreate* = 33'u32
  VkStructureTypeDescSetAlloc* = 34'u32
  VkStructureTypeWriteDescSet* = 35'u32
  VkStructureTypeImageCreate* = 14'u32
  VkStructureTypePipelineDepthStencilCreate* = 27'u32
  VkStructureTypeImageMemoryBarrier* = 45'u32
  VkShaderStageVertexBit* = 0x00000001'u32
  VkShaderStageFragmentBit* = 0x00000010'u32
  VkFormatR8G8B8A8Unorm* = 37'i32
  VkFormatR8G8B8A8Srgb* = 43'i32
  VkFormatR32G32Sfloat* = 103'i32
  VkFormatR32G32B32A32Sfloat* = 109'i32
  VkImageUsageTransferDstBit* = 0x00000002'u32
  VkImageUsageSampledBit* = 0x00000004'u32
  VkImageLayoutTransferDstOpt* = 7'i32
  VkImageLayoutShaderReadOnlyOpt* = 5'i32
  VkDescriptorTypeCombinedImageSampler* = 1'i32
  VkMemoryPropertyDeviceLocalBit* = 0x00000001'u32
  VkPipelineStageFragmentShaderBit* = 0x00000080'u32
  VkPipelineStageTransferBit* = 0x00001000'u32
  VkAccessShaderReadBit* = 0x00000020'u32
  VkAccessTransferWriteBit* = 0x00001000'u32

type
  VkShaderModuleCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    codeSize*: csize_t
    pCode*: nil ptr uint32

  VkPipelineShaderStageCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, stage*: uint32
    module*: VkHandle
    pName*: cstring
    pSpecializationInfo*: nil pointer

  VkVertexInputBindingDescription* {.bycopy.} = object
    binding*, stride*, inputRate*: uint32

  VkVertexInputAttributeDescription* {.bycopy.} = object
    location*, binding*: uint32
    format*: int32
    offset*: uint32

  VkPipelineVertexInputStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, vertexBindingDescriptionCount*: uint32
    pVertexBindingDescriptions*: nil ptr VkVertexInputBindingDescription
    vertexAttributeDescriptionCount*: uint32
    pVertexAttributeDescriptions*: nil ptr VkVertexInputAttributeDescription

  VkPipelineInputAssemblyStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    topology*: int32
    primitiveRestartEnable*: uint32

  VkPipelineViewportStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, viewportCount*: uint32
    pViewports*: nil ptr VkViewport
    scissorCount*: uint32
    pScissors*: nil ptr VkRect2D

  VkPipelineRasterizationStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, depthClampEnable*, rasterizerDiscardEnable*: uint32
    polygonMode*, cullMode*, frontFace*: int32
    depthBiasEnable*: uint32
    depthBiasConstantFactor*, depthBiasClamp*, depthBiasSlopeFactor*, lineWidth*: float32

  VkPipelineMultisampleStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    rasterizationSamples*: int32
    sampleShadingEnable*: uint32
    minSampleShading*: float32
    pSampleMask*: nil pointer
    alphaToCoverageEnable*, alphaToOneEnable*: uint32

  VkPipelineColorBlendAttachmentState* {.bycopy.} = object
    blendEnable*: uint32
    srcColorBlendFactor*, dstColorBlendFactor*, colorBlendOp*: int32
    srcAlphaBlendFactor*, dstAlphaBlendFactor*, alphaBlendOp*: int32
    colorWriteMask*: uint32

  VkPipelineColorBlendStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, logicOpEnable*: uint32
    logicOp*: int32
    attachmentCount*: uint32
    pAttachments*: nil ptr VkPipelineColorBlendAttachmentState
    blendConstants*: array[4, float32]

  VkStencilOpState* {.bycopy.} = object
    failOp*, passOp*, depthFailOp*, compareOp*: int32
    compareMask*, writeMask*, reference*: uint32

  VkPipelineDepthStencilStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, depthTestEnable*, depthWriteEnable*: uint32
    depthCompareOp*: int32
    depthBoundsTestEnable*, stencilTestEnable*: uint32
    front*, back*: VkStencilOpState
    minDepthBounds*, maxDepthBounds*: float32

  VkPipelineDynamicStateCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, dynamicStateCount*: uint32
    pDynamicStates*: nil ptr int32

  VkPushConstantRange* {.bycopy.} = object
    stageFlags*, offset*, size*: uint32

  VkPipelineLayoutCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, setLayoutCount*: uint32
    pSetLayouts*: nil ptr VkHandle
    pushConstantRangeCount*: uint32
    pPushConstantRanges*: nil ptr VkPushConstantRange

  VkGraphicsPipelineCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, stageCount*: uint32
    pStages*: nil ptr VkPipelineShaderStageCreateInfo
    pVertexInputState*: nil ptr VkPipelineVertexInputStateCreateInfo
    pInputAssemblyState*: nil ptr VkPipelineInputAssemblyStateCreateInfo
    pTessellationState*: nil pointer
    pViewportState*: nil ptr VkPipelineViewportStateCreateInfo
    pRasterizationState*: nil ptr VkPipelineRasterizationStateCreateInfo
    pMultisampleState*: nil ptr VkPipelineMultisampleStateCreateInfo
    pDepthStencilState*: nil pointer
    pColorBlendState*: nil ptr VkPipelineColorBlendStateCreateInfo
    pDynamicState*: nil ptr VkPipelineDynamicStateCreateInfo
    layout*, renderPass*: VkHandle
    subpass*: uint32
    basePipelineHandle*: VkHandle
    basePipelineIndex*: int32

  VkDescriptorSetLayoutBinding* {.bycopy.} = object
    binding*: uint32
    descriptorType*: int32
    descriptorCount*, stageFlags*: uint32
    pImmutableSamplers*: nil pointer

  VkDescriptorSetLayoutCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, bindingCount*: uint32
    pBindings*: nil ptr VkDescriptorSetLayoutBinding

  VkDescriptorPoolSize* {.bycopy.} = object
    kind*: int32
    descriptorCount*: uint32

  VkDescriptorPoolCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*, maxSets*, poolSizeCount*: uint32
    pPoolSizes*: nil ptr VkDescriptorPoolSize

  VkDescriptorSetAllocateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    descriptorPool*: VkHandle
    descriptorSetCount*: uint32
    pSetLayouts*: nil ptr VkHandle

  VkDescriptorImageInfo* {.bycopy.} = object
    sampler*, imageView*: VkHandle
    imageLayout*: int32

  VkWriteDescriptorSet* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    dstSet*: VkHandle
    dstBinding*, dstArrayElement*, descriptorCount*: uint32
    descriptorType*: int32
    pImageInfo*: nil ptr VkDescriptorImageInfo
    pBufferInfo*, pTexelBufferView*: nil pointer

  VkSamplerCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    magFilter*, minFilter*, mipmapMode*, addressModeU*, addressModeV*, addressModeW*: int32
    mipLodBias*: float32
    anisotropyEnable*: uint32
    maxAnisotropy*: float32
    compareEnable*: uint32
    compareOp*: int32
    minLod*, maxLod*: float32
    borderColor*: int32
    unnormalizedCoordinates*: uint32

  VkImageCreateInfo* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    flags*: uint32
    imageType*, format*: int32
    extent*: VkExtent3D
    mipLevels*, arrayLayers*: uint32
    samples*, tiling*: int32
    usage*: uint32
    sharingMode*: int32
    queueFamilyIndexCount*: uint32
    pQueueFamilyIndices*: nil ptr uint32
    initialLayout*: int32

  VkImageSubresourceLayers* {.bycopy.} = object
    aspectMask*, mipLevel*, baseArrayLayer*, layerCount*: uint32

  VkBufferImageCopy* {.bycopy.} = object
    bufferOffset*: uint64
    bufferRowLength*, bufferImageHeight*: uint32
    imageSubresource*: VkImageSubresourceLayers
    imageOffset*: VkOffset3D
    imageExtent*: VkExtent3D

  VkOffset3D* {.bycopy.} = object
    x*, y*, z*: int32

  VkImageMemoryBarrier* {.bycopy.} = object
    sType*: uint32
    pNext*: nil pointer
    srcAccessMask*, dstAccessMask*: uint32
    oldLayout*, newLayout*: int32
    srcQueueFamilyIndex*, dstQueueFamilyIndex*: uint32
    image*: VkHandle
    subresourceRange*: VkImageSubresourceRange

  VkPipeProcs* = ref object
    createShaderMod*: nil proc (dev: VkPtr; pInfo: ptr VkShaderModuleCreateInfo; pAlloc: nil pointer; pMod: ptr VkHandle): int32 {.cdecl.}
    destroyShaderMod*: nil proc (dev: VkPtr; m: VkHandle; pAlloc: nil pointer) {.cdecl.}
    createDescLayout*: nil proc (dev: VkPtr; pInfo: ptr VkDescriptorSetLayoutCreateInfo; pAlloc: nil pointer; pL: ptr VkHandle): int32 {.cdecl.}
    destroyDescLayout*: nil proc (dev: VkPtr; l: VkHandle; pAlloc: nil pointer) {.cdecl.}
    createDescPool*: nil proc (dev: VkPtr; pInfo: ptr VkDescriptorPoolCreateInfo; pAlloc: nil pointer; pP: ptr VkHandle): int32 {.cdecl.}
    destroyDescPool*: nil proc (dev: VkPtr; p: VkHandle; pAlloc: nil pointer) {.cdecl.}
    allocDescSets*: nil proc (dev: VkPtr; pInfo: ptr VkDescriptorSetAllocInfoPtr; pSets: ptr VkHandle): int32 {.cdecl.}
    freeDescSets*: nil proc (dev: VkPtr; pool: VkHandle; cnt: uint32; pSets: ptr VkHandle): int32 {.cdecl.}
    updateDescSets*: nil proc (dev: VkPtr; wCnt: uint32; pW: ptr VkWriteDescriptorSet; cCnt: uint32; pC: nil pointer) {.cdecl.}
    createPipeLayout*: nil proc (dev: VkPtr; pInfo: ptr VkPipelineLayoutCreateInfo; pAlloc: nil pointer; pL: ptr VkHandle): int32 {.cdecl.}
    destroyPipeLayout*: nil proc (dev: VkPtr; l: VkHandle; pAlloc: nil pointer) {.cdecl.}
    createGraphicsPipes*: nil proc (dev: VkPtr; cache: VkHandle; cnt: uint32; pInfos: ptr VkGraphicsPipelineCreateInfo; pAlloc: nil pointer; pPipes: ptr VkHandle): int32 {.cdecl.}
    destroyPipe*: nil proc (dev: VkPtr; p: VkHandle; pAlloc: nil pointer) {.cdecl.}
    createSampler*: nil proc (dev: VkPtr; pInfo: ptr VkSamplerCreateInfo; pAlloc: nil pointer; pS: ptr VkHandle): int32 {.cdecl.}
    destroySampler*: nil proc (dev: VkPtr; s: VkHandle; pAlloc: nil pointer) {.cdecl.}
    createImg*: nil proc (dev: VkPtr; pInfo: ptr VkImageCreateInfo; pAlloc: nil pointer; pImg: ptr VkHandle): int32 {.cdecl.}
    destroyImg*: nil proc (dev: VkPtr; img: VkHandle; pAlloc: nil pointer) {.cdecl.}
    getImgMemReq*: nil proc (dev: VkPtr; img: VkHandle; pReq: ptr VkMemoryRequirements) {.cdecl.}
    bindImgMem*: nil proc (dev: VkPtr; img, mem: VkHandle; off: uint64): int32 {.cdecl.}
    cmdBindPipe*: nil proc (cmd: VkPtr; bindPt: int32; pipe: VkHandle) {.cdecl.}
    cmdSetViewport*: nil proc (cmd: VkPtr; first, cnt: uint32; pVp: ptr VkViewport) {.cdecl.}
    cmdSetScissor*: nil proc (cmd: VkPtr; first, cnt: uint32; pSc: ptr VkRect2D) {.cdecl.}
    cmdBindVertBufs*: nil proc (cmd: VkPtr; first, cnt: uint32; pBufs: ptr VkHandle; pOffs: ptr uint64) {.cdecl.}
    cmdBindDescSets*: nil proc (cmd: VkPtr; bindPt: int32; layout: VkHandle; first, cnt: uint32; pSets: ptr VkHandle; dynCnt: uint32; pDyn: ptr uint32) {.cdecl.}
    cmdPushConstants*: nil proc (cmd: VkPtr; layout: VkHandle; stages, off, sz: uint32; pVals: pointer) {.cdecl.}
    cmdDraw*: nil proc (cmd: VkPtr; vCnt, iCnt, firstV, firstI: uint32) {.cdecl.}
    cmdPipeBarrier*: nil proc (cmd: VkPtr; srcStage, dstStage, depFlags, mCnt: uint32; pM: nil pointer; bCnt: uint32; pB: nil pointer; iCnt: uint32; pI: ptr VkImageMemoryBarrier) {.cdecl.}
    cmdCopyBufToImg*: nil proc (cmd: VkPtr; srcBuf: VkHandle; dstImg: VkHandle; layout: int32; regCnt: uint32; pRegs: ptr VkBufferImageCopy) {.cdecl.}
    queueWaitIdle*: nil proc (q: VkPtr): int32 {.cdecl.}

  VkDescriptorSetAllocInfoPtr* = VkDescriptorSetAllocateInfo

proc reqPipe[T](vl: VulkanLib; dev: VkPtr; dst: var T; n: cstring): bool =
  let raw = vl.getDevProc(dev, n)
  if raw == nil: return false
  dst = cast[T](raw)
  true

proc loadVkPipeProcs*(vl: VulkanLib; dev: VkPtr): nil VkPipeProcs =
  if vl == nil or dev == nil or vl.getDevProc == nil: return nil
  let p = VkPipeProcs()
  if not reqPipe(vl, dev, p.createShaderMod, "vkCreateShaderModule"): return nil
  if not reqPipe(vl, dev, p.destroyShaderMod, "vkDestroyShaderModule"): return nil
  if not reqPipe(vl, dev, p.createDescLayout, "vkCreateDescriptorSetLayout"): return nil
  if not reqPipe(vl, dev, p.destroyDescLayout, "vkDestroyDescriptorSetLayout"): return nil
  if not reqPipe(vl, dev, p.createDescPool, "vkCreateDescriptorPool"): return nil
  if not reqPipe(vl, dev, p.destroyDescPool, "vkDestroyDescriptorPool"): return nil
  if not reqPipe(vl, dev, p.allocDescSets, "vkAllocateDescriptorSets"): return nil
  if not reqPipe(vl, dev, p.freeDescSets, "vkFreeDescriptorSets"): return nil
  if not reqPipe(vl, dev, p.updateDescSets, "vkUpdateDescriptorSets"): return nil
  if not reqPipe(vl, dev, p.createPipeLayout, "vkCreatePipelineLayout"): return nil
  if not reqPipe(vl, dev, p.destroyPipeLayout, "vkDestroyPipelineLayout"): return nil
  if not reqPipe(vl, dev, p.createGraphicsPipes, "vkCreateGraphicsPipelines"): return nil
  if not reqPipe(vl, dev, p.destroyPipe, "vkDestroyPipeline"): return nil
  if not reqPipe(vl, dev, p.createSampler, "vkCreateSampler"): return nil
  if not reqPipe(vl, dev, p.destroySampler, "vkDestroySampler"): return nil
  if not reqPipe(vl, dev, p.createImg, "vkCreateImage"): return nil
  if not reqPipe(vl, dev, p.destroyImg, "vkDestroyImage"): return nil
  if not reqPipe(vl, dev, p.getImgMemReq, "vkGetImageMemoryRequirements"): return nil
  if not reqPipe(vl, dev, p.bindImgMem, "vkBindImageMemory"): return nil
  if not reqPipe(vl, dev, p.cmdBindPipe, "vkCmdBindPipeline"): return nil
  if not reqPipe(vl, dev, p.cmdSetViewport, "vkCmdSetViewport"): return nil
  if not reqPipe(vl, dev, p.cmdSetScissor, "vkCmdSetScissor"): return nil
  if not reqPipe(vl, dev, p.cmdBindVertBufs, "vkCmdBindVertexBuffers"): return nil
  if not reqPipe(vl, dev, p.cmdBindDescSets, "vkCmdBindDescriptorSets"): return nil
  if not reqPipe(vl, dev, p.cmdPushConstants, "vkCmdPushConstants"): return nil
  if not reqPipe(vl, dev, p.cmdDraw, "vkCmdDraw"): return nil
  if not reqPipe(vl, dev, p.cmdPipeBarrier, "vkCmdPipelineBarrier"): return nil
  if not reqPipe(vl, dev, p.cmdCopyBufToImg, "vkCmdCopyBufferToImage"): return nil
  if not reqPipe(vl, dev, p.queueWaitIdle, "vkQueueWaitIdle"): return nil
  result = p
