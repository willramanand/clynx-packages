// GENERATED: independent C ABI facts, verification only.
#include <stdint.h>
#include <stddef.h>
#include <webgpu/wgpu.h>
static const uint64_t facts[] = {
    (uint64_t)(sizeof(WGPUAdapter)),
    (uint64_t)(_Alignof(WGPUAdapter)),
    (uint64_t)(sizeof(WGPUAdapterInfo)),
    (uint64_t)(_Alignof(WGPUAdapterInfo)),
    (uint64_t)(offsetof(WGPUAdapterInfo, nextInChain)),
    (uint64_t)(offsetof(WGPUAdapterInfo, vendor)),
    (uint64_t)(offsetof(WGPUAdapterInfo, architecture)),
    (uint64_t)(offsetof(WGPUAdapterInfo, device)),
    (uint64_t)(offsetof(WGPUAdapterInfo, description)),
    (uint64_t)(offsetof(WGPUAdapterInfo, backendType)),
    (uint64_t)(offsetof(WGPUAdapterInfo, adapterType)),
    (uint64_t)(offsetof(WGPUAdapterInfo, vendorID)),
    (uint64_t)(offsetof(WGPUAdapterInfo, deviceID)),
    (uint64_t)(offsetof(WGPUAdapterInfo, subgroupMinSize)),
    (uint64_t)(offsetof(WGPUAdapterInfo, subgroupMaxSize)),
    (uint64_t)(sizeof(WGPUAdapterType)),
    (uint64_t)(_Alignof(WGPUAdapterType)),
    (uint64_t)(sizeof(WGPUBackendType)),
    (uint64_t)(_Alignof(WGPUBackendType)),
    (uint64_t)(sizeof(WGPUBindGroup)),
    (uint64_t)(_Alignof(WGPUBindGroup)),
    (uint64_t)(sizeof(WGPUBindGroupDescriptor)),
    (uint64_t)(_Alignof(WGPUBindGroupDescriptor)),
    (uint64_t)(offsetof(WGPUBindGroupDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUBindGroupDescriptor, label)),
    (uint64_t)(offsetof(WGPUBindGroupDescriptor, layout)),
    (uint64_t)(offsetof(WGPUBindGroupDescriptor, entryCount)),
    (uint64_t)(offsetof(WGPUBindGroupDescriptor, entries)),
    (uint64_t)(sizeof(WGPUBindGroupEntry)),
    (uint64_t)(_Alignof(WGPUBindGroupEntry)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, nextInChain)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, binding)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, buffer)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, offset)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, size)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, sampler)),
    (uint64_t)(offsetof(WGPUBindGroupEntry, textureView)),
    (uint64_t)(sizeof(WGPUBindGroupLayout)),
    (uint64_t)(_Alignof(WGPUBindGroupLayout)),
    (uint64_t)(sizeof(WGPUBindGroupLayoutDescriptor)),
    (uint64_t)(_Alignof(WGPUBindGroupLayoutDescriptor)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutDescriptor, label)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutDescriptor, entryCount)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutDescriptor, entries)),
    (uint64_t)(sizeof(WGPUBindGroupLayoutEntry)),
    (uint64_t)(_Alignof(WGPUBindGroupLayoutEntry)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, nextInChain)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, binding)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, visibility)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, bindingArraySize)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, buffer)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, sampler)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, texture)),
    (uint64_t)(offsetof(WGPUBindGroupLayoutEntry, storageTexture)),
    (uint64_t)(sizeof(WGPUBlendComponent)),
    (uint64_t)(_Alignof(WGPUBlendComponent)),
    (uint64_t)(offsetof(WGPUBlendComponent, operation)),
    (uint64_t)(offsetof(WGPUBlendComponent, srcFactor)),
    (uint64_t)(offsetof(WGPUBlendComponent, dstFactor)),
    (uint64_t)(sizeof(WGPUBlendFactor)),
    (uint64_t)(_Alignof(WGPUBlendFactor)),
    (uint64_t)(sizeof(WGPUBlendOperation)),
    (uint64_t)(_Alignof(WGPUBlendOperation)),
    (uint64_t)(sizeof(WGPUBlendState)),
    (uint64_t)(_Alignof(WGPUBlendState)),
    (uint64_t)(offsetof(WGPUBlendState, color)),
    (uint64_t)(offsetof(WGPUBlendState, alpha)),
    (uint64_t)(sizeof(WGPUBool)),
    (uint64_t)(_Alignof(WGPUBool)),
    (uint64_t)(sizeof(WGPUBuffer)),
    (uint64_t)(_Alignof(WGPUBuffer)),
    (uint64_t)(sizeof(WGPUBufferBindingLayout)),
    (uint64_t)(_Alignof(WGPUBufferBindingLayout)),
    (uint64_t)(offsetof(WGPUBufferBindingLayout, nextInChain)),
    (uint64_t)(offsetof(WGPUBufferBindingLayout, type)),
    (uint64_t)(offsetof(WGPUBufferBindingLayout, hasDynamicOffset)),
    (uint64_t)(offsetof(WGPUBufferBindingLayout, minBindingSize)),
    (uint64_t)(sizeof(WGPUBufferBindingType)),
    (uint64_t)(_Alignof(WGPUBufferBindingType)),
    (uint64_t)(sizeof(WGPUBufferDescriptor)),
    (uint64_t)(_Alignof(WGPUBufferDescriptor)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, label)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, usage)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, size)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, mappedAtCreation)),
    (uint64_t)(sizeof(WGPUBufferMapCallbackInfo)),
    (uint64_t)(_Alignof(WGPUBufferMapCallbackInfo)),
    (uint64_t)(offsetof(WGPUBufferMapCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPUBufferMapCallbackInfo, mode)),
    (uint64_t)(offsetof(WGPUBufferMapCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPUBufferMapCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPUBufferMapCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPUBufferUsage)),
    (uint64_t)(_Alignof(WGPUBufferUsage)),
    (uint64_t)(sizeof(WGPUCallbackMode)),
    (uint64_t)(_Alignof(WGPUCallbackMode)),
    (uint64_t)(sizeof(WGPUChainedStruct)),
    (uint64_t)(_Alignof(WGPUChainedStruct)),
    (uint64_t)(offsetof(WGPUChainedStruct, next)),
    (uint64_t)(offsetof(WGPUChainedStruct, sType)),
    (uint64_t)(sizeof(WGPUColor)),
    (uint64_t)(_Alignof(WGPUColor)),
    (uint64_t)(offsetof(WGPUColor, r)),
    (uint64_t)(offsetof(WGPUColor, g)),
    (uint64_t)(offsetof(WGPUColor, b)),
    (uint64_t)(offsetof(WGPUColor, a)),
    (uint64_t)(sizeof(WGPUColorTargetState)),
    (uint64_t)(_Alignof(WGPUColorTargetState)),
    (uint64_t)(offsetof(WGPUColorTargetState, nextInChain)),
    (uint64_t)(offsetof(WGPUColorTargetState, format)),
    (uint64_t)(offsetof(WGPUColorTargetState, blend)),
    (uint64_t)(offsetof(WGPUColorTargetState, writeMask)),
    (uint64_t)(sizeof(WGPUColorWriteMask)),
    (uint64_t)(_Alignof(WGPUColorWriteMask)),
    (uint64_t)(sizeof(WGPUCommandBuffer)),
    (uint64_t)(_Alignof(WGPUCommandBuffer)),
    (uint64_t)(sizeof(WGPUCommandBufferDescriptor)),
    (uint64_t)(_Alignof(WGPUCommandBufferDescriptor)),
    (uint64_t)(offsetof(WGPUCommandBufferDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUCommandBufferDescriptor, label)),
    (uint64_t)(sizeof(WGPUCommandEncoder)),
    (uint64_t)(_Alignof(WGPUCommandEncoder)),
    (uint64_t)(sizeof(WGPUCommandEncoderDescriptor)),
    (uint64_t)(_Alignof(WGPUCommandEncoderDescriptor)),
    (uint64_t)(offsetof(WGPUCommandEncoderDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUCommandEncoderDescriptor, label)),
    (uint64_t)(sizeof(WGPUCompareFunction)),
    (uint64_t)(_Alignof(WGPUCompareFunction)),
    (uint64_t)(sizeof(WGPUCompositeAlphaMode)),
    (uint64_t)(_Alignof(WGPUCompositeAlphaMode)),
    (uint64_t)(sizeof(WGPUConstantEntry)),
    (uint64_t)(_Alignof(WGPUConstantEntry)),
    (uint64_t)(offsetof(WGPUConstantEntry, nextInChain)),
    (uint64_t)(offsetof(WGPUConstantEntry, key)),
    (uint64_t)(offsetof(WGPUConstantEntry, value)),
    (uint64_t)(sizeof(WGPUCullMode)),
    (uint64_t)(_Alignof(WGPUCullMode)),
    (uint64_t)(sizeof(WGPUDepthStencilState)),
    (uint64_t)(_Alignof(WGPUDepthStencilState)),
    (uint64_t)(offsetof(WGPUDepthStencilState, nextInChain)),
    (uint64_t)(offsetof(WGPUDepthStencilState, format)),
    (uint64_t)(offsetof(WGPUDepthStencilState, depthWriteEnabled)),
    (uint64_t)(offsetof(WGPUDepthStencilState, depthCompare)),
    (uint64_t)(offsetof(WGPUDepthStencilState, stencilFront)),
    (uint64_t)(offsetof(WGPUDepthStencilState, stencilBack)),
    (uint64_t)(offsetof(WGPUDepthStencilState, stencilReadMask)),
    (uint64_t)(offsetof(WGPUDepthStencilState, stencilWriteMask)),
    (uint64_t)(offsetof(WGPUDepthStencilState, depthBias)),
    (uint64_t)(offsetof(WGPUDepthStencilState, depthBiasSlopeScale)),
    (uint64_t)(offsetof(WGPUDepthStencilState, depthBiasClamp)),
    (uint64_t)(sizeof(WGPUDevice)),
    (uint64_t)(_Alignof(WGPUDevice)),
    (uint64_t)(sizeof(WGPUDeviceDescriptor)),
    (uint64_t)(_Alignof(WGPUDeviceDescriptor)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, label)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, requiredFeatureCount)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, requiredFeatures)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, requiredLimits)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, defaultQueue)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, deviceLostCallbackInfo)),
    (uint64_t)(offsetof(WGPUDeviceDescriptor, uncapturedErrorCallbackInfo)),
    (uint64_t)(sizeof(WGPUDeviceLostCallbackInfo)),
    (uint64_t)(_Alignof(WGPUDeviceLostCallbackInfo)),
    (uint64_t)(offsetof(WGPUDeviceLostCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPUDeviceLostCallbackInfo, mode)),
    (uint64_t)(offsetof(WGPUDeviceLostCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPUDeviceLostCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPUDeviceLostCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPUDeviceLostReason)),
    (uint64_t)(_Alignof(WGPUDeviceLostReason)),
    (uint64_t)(sizeof(WGPUErrorFilter)),
    (uint64_t)(_Alignof(WGPUErrorFilter)),
    (uint64_t)(sizeof(WGPUErrorType)),
    (uint64_t)(_Alignof(WGPUErrorType)),
    (uint64_t)(sizeof(WGPUExtent3D)),
    (uint64_t)(_Alignof(WGPUExtent3D)),
    (uint64_t)(offsetof(WGPUExtent3D, width)),
    (uint64_t)(offsetof(WGPUExtent3D, height)),
    (uint64_t)(offsetof(WGPUExtent3D, depthOrArrayLayers)),
    (uint64_t)(sizeof(WGPUFeatureLevel)),
    (uint64_t)(_Alignof(WGPUFeatureLevel)),
    (uint64_t)(sizeof(WGPUFeatureName)),
    (uint64_t)(_Alignof(WGPUFeatureName)),
    (uint64_t)(sizeof(WGPUFlags)),
    (uint64_t)(_Alignof(WGPUFlags)),
    (uint64_t)(sizeof(WGPUFragmentState)),
    (uint64_t)(_Alignof(WGPUFragmentState)),
    (uint64_t)(offsetof(WGPUFragmentState, nextInChain)),
    (uint64_t)(offsetof(WGPUFragmentState, module)),
    (uint64_t)(offsetof(WGPUFragmentState, entryPoint)),
    (uint64_t)(offsetof(WGPUFragmentState, constantCount)),
    (uint64_t)(offsetof(WGPUFragmentState, constants)),
    (uint64_t)(offsetof(WGPUFragmentState, targetCount)),
    (uint64_t)(offsetof(WGPUFragmentState, targets)),
    (uint64_t)(sizeof(WGPUFrontFace)),
    (uint64_t)(_Alignof(WGPUFrontFace)),
    (uint64_t)(sizeof(WGPUFuture)),
    (uint64_t)(_Alignof(WGPUFuture)),
    (uint64_t)(offsetof(WGPUFuture, id)),
    (uint64_t)(sizeof(WGPUIndexFormat)),
    (uint64_t)(_Alignof(WGPUIndexFormat)),
    (uint64_t)(sizeof(WGPUInstance)),
    (uint64_t)(_Alignof(WGPUInstance)),
    (uint64_t)(sizeof(WGPUInstanceDescriptor)),
    (uint64_t)(_Alignof(WGPUInstanceDescriptor)),
    (uint64_t)(offsetof(WGPUInstanceDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUInstanceDescriptor, requiredFeatureCount)),
    (uint64_t)(offsetof(WGPUInstanceDescriptor, requiredFeatures)),
    (uint64_t)(offsetof(WGPUInstanceDescriptor, requiredLimits)),
    (uint64_t)(sizeof(WGPUInstanceFeatureName)),
    (uint64_t)(_Alignof(WGPUInstanceFeatureName)),
    (uint64_t)(sizeof(WGPUInstanceLimits)),
    (uint64_t)(_Alignof(WGPUInstanceLimits)),
    (uint64_t)(offsetof(WGPUInstanceLimits, nextInChain)),
    (uint64_t)(offsetof(WGPUInstanceLimits, timedWaitAnyMaxCount)),
    (uint64_t)(sizeof(WGPULimits)),
    (uint64_t)(_Alignof(WGPULimits)),
    (uint64_t)(offsetof(WGPULimits, nextInChain)),
    (uint64_t)(offsetof(WGPULimits, maxTextureDimension1D)),
    (uint64_t)(offsetof(WGPULimits, maxTextureDimension2D)),
    (uint64_t)(offsetof(WGPULimits, maxTextureDimension3D)),
    (uint64_t)(offsetof(WGPULimits, maxTextureArrayLayers)),
    (uint64_t)(offsetof(WGPULimits, maxBindGroups)),
    (uint64_t)(offsetof(WGPULimits, maxBindGroupsPlusVertexBuffers)),
    (uint64_t)(offsetof(WGPULimits, maxBindingsPerBindGroup)),
    (uint64_t)(offsetof(WGPULimits, maxDynamicUniformBuffersPerPipelineLayout)),
    (uint64_t)(offsetof(WGPULimits, maxDynamicStorageBuffersPerPipelineLayout)),
    (uint64_t)(offsetof(WGPULimits, maxSampledTexturesPerShaderStage)),
    (uint64_t)(offsetof(WGPULimits, maxSamplersPerShaderStage)),
    (uint64_t)(offsetof(WGPULimits, maxStorageBuffersPerShaderStage)),
    (uint64_t)(offsetof(WGPULimits, maxStorageTexturesPerShaderStage)),
    (uint64_t)(offsetof(WGPULimits, maxUniformBuffersPerShaderStage)),
    (uint64_t)(offsetof(WGPULimits, maxUniformBufferBindingSize)),
    (uint64_t)(offsetof(WGPULimits, maxStorageBufferBindingSize)),
    (uint64_t)(offsetof(WGPULimits, minUniformBufferOffsetAlignment)),
    (uint64_t)(offsetof(WGPULimits, minStorageBufferOffsetAlignment)),
    (uint64_t)(offsetof(WGPULimits, maxVertexBuffers)),
    (uint64_t)(offsetof(WGPULimits, maxBufferSize)),
    (uint64_t)(offsetof(WGPULimits, maxVertexAttributes)),
    (uint64_t)(offsetof(WGPULimits, maxVertexBufferArrayStride)),
    (uint64_t)(offsetof(WGPULimits, maxInterStageShaderVariables)),
    (uint64_t)(offsetof(WGPULimits, maxColorAttachments)),
    (uint64_t)(offsetof(WGPULimits, maxColorAttachmentBytesPerSample)),
    (uint64_t)(offsetof(WGPULimits, maxComputeWorkgroupStorageSize)),
    (uint64_t)(offsetof(WGPULimits, maxComputeInvocationsPerWorkgroup)),
    (uint64_t)(offsetof(WGPULimits, maxComputeWorkgroupSizeX)),
    (uint64_t)(offsetof(WGPULimits, maxComputeWorkgroupSizeY)),
    (uint64_t)(offsetof(WGPULimits, maxComputeWorkgroupSizeZ)),
    (uint64_t)(offsetof(WGPULimits, maxComputeWorkgroupsPerDimension)),
    (uint64_t)(offsetof(WGPULimits, maxImmediateSize)),
    (uint64_t)(sizeof(WGPULoadOp)),
    (uint64_t)(_Alignof(WGPULoadOp)),
    (uint64_t)(sizeof(WGPUMapAsyncStatus)),
    (uint64_t)(_Alignof(WGPUMapAsyncStatus)),
    (uint64_t)(sizeof(WGPUMapMode)),
    (uint64_t)(_Alignof(WGPUMapMode)),
    (uint64_t)(sizeof(WGPUMultisampleState)),
    (uint64_t)(_Alignof(WGPUMultisampleState)),
    (uint64_t)(offsetof(WGPUMultisampleState, nextInChain)),
    (uint64_t)(offsetof(WGPUMultisampleState, count)),
    (uint64_t)(offsetof(WGPUMultisampleState, mask)),
    (uint64_t)(offsetof(WGPUMultisampleState, alphaToCoverageEnabled)),
    (uint64_t)(sizeof(WGPUNativeLimits)),
    (uint64_t)(_Alignof(WGPUNativeLimits)),
    (uint64_t)(offsetof(WGPUNativeLimits, chain)),
    (uint64_t)(offsetof(WGPUNativeLimits, maxNonSamplerBindings)),
    (uint64_t)(offsetof(WGPUNativeLimits, maxBindingArrayElementsPerShaderStage)),
    (uint64_t)(offsetof(WGPUNativeLimits, maxBindingArraySamplerElementsPerShaderStage)),
    (uint64_t)(offsetof(WGPUNativeLimits, maxMultiviewViewCount)),
    (uint64_t)(sizeof(WGPUNativeSType)),
    (uint64_t)(_Alignof(WGPUNativeSType)),
    (uint64_t)(sizeof(WGPUNativeSurfaceGetCurrentTextureStatus)),
    (uint64_t)(_Alignof(WGPUNativeSurfaceGetCurrentTextureStatus)),
    (uint64_t)(sizeof(WGPUOptionalBool)),
    (uint64_t)(_Alignof(WGPUOptionalBool)),
    (uint64_t)(sizeof(WGPUOrigin3D)),
    (uint64_t)(_Alignof(WGPUOrigin3D)),
    (uint64_t)(offsetof(WGPUOrigin3D, x)),
    (uint64_t)(offsetof(WGPUOrigin3D, y)),
    (uint64_t)(offsetof(WGPUOrigin3D, z)),
    (uint64_t)(sizeof(WGPUPassTimestampWrites)),
    (uint64_t)(_Alignof(WGPUPassTimestampWrites)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, nextInChain)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, querySet)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, beginningOfPassWriteIndex)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, endOfPassWriteIndex)),
    (uint64_t)(sizeof(WGPUPipelineLayout)),
    (uint64_t)(_Alignof(WGPUPipelineLayout)),
    (uint64_t)(sizeof(WGPUPipelineLayoutDescriptor)),
    (uint64_t)(_Alignof(WGPUPipelineLayoutDescriptor)),
    (uint64_t)(offsetof(WGPUPipelineLayoutDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUPipelineLayoutDescriptor, label)),
    (uint64_t)(offsetof(WGPUPipelineLayoutDescriptor, bindGroupLayoutCount)),
    (uint64_t)(offsetof(WGPUPipelineLayoutDescriptor, bindGroupLayouts)),
    (uint64_t)(offsetof(WGPUPipelineLayoutDescriptor, immediateSize)),
    (uint64_t)(sizeof(WGPUPopErrorScopeCallbackInfo)),
    (uint64_t)(_Alignof(WGPUPopErrorScopeCallbackInfo)),
    (uint64_t)(offsetof(WGPUPopErrorScopeCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPUPopErrorScopeCallbackInfo, mode)),
    (uint64_t)(offsetof(WGPUPopErrorScopeCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPUPopErrorScopeCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPUPopErrorScopeCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPUPopErrorScopeStatus)),
    (uint64_t)(_Alignof(WGPUPopErrorScopeStatus)),
    (uint64_t)(sizeof(WGPUPowerPreference)),
    (uint64_t)(_Alignof(WGPUPowerPreference)),
    (uint64_t)(sizeof(WGPUPresentMode)),
    (uint64_t)(_Alignof(WGPUPresentMode)),
    (uint64_t)(sizeof(WGPUPrimitiveState)),
    (uint64_t)(_Alignof(WGPUPrimitiveState)),
    (uint64_t)(offsetof(WGPUPrimitiveState, nextInChain)),
    (uint64_t)(offsetof(WGPUPrimitiveState, topology)),
    (uint64_t)(offsetof(WGPUPrimitiveState, stripIndexFormat)),
    (uint64_t)(offsetof(WGPUPrimitiveState, frontFace)),
    (uint64_t)(offsetof(WGPUPrimitiveState, cullMode)),
    (uint64_t)(offsetof(WGPUPrimitiveState, unclippedDepth)),
    (uint64_t)(sizeof(WGPUPrimitiveTopology)),
    (uint64_t)(_Alignof(WGPUPrimitiveTopology)),
    (uint64_t)(sizeof(WGPUQuerySet)),
    (uint64_t)(_Alignof(WGPUQuerySet)),
    (uint64_t)(sizeof(WGPUQueue)),
    (uint64_t)(_Alignof(WGPUQueue)),
    (uint64_t)(sizeof(WGPUQueueDescriptor)),
    (uint64_t)(_Alignof(WGPUQueueDescriptor)),
    (uint64_t)(offsetof(WGPUQueueDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUQueueDescriptor, label)),
    (uint64_t)(sizeof(WGPURenderPassColorAttachment)),
    (uint64_t)(_Alignof(WGPURenderPassColorAttachment)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, nextInChain)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, view)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, depthSlice)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, resolveTarget)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, loadOp)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, storeOp)),
    (uint64_t)(offsetof(WGPURenderPassColorAttachment, clearValue)),
    (uint64_t)(sizeof(WGPURenderPassDepthStencilAttachment)),
    (uint64_t)(_Alignof(WGPURenderPassDepthStencilAttachment)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, nextInChain)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, view)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, depthLoadOp)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, depthStoreOp)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, depthClearValue)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, depthReadOnly)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, stencilLoadOp)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, stencilStoreOp)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, stencilClearValue)),
    (uint64_t)(offsetof(WGPURenderPassDepthStencilAttachment, stencilReadOnly)),
    (uint64_t)(sizeof(WGPURenderPassDescriptor)),
    (uint64_t)(_Alignof(WGPURenderPassDescriptor)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, label)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, colorAttachmentCount)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, colorAttachments)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, depthStencilAttachment)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, occlusionQuerySet)),
    (uint64_t)(offsetof(WGPURenderPassDescriptor, timestampWrites)),
    (uint64_t)(sizeof(WGPURenderPassEncoder)),
    (uint64_t)(_Alignof(WGPURenderPassEncoder)),
    (uint64_t)(sizeof(WGPURenderPipeline)),
    (uint64_t)(_Alignof(WGPURenderPipeline)),
    (uint64_t)(sizeof(WGPURenderPipelineDescriptor)),
    (uint64_t)(_Alignof(WGPURenderPipelineDescriptor)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, label)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, layout)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, vertex)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, primitive)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, depthStencil)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, multisample)),
    (uint64_t)(offsetof(WGPURenderPipelineDescriptor, fragment)),
    (uint64_t)(sizeof(WGPURequestAdapterCallbackInfo)),
    (uint64_t)(_Alignof(WGPURequestAdapterCallbackInfo)),
    (uint64_t)(offsetof(WGPURequestAdapterCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPURequestAdapterCallbackInfo, mode)),
    (uint64_t)(offsetof(WGPURequestAdapterCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPURequestAdapterCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPURequestAdapterCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPURequestAdapterOptions)),
    (uint64_t)(_Alignof(WGPURequestAdapterOptions)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, nextInChain)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, featureLevel)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, powerPreference)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, forceFallbackAdapter)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, backendType)),
    (uint64_t)(offsetof(WGPURequestAdapterOptions, compatibleSurface)),
    (uint64_t)(sizeof(WGPURequestAdapterStatus)),
    (uint64_t)(_Alignof(WGPURequestAdapterStatus)),
    (uint64_t)(sizeof(WGPURequestDeviceCallbackInfo)),
    (uint64_t)(_Alignof(WGPURequestDeviceCallbackInfo)),
    (uint64_t)(offsetof(WGPURequestDeviceCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPURequestDeviceCallbackInfo, mode)),
    (uint64_t)(offsetof(WGPURequestDeviceCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPURequestDeviceCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPURequestDeviceCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPURequestDeviceStatus)),
    (uint64_t)(_Alignof(WGPURequestDeviceStatus)),
    (uint64_t)(sizeof(WGPUSType)),
    (uint64_t)(_Alignof(WGPUSType)),
    (uint64_t)(sizeof(WGPUSampler)),
    (uint64_t)(_Alignof(WGPUSampler)),
    (uint64_t)(sizeof(WGPUSamplerBindingLayout)),
    (uint64_t)(_Alignof(WGPUSamplerBindingLayout)),
    (uint64_t)(offsetof(WGPUSamplerBindingLayout, nextInChain)),
    (uint64_t)(offsetof(WGPUSamplerBindingLayout, type)),
    (uint64_t)(sizeof(WGPUSamplerBindingType)),
    (uint64_t)(_Alignof(WGPUSamplerBindingType)),
    (uint64_t)(sizeof(WGPUShaderModule)),
    (uint64_t)(_Alignof(WGPUShaderModule)),
    (uint64_t)(sizeof(WGPUShaderModuleDescriptor)),
    (uint64_t)(_Alignof(WGPUShaderModuleDescriptor)),
    (uint64_t)(offsetof(WGPUShaderModuleDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUShaderModuleDescriptor, label)),
    (uint64_t)(sizeof(WGPUShaderSourceWGSL)),
    (uint64_t)(_Alignof(WGPUShaderSourceWGSL)),
    (uint64_t)(offsetof(WGPUShaderSourceWGSL, chain)),
    (uint64_t)(offsetof(WGPUShaderSourceWGSL, code)),
    (uint64_t)(sizeof(WGPUShaderStage)),
    (uint64_t)(_Alignof(WGPUShaderStage)),
    (uint64_t)(sizeof(WGPUStatus)),
    (uint64_t)(_Alignof(WGPUStatus)),
    (uint64_t)(sizeof(WGPUStencilFaceState)),
    (uint64_t)(_Alignof(WGPUStencilFaceState)),
    (uint64_t)(offsetof(WGPUStencilFaceState, compare)),
    (uint64_t)(offsetof(WGPUStencilFaceState, failOp)),
    (uint64_t)(offsetof(WGPUStencilFaceState, depthFailOp)),
    (uint64_t)(offsetof(WGPUStencilFaceState, passOp)),
    (uint64_t)(sizeof(WGPUStencilOperation)),
    (uint64_t)(_Alignof(WGPUStencilOperation)),
    (uint64_t)(sizeof(WGPUStorageTextureAccess)),
    (uint64_t)(_Alignof(WGPUStorageTextureAccess)),
    (uint64_t)(sizeof(WGPUStorageTextureBindingLayout)),
    (uint64_t)(_Alignof(WGPUStorageTextureBindingLayout)),
    (uint64_t)(offsetof(WGPUStorageTextureBindingLayout, nextInChain)),
    (uint64_t)(offsetof(WGPUStorageTextureBindingLayout, access)),
    (uint64_t)(offsetof(WGPUStorageTextureBindingLayout, format)),
    (uint64_t)(offsetof(WGPUStorageTextureBindingLayout, viewDimension)),
    (uint64_t)(sizeof(WGPUStoreOp)),
    (uint64_t)(_Alignof(WGPUStoreOp)),
    (uint64_t)(sizeof(WGPUStringView)),
    (uint64_t)(_Alignof(WGPUStringView)),
    (uint64_t)(offsetof(WGPUStringView, data)),
    (uint64_t)(offsetof(WGPUStringView, length)),
    (uint64_t)(sizeof(WGPUSubmissionIndex)),
    (uint64_t)(_Alignof(WGPUSubmissionIndex)),
    (uint64_t)(sizeof(WGPUSurface)),
    (uint64_t)(_Alignof(WGPUSurface)),
    (uint64_t)(sizeof(WGPUSurfaceCapabilities)),
    (uint64_t)(_Alignof(WGPUSurfaceCapabilities)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, nextInChain)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, usages)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, formatCount)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, formats)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, presentModeCount)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, presentModes)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, alphaModeCount)),
    (uint64_t)(offsetof(WGPUSurfaceCapabilities, alphaModes)),
    (uint64_t)(sizeof(WGPUSurfaceConfiguration)),
    (uint64_t)(_Alignof(WGPUSurfaceConfiguration)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, nextInChain)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, device)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, format)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, usage)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, width)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, height)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, viewFormatCount)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, viewFormats)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, alphaMode)),
    (uint64_t)(offsetof(WGPUSurfaceConfiguration, presentMode)),
    (uint64_t)(sizeof(WGPUSurfaceDescriptor)),
    (uint64_t)(_Alignof(WGPUSurfaceDescriptor)),
    (uint64_t)(offsetof(WGPUSurfaceDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUSurfaceDescriptor, label)),
    (uint64_t)(sizeof(WGPUSurfaceGetCurrentTextureStatus)),
    (uint64_t)(_Alignof(WGPUSurfaceGetCurrentTextureStatus)),
    (uint64_t)(sizeof(WGPUSurfaceSourceWindowsHWND)),
    (uint64_t)(_Alignof(WGPUSurfaceSourceWindowsHWND)),
    (uint64_t)(offsetof(WGPUSurfaceSourceWindowsHWND, chain)),
    (uint64_t)(offsetof(WGPUSurfaceSourceWindowsHWND, hinstance)),
    (uint64_t)(offsetof(WGPUSurfaceSourceWindowsHWND, hwnd)),
    (uint64_t)(sizeof(WGPUSurfaceTexture)),
    (uint64_t)(_Alignof(WGPUSurfaceTexture)),
    (uint64_t)(offsetof(WGPUSurfaceTexture, nextInChain)),
    (uint64_t)(offsetof(WGPUSurfaceTexture, texture)),
    (uint64_t)(offsetof(WGPUSurfaceTexture, status)),
    (uint64_t)(sizeof(WGPUTexelCopyBufferInfo)),
    (uint64_t)(_Alignof(WGPUTexelCopyBufferInfo)),
    (uint64_t)(offsetof(WGPUTexelCopyBufferInfo, layout)),
    (uint64_t)(offsetof(WGPUTexelCopyBufferInfo, buffer)),
    (uint64_t)(sizeof(WGPUTexelCopyBufferLayout)),
    (uint64_t)(_Alignof(WGPUTexelCopyBufferLayout)),
    (uint64_t)(offsetof(WGPUTexelCopyBufferLayout, offset)),
    (uint64_t)(offsetof(WGPUTexelCopyBufferLayout, bytesPerRow)),
    (uint64_t)(offsetof(WGPUTexelCopyBufferLayout, rowsPerImage)),
    (uint64_t)(sizeof(WGPUTexelCopyTextureInfo)),
    (uint64_t)(_Alignof(WGPUTexelCopyTextureInfo)),
    (uint64_t)(offsetof(WGPUTexelCopyTextureInfo, texture)),
    (uint64_t)(offsetof(WGPUTexelCopyTextureInfo, mipLevel)),
    (uint64_t)(offsetof(WGPUTexelCopyTextureInfo, origin)),
    (uint64_t)(offsetof(WGPUTexelCopyTextureInfo, aspect)),
    (uint64_t)(sizeof(WGPUTexture)),
    (uint64_t)(_Alignof(WGPUTexture)),
    (uint64_t)(sizeof(WGPUTextureAspect)),
    (uint64_t)(_Alignof(WGPUTextureAspect)),
    (uint64_t)(sizeof(WGPUTextureBindingLayout)),
    (uint64_t)(_Alignof(WGPUTextureBindingLayout)),
    (uint64_t)(offsetof(WGPUTextureBindingLayout, nextInChain)),
    (uint64_t)(offsetof(WGPUTextureBindingLayout, sampleType)),
    (uint64_t)(offsetof(WGPUTextureBindingLayout, viewDimension)),
    (uint64_t)(offsetof(WGPUTextureBindingLayout, multisampled)),
    (uint64_t)(sizeof(WGPUTextureDescriptor)),
    (uint64_t)(_Alignof(WGPUTextureDescriptor)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, label)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, usage)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, dimension)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, size)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, format)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, mipLevelCount)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, sampleCount)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, viewFormatCount)),
    (uint64_t)(offsetof(WGPUTextureDescriptor, viewFormats)),
    (uint64_t)(sizeof(WGPUTextureDimension)),
    (uint64_t)(_Alignof(WGPUTextureDimension)),
    (uint64_t)(sizeof(WGPUTextureFormat)),
    (uint64_t)(_Alignof(WGPUTextureFormat)),
    (uint64_t)(sizeof(WGPUTextureSampleType)),
    (uint64_t)(_Alignof(WGPUTextureSampleType)),
    (uint64_t)(sizeof(WGPUTextureUsage)),
    (uint64_t)(_Alignof(WGPUTextureUsage)),
    (uint64_t)(sizeof(WGPUTextureView)),
    (uint64_t)(_Alignof(WGPUTextureView)),
    (uint64_t)(sizeof(WGPUTextureViewDescriptor)),
    (uint64_t)(_Alignof(WGPUTextureViewDescriptor)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, label)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, format)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, dimension)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, baseMipLevel)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, mipLevelCount)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, baseArrayLayer)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, arrayLayerCount)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, aspect)),
    (uint64_t)(offsetof(WGPUTextureViewDescriptor, usage)),
    (uint64_t)(sizeof(WGPUTextureViewDimension)),
    (uint64_t)(_Alignof(WGPUTextureViewDimension)),
    (uint64_t)(sizeof(WGPUUncapturedErrorCallbackInfo)),
    (uint64_t)(_Alignof(WGPUUncapturedErrorCallbackInfo)),
    (uint64_t)(offsetof(WGPUUncapturedErrorCallbackInfo, nextInChain)),
    (uint64_t)(offsetof(WGPUUncapturedErrorCallbackInfo, callback)),
    (uint64_t)(offsetof(WGPUUncapturedErrorCallbackInfo, userdata1)),
    (uint64_t)(offsetof(WGPUUncapturedErrorCallbackInfo, userdata2)),
    (uint64_t)(sizeof(WGPUVertexAttribute)),
    (uint64_t)(_Alignof(WGPUVertexAttribute)),
    (uint64_t)(offsetof(WGPUVertexAttribute, nextInChain)),
    (uint64_t)(offsetof(WGPUVertexAttribute, format)),
    (uint64_t)(offsetof(WGPUVertexAttribute, offset)),
    (uint64_t)(offsetof(WGPUVertexAttribute, shaderLocation)),
    (uint64_t)(sizeof(WGPUVertexBufferLayout)),
    (uint64_t)(_Alignof(WGPUVertexBufferLayout)),
    (uint64_t)(offsetof(WGPUVertexBufferLayout, nextInChain)),
    (uint64_t)(offsetof(WGPUVertexBufferLayout, stepMode)),
    (uint64_t)(offsetof(WGPUVertexBufferLayout, arrayStride)),
    (uint64_t)(offsetof(WGPUVertexBufferLayout, attributeCount)),
    (uint64_t)(offsetof(WGPUVertexBufferLayout, attributes)),
    (uint64_t)(sizeof(WGPUVertexFormat)),
    (uint64_t)(_Alignof(WGPUVertexFormat)),
    (uint64_t)(sizeof(WGPUVertexState)),
    (uint64_t)(_Alignof(WGPUVertexState)),
    (uint64_t)(offsetof(WGPUVertexState, nextInChain)),
    (uint64_t)(offsetof(WGPUVertexState, module)),
    (uint64_t)(offsetof(WGPUVertexState, entryPoint)),
    (uint64_t)(offsetof(WGPUVertexState, constantCount)),
    (uint64_t)(offsetof(WGPUVertexState, constants)),
    (uint64_t)(offsetof(WGPUVertexState, bufferCount)),
    (uint64_t)(offsetof(WGPUVertexState, buffers)),
    (uint64_t)(sizeof(WGPUVertexStepMode)),
    (uint64_t)(_Alignof(WGPUVertexStepMode)),
    (uint64_t)(WGPUAdapterType_DiscreteGPU),
    (uint64_t)(WGPUAdapterType_IntegratedGPU),
    (uint64_t)(WGPUAdapterType_CPU),
    (uint64_t)(WGPUAdapterType_Unknown),
    (uint64_t)(WGPUAdapterType_Force32),
    (uint64_t)(WGPUBackendType_Undefined),
    (uint64_t)(WGPUBackendType_Null),
    (uint64_t)(WGPUBackendType_WebGPU),
    (uint64_t)(WGPUBackendType_D3D11),
    (uint64_t)(WGPUBackendType_D3D12),
    (uint64_t)(WGPUBackendType_Metal),
    (uint64_t)(WGPUBackendType_Vulkan),
    (uint64_t)(WGPUBackendType_OpenGL),
    (uint64_t)(WGPUBackendType_OpenGLES),
    (uint64_t)(WGPUBackendType_Force32),
    (uint64_t)(WGPUBlendFactor_Undefined),
    (uint64_t)(WGPUBlendFactor_Zero),
    (uint64_t)(WGPUBlendFactor_One),
    (uint64_t)(WGPUBlendFactor_Src),
    (uint64_t)(WGPUBlendFactor_OneMinusSrc),
    (uint64_t)(WGPUBlendFactor_SrcAlpha),
    (uint64_t)(WGPUBlendFactor_OneMinusSrcAlpha),
    (uint64_t)(WGPUBlendFactor_Dst),
    (uint64_t)(WGPUBlendFactor_OneMinusDst),
    (uint64_t)(WGPUBlendFactor_DstAlpha),
    (uint64_t)(WGPUBlendFactor_OneMinusDstAlpha),
    (uint64_t)(WGPUBlendFactor_SrcAlphaSaturated),
    (uint64_t)(WGPUBlendFactor_Constant),
    (uint64_t)(WGPUBlendFactor_OneMinusConstant),
    (uint64_t)(WGPUBlendFactor_Src1),
    (uint64_t)(WGPUBlendFactor_OneMinusSrc1),
    (uint64_t)(WGPUBlendFactor_Src1Alpha),
    (uint64_t)(WGPUBlendFactor_OneMinusSrc1Alpha),
    (uint64_t)(WGPUBlendFactor_Force32),
    (uint64_t)(WGPUBlendOperation_Undefined),
    (uint64_t)(WGPUBlendOperation_Add),
    (uint64_t)(WGPUBlendOperation_Subtract),
    (uint64_t)(WGPUBlendOperation_ReverseSubtract),
    (uint64_t)(WGPUBlendOperation_Min),
    (uint64_t)(WGPUBlendOperation_Max),
    (uint64_t)(WGPUBlendOperation_Force32),
    (uint64_t)(WGPUBufferBindingType_BindingNotUsed),
    (uint64_t)(WGPUBufferBindingType_Undefined),
    (uint64_t)(WGPUBufferBindingType_Uniform),
    (uint64_t)(WGPUBufferBindingType_Storage),
    (uint64_t)(WGPUBufferBindingType_ReadOnlyStorage),
    (uint64_t)(WGPUBufferBindingType_Force32),
    (uint64_t)(WGPUCallbackMode_WaitAnyOnly),
    (uint64_t)(WGPUCallbackMode_AllowProcessEvents),
    (uint64_t)(WGPUCallbackMode_AllowSpontaneous),
    (uint64_t)(WGPUCallbackMode_Force32),
    (uint64_t)(WGPUCompareFunction_Undefined),
    (uint64_t)(WGPUCompareFunction_Never),
    (uint64_t)(WGPUCompareFunction_Less),
    (uint64_t)(WGPUCompareFunction_Equal),
    (uint64_t)(WGPUCompareFunction_LessEqual),
    (uint64_t)(WGPUCompareFunction_Greater),
    (uint64_t)(WGPUCompareFunction_NotEqual),
    (uint64_t)(WGPUCompareFunction_GreaterEqual),
    (uint64_t)(WGPUCompareFunction_Always),
    (uint64_t)(WGPUCompareFunction_Force32),
    (uint64_t)(WGPUCompositeAlphaMode_Auto),
    (uint64_t)(WGPUCompositeAlphaMode_Opaque),
    (uint64_t)(WGPUCompositeAlphaMode_Premultiplied),
    (uint64_t)(WGPUCompositeAlphaMode_Unpremultiplied),
    (uint64_t)(WGPUCompositeAlphaMode_Inherit),
    (uint64_t)(WGPUCompositeAlphaMode_Force32),
    (uint64_t)(WGPUCullMode_Undefined),
    (uint64_t)(WGPUCullMode_None),
    (uint64_t)(WGPUCullMode_Front),
    (uint64_t)(WGPUCullMode_Back),
    (uint64_t)(WGPUCullMode_Force32),
    (uint64_t)(WGPUDeviceLostReason_Unknown),
    (uint64_t)(WGPUDeviceLostReason_Destroyed),
    (uint64_t)(WGPUDeviceLostReason_CallbackCancelled),
    (uint64_t)(WGPUDeviceLostReason_FailedCreation),
    (uint64_t)(WGPUDeviceLostReason_Force32),
    (uint64_t)(WGPUErrorFilter_Validation),
    (uint64_t)(WGPUErrorFilter_OutOfMemory),
    (uint64_t)(WGPUErrorFilter_Internal),
    (uint64_t)(WGPUErrorFilter_Force32),
    (uint64_t)(WGPUErrorType_NoError),
    (uint64_t)(WGPUErrorType_Validation),
    (uint64_t)(WGPUErrorType_OutOfMemory),
    (uint64_t)(WGPUErrorType_Internal),
    (uint64_t)(WGPUErrorType_Unknown),
    (uint64_t)(WGPUErrorType_Force32),
    (uint64_t)(WGPUFeatureLevel_Undefined),
    (uint64_t)(WGPUFeatureLevel_Compatibility),
    (uint64_t)(WGPUFeatureLevel_Core),
    (uint64_t)(WGPUFeatureLevel_Force32),
    (uint64_t)(WGPUFeatureName_CoreFeaturesAndLimits),
    (uint64_t)(WGPUFeatureName_DepthClipControl),
    (uint64_t)(WGPUFeatureName_Depth32FloatStencil8),
    (uint64_t)(WGPUFeatureName_TextureCompressionBC),
    (uint64_t)(WGPUFeatureName_TextureCompressionBCSliced3D),
    (uint64_t)(WGPUFeatureName_TextureCompressionETC2),
    (uint64_t)(WGPUFeatureName_TextureCompressionASTC),
    (uint64_t)(WGPUFeatureName_TextureCompressionASTCSliced3D),
    (uint64_t)(WGPUFeatureName_TimestampQuery),
    (uint64_t)(WGPUFeatureName_IndirectFirstInstance),
    (uint64_t)(WGPUFeatureName_ShaderF16),
    (uint64_t)(WGPUFeatureName_RG11B10UfloatRenderable),
    (uint64_t)(WGPUFeatureName_BGRA8UnormStorage),
    (uint64_t)(WGPUFeatureName_Float32Filterable),
    (uint64_t)(WGPUFeatureName_Float32Blendable),
    (uint64_t)(WGPUFeatureName_ClipDistances),
    (uint64_t)(WGPUFeatureName_DualSourceBlending),
    (uint64_t)(WGPUFeatureName_Subgroups),
    (uint64_t)(WGPUFeatureName_TextureFormatsTier1),
    (uint64_t)(WGPUFeatureName_TextureFormatsTier2),
    (uint64_t)(WGPUFeatureName_PrimitiveIndex),
    (uint64_t)(WGPUFeatureName_TextureComponentSwizzle),
    (uint64_t)(WGPUFeatureName_Force32),
    (uint64_t)(WGPUFrontFace_Undefined),
    (uint64_t)(WGPUFrontFace_CCW),
    (uint64_t)(WGPUFrontFace_CW),
    (uint64_t)(WGPUFrontFace_Force32),
    (uint64_t)(WGPUIndexFormat_Undefined),
    (uint64_t)(WGPUIndexFormat_Uint16),
    (uint64_t)(WGPUIndexFormat_Uint32),
    (uint64_t)(WGPUIndexFormat_Force32),
    (uint64_t)(WGPUInstanceFeatureName_TimedWaitAny),
    (uint64_t)(WGPUInstanceFeatureName_ShaderSourceSPIRV),
    (uint64_t)(WGPUInstanceFeatureName_MultipleDevicesPerAdapter),
    (uint64_t)(WGPUInstanceFeatureName_Force32),
    (uint64_t)(WGPULoadOp_Undefined),
    (uint64_t)(WGPULoadOp_Load),
    (uint64_t)(WGPULoadOp_Clear),
    (uint64_t)(WGPULoadOp_Force32),
    (uint64_t)(WGPUMapAsyncStatus_Success),
    (uint64_t)(WGPUMapAsyncStatus_CallbackCancelled),
    (uint64_t)(WGPUMapAsyncStatus_Error),
    (uint64_t)(WGPUMapAsyncStatus_Aborted),
    (uint64_t)(WGPUMapAsyncStatus_Force32),
    (uint64_t)(WGPUSType_DeviceExtras),
    (uint64_t)(WGPUSType_NativeLimits),
    (uint64_t)(WGPUSType_ShaderSourceGLSL),
    (uint64_t)(WGPUSType_InstanceExtras),
    (uint64_t)(WGPUSType_BindGroupEntryExtras),
    (uint64_t)(WGPUSType_BindGroupLayoutEntryExtras),
    (uint64_t)(WGPUSType_QuerySetDescriptorExtras),
    (uint64_t)(WGPUSType_SurfaceConfigurationExtras),
    (uint64_t)(WGPUSType_SurfaceSourceSwapChainPanel),
    (uint64_t)(WGPUSType_PrimitiveStateExtras),
    (uint64_t)(WGPUSType_SamplerDescriptorExtras),
    (uint64_t)(WGPUNativeSType_Force32),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Occluded),
    (uint64_t)(WGPUNativeSurfaceGetCurrentTextureStatus_Force32),
    (uint64_t)(WGPUOptionalBool_False),
    (uint64_t)(WGPUOptionalBool_True),
    (uint64_t)(WGPUOptionalBool_Undefined),
    (uint64_t)(WGPUOptionalBool_Force32),
    (uint64_t)(WGPUPopErrorScopeStatus_Success),
    (uint64_t)(WGPUPopErrorScopeStatus_CallbackCancelled),
    (uint64_t)(WGPUPopErrorScopeStatus_Error),
    (uint64_t)(WGPUPopErrorScopeStatus_Force32),
    (uint64_t)(WGPUPowerPreference_Undefined),
    (uint64_t)(WGPUPowerPreference_LowPower),
    (uint64_t)(WGPUPowerPreference_HighPerformance),
    (uint64_t)(WGPUPowerPreference_Force32),
    (uint64_t)(WGPUPresentMode_Undefined),
    (uint64_t)(WGPUPresentMode_Fifo),
    (uint64_t)(WGPUPresentMode_FifoRelaxed),
    (uint64_t)(WGPUPresentMode_Immediate),
    (uint64_t)(WGPUPresentMode_Mailbox),
    (uint64_t)(WGPUPresentMode_Force32),
    (uint64_t)(WGPUPrimitiveTopology_Undefined),
    (uint64_t)(WGPUPrimitiveTopology_PointList),
    (uint64_t)(WGPUPrimitiveTopology_LineList),
    (uint64_t)(WGPUPrimitiveTopology_LineStrip),
    (uint64_t)(WGPUPrimitiveTopology_TriangleList),
    (uint64_t)(WGPUPrimitiveTopology_TriangleStrip),
    (uint64_t)(WGPUPrimitiveTopology_Force32),
    (uint64_t)(WGPURequestAdapterStatus_Success),
    (uint64_t)(WGPURequestAdapterStatus_CallbackCancelled),
    (uint64_t)(WGPURequestAdapterStatus_Unavailable),
    (uint64_t)(WGPURequestAdapterStatus_Error),
    (uint64_t)(WGPURequestAdapterStatus_Force32),
    (uint64_t)(WGPURequestDeviceStatus_Success),
    (uint64_t)(WGPURequestDeviceStatus_CallbackCancelled),
    (uint64_t)(WGPURequestDeviceStatus_Error),
    (uint64_t)(WGPURequestDeviceStatus_Force32),
    (uint64_t)(WGPUSType_ShaderSourceSPIRV),
    (uint64_t)(WGPUSType_ShaderSourceWGSL),
    (uint64_t)(WGPUSType_RenderPassMaxDrawCount),
    (uint64_t)(WGPUSType_SurfaceSourceMetalLayer),
    (uint64_t)(WGPUSType_SurfaceSourceWindowsHWND),
    (uint64_t)(WGPUSType_SurfaceSourceXlibWindow),
    (uint64_t)(WGPUSType_SurfaceSourceWaylandSurface),
    (uint64_t)(WGPUSType_SurfaceSourceAndroidNativeWindow),
    (uint64_t)(WGPUSType_SurfaceSourceXCBWindow),
    (uint64_t)(WGPUSType_SurfaceColorManagement),
    (uint64_t)(WGPUSType_RequestAdapterWebXROptions),
    (uint64_t)(WGPUSType_TextureComponentSwizzleDescriptor),
    (uint64_t)(WGPUSType_ExternalTextureBindingLayout),
    (uint64_t)(WGPUSType_ExternalTextureBindingEntry),
    (uint64_t)(WGPUSType_CompatibilityModeLimits),
    (uint64_t)(WGPUSType_TextureBindingViewDimension),
    (uint64_t)(WGPUSType_Force32),
    (uint64_t)(WGPUSamplerBindingType_BindingNotUsed),
    (uint64_t)(WGPUSamplerBindingType_Undefined),
    (uint64_t)(WGPUSamplerBindingType_Filtering),
    (uint64_t)(WGPUSamplerBindingType_NonFiltering),
    (uint64_t)(WGPUSamplerBindingType_Comparison),
    (uint64_t)(WGPUSamplerBindingType_Force32),
    (uint64_t)(WGPUStatus_Success),
    (uint64_t)(WGPUStatus_Error),
    (uint64_t)(WGPUStatus_Force32),
    (uint64_t)(WGPUStencilOperation_Undefined),
    (uint64_t)(WGPUStencilOperation_Keep),
    (uint64_t)(WGPUStencilOperation_Zero),
    (uint64_t)(WGPUStencilOperation_Replace),
    (uint64_t)(WGPUStencilOperation_Invert),
    (uint64_t)(WGPUStencilOperation_IncrementClamp),
    (uint64_t)(WGPUStencilOperation_DecrementClamp),
    (uint64_t)(WGPUStencilOperation_IncrementWrap),
    (uint64_t)(WGPUStencilOperation_DecrementWrap),
    (uint64_t)(WGPUStencilOperation_Force32),
    (uint64_t)(WGPUStorageTextureAccess_BindingNotUsed),
    (uint64_t)(WGPUStorageTextureAccess_Undefined),
    (uint64_t)(WGPUStorageTextureAccess_WriteOnly),
    (uint64_t)(WGPUStorageTextureAccess_ReadOnly),
    (uint64_t)(WGPUStorageTextureAccess_ReadWrite),
    (uint64_t)(WGPUStorageTextureAccess_Force32),
    (uint64_t)(WGPUStoreOp_Undefined),
    (uint64_t)(WGPUStoreOp_Store),
    (uint64_t)(WGPUStoreOp_Discard),
    (uint64_t)(WGPUStoreOp_Force32),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Timeout),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Outdated),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Lost),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Error),
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Force32),
    (uint64_t)(WGPUTextureAspect_Undefined),
    (uint64_t)(WGPUTextureAspect_All),
    (uint64_t)(WGPUTextureAspect_StencilOnly),
    (uint64_t)(WGPUTextureAspect_DepthOnly),
    (uint64_t)(WGPUTextureAspect_Force32),
    (uint64_t)(WGPUTextureDimension_Undefined),
    (uint64_t)(WGPUTextureDimension_1D),
    (uint64_t)(WGPUTextureDimension_2D),
    (uint64_t)(WGPUTextureDimension_3D),
    (uint64_t)(WGPUTextureDimension_Force32),
    (uint64_t)(WGPUTextureFormat_Undefined),
    (uint64_t)(WGPUTextureFormat_R8Unorm),
    (uint64_t)(WGPUTextureFormat_R8Snorm),
    (uint64_t)(WGPUTextureFormat_R8Uint),
    (uint64_t)(WGPUTextureFormat_R8Sint),
    (uint64_t)(WGPUTextureFormat_R16Unorm),
    (uint64_t)(WGPUTextureFormat_R16Snorm),
    (uint64_t)(WGPUTextureFormat_R16Uint),
    (uint64_t)(WGPUTextureFormat_R16Sint),
    (uint64_t)(WGPUTextureFormat_R16Float),
    (uint64_t)(WGPUTextureFormat_RG8Unorm),
    (uint64_t)(WGPUTextureFormat_RG8Snorm),
    (uint64_t)(WGPUTextureFormat_RG8Uint),
    (uint64_t)(WGPUTextureFormat_RG8Sint),
    (uint64_t)(WGPUTextureFormat_R32Float),
    (uint64_t)(WGPUTextureFormat_R32Uint),
    (uint64_t)(WGPUTextureFormat_R32Sint),
    (uint64_t)(WGPUTextureFormat_RG16Unorm),
    (uint64_t)(WGPUTextureFormat_RG16Snorm),
    (uint64_t)(WGPUTextureFormat_RG16Uint),
    (uint64_t)(WGPUTextureFormat_RG16Sint),
    (uint64_t)(WGPUTextureFormat_RG16Float),
    (uint64_t)(WGPUTextureFormat_RGBA8Unorm),
    (uint64_t)(WGPUTextureFormat_RGBA8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_RGBA8Snorm),
    (uint64_t)(WGPUTextureFormat_RGBA8Uint),
    (uint64_t)(WGPUTextureFormat_RGBA8Sint),
    (uint64_t)(WGPUTextureFormat_BGRA8Unorm),
    (uint64_t)(WGPUTextureFormat_BGRA8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_RGB10A2Uint),
    (uint64_t)(WGPUTextureFormat_RGB10A2Unorm),
    (uint64_t)(WGPUTextureFormat_RG11B10Ufloat),
    (uint64_t)(WGPUTextureFormat_RGB9E5Ufloat),
    (uint64_t)(WGPUTextureFormat_RG32Float),
    (uint64_t)(WGPUTextureFormat_RG32Uint),
    (uint64_t)(WGPUTextureFormat_RG32Sint),
    (uint64_t)(WGPUTextureFormat_RGBA16Unorm),
    (uint64_t)(WGPUTextureFormat_RGBA16Snorm),
    (uint64_t)(WGPUTextureFormat_RGBA16Uint),
    (uint64_t)(WGPUTextureFormat_RGBA16Sint),
    (uint64_t)(WGPUTextureFormat_RGBA16Float),
    (uint64_t)(WGPUTextureFormat_RGBA32Float),
    (uint64_t)(WGPUTextureFormat_RGBA32Uint),
    (uint64_t)(WGPUTextureFormat_RGBA32Sint),
    (uint64_t)(WGPUTextureFormat_Stencil8),
    (uint64_t)(WGPUTextureFormat_Depth16Unorm),
    (uint64_t)(WGPUTextureFormat_Depth24Plus),
    (uint64_t)(WGPUTextureFormat_Depth24PlusStencil8),
    (uint64_t)(WGPUTextureFormat_Depth32Float),
    (uint64_t)(WGPUTextureFormat_Depth32FloatStencil8),
    (uint64_t)(WGPUTextureFormat_BC1RGBAUnorm),
    (uint64_t)(WGPUTextureFormat_BC1RGBAUnormSrgb),
    (uint64_t)(WGPUTextureFormat_BC2RGBAUnorm),
    (uint64_t)(WGPUTextureFormat_BC2RGBAUnormSrgb),
    (uint64_t)(WGPUTextureFormat_BC3RGBAUnorm),
    (uint64_t)(WGPUTextureFormat_BC3RGBAUnormSrgb),
    (uint64_t)(WGPUTextureFormat_BC4RUnorm),
    (uint64_t)(WGPUTextureFormat_BC4RSnorm),
    (uint64_t)(WGPUTextureFormat_BC5RGUnorm),
    (uint64_t)(WGPUTextureFormat_BC5RGSnorm),
    (uint64_t)(WGPUTextureFormat_BC6HRGBUfloat),
    (uint64_t)(WGPUTextureFormat_BC6HRGBFloat),
    (uint64_t)(WGPUTextureFormat_BC7RGBAUnorm),
    (uint64_t)(WGPUTextureFormat_BC7RGBAUnormSrgb),
    (uint64_t)(WGPUTextureFormat_ETC2RGB8Unorm),
    (uint64_t)(WGPUTextureFormat_ETC2RGB8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ETC2RGB8A1Unorm),
    (uint64_t)(WGPUTextureFormat_ETC2RGB8A1UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ETC2RGBA8Unorm),
    (uint64_t)(WGPUTextureFormat_ETC2RGBA8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_EACR11Unorm),
    (uint64_t)(WGPUTextureFormat_EACR11Snorm),
    (uint64_t)(WGPUTextureFormat_EACRG11Unorm),
    (uint64_t)(WGPUTextureFormat_EACRG11Snorm),
    (uint64_t)(WGPUTextureFormat_ASTC4x4Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC4x4UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC5x4Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC5x4UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC5x5Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC5x5UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC6x5Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC6x5UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC6x6Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC6x6UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC8x5Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC8x5UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC8x6Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC8x6UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC8x8Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC8x8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC10x5Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC10x5UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC10x6Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC10x6UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC10x8Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC10x8UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC10x10Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC10x10UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC12x10Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC12x10UnormSrgb),
    (uint64_t)(WGPUTextureFormat_ASTC12x12Unorm),
    (uint64_t)(WGPUTextureFormat_ASTC12x12UnormSrgb),
    (uint64_t)(WGPUTextureFormat_Force32),
    (uint64_t)(WGPUTextureSampleType_BindingNotUsed),
    (uint64_t)(WGPUTextureSampleType_Undefined),
    (uint64_t)(WGPUTextureSampleType_Float),
    (uint64_t)(WGPUTextureSampleType_UnfilterableFloat),
    (uint64_t)(WGPUTextureSampleType_Depth),
    (uint64_t)(WGPUTextureSampleType_Sint),
    (uint64_t)(WGPUTextureSampleType_Uint),
    (uint64_t)(WGPUTextureSampleType_Force32),
    (uint64_t)(WGPUTextureViewDimension_Undefined),
    (uint64_t)(WGPUTextureViewDimension_1D),
    (uint64_t)(WGPUTextureViewDimension_2D),
    (uint64_t)(WGPUTextureViewDimension_2DArray),
    (uint64_t)(WGPUTextureViewDimension_Cube),
    (uint64_t)(WGPUTextureViewDimension_CubeArray),
    (uint64_t)(WGPUTextureViewDimension_3D),
    (uint64_t)(WGPUTextureViewDimension_Force32),
    (uint64_t)(WGPUVertexFormat_Uint8),
    (uint64_t)(WGPUVertexFormat_Uint8x2),
    (uint64_t)(WGPUVertexFormat_Uint8x4),
    (uint64_t)(WGPUVertexFormat_Sint8),
    (uint64_t)(WGPUVertexFormat_Sint8x2),
    (uint64_t)(WGPUVertexFormat_Sint8x4),
    (uint64_t)(WGPUVertexFormat_Unorm8),
    (uint64_t)(WGPUVertexFormat_Unorm8x2),
    (uint64_t)(WGPUVertexFormat_Unorm8x4),
    (uint64_t)(WGPUVertexFormat_Snorm8),
    (uint64_t)(WGPUVertexFormat_Snorm8x2),
    (uint64_t)(WGPUVertexFormat_Snorm8x4),
    (uint64_t)(WGPUVertexFormat_Uint16),
    (uint64_t)(WGPUVertexFormat_Uint16x2),
    (uint64_t)(WGPUVertexFormat_Uint16x4),
    (uint64_t)(WGPUVertexFormat_Sint16),
    (uint64_t)(WGPUVertexFormat_Sint16x2),
    (uint64_t)(WGPUVertexFormat_Sint16x4),
    (uint64_t)(WGPUVertexFormat_Unorm16),
    (uint64_t)(WGPUVertexFormat_Unorm16x2),
    (uint64_t)(WGPUVertexFormat_Unorm16x4),
    (uint64_t)(WGPUVertexFormat_Snorm16),
    (uint64_t)(WGPUVertexFormat_Snorm16x2),
    (uint64_t)(WGPUVertexFormat_Snorm16x4),
    (uint64_t)(WGPUVertexFormat_Float16),
    (uint64_t)(WGPUVertexFormat_Float16x2),
    (uint64_t)(WGPUVertexFormat_Float16x4),
    (uint64_t)(WGPUVertexFormat_Float32),
    (uint64_t)(WGPUVertexFormat_Float32x2),
    (uint64_t)(WGPUVertexFormat_Float32x3),
    (uint64_t)(WGPUVertexFormat_Float32x4),
    (uint64_t)(WGPUVertexFormat_Uint32),
    (uint64_t)(WGPUVertexFormat_Uint32x2),
    (uint64_t)(WGPUVertexFormat_Uint32x3),
    (uint64_t)(WGPUVertexFormat_Uint32x4),
    (uint64_t)(WGPUVertexFormat_Sint32),
    (uint64_t)(WGPUVertexFormat_Sint32x2),
    (uint64_t)(WGPUVertexFormat_Sint32x3),
    (uint64_t)(WGPUVertexFormat_Sint32x4),
    (uint64_t)(WGPUVertexFormat_Unorm10_10_10_2),
    (uint64_t)(WGPUVertexFormat_Unorm8x4BGRA),
    (uint64_t)(WGPUVertexFormat_Force32),
    (uint64_t)(WGPUVertexStepMode_Undefined),
    (uint64_t)(WGPUVertexStepMode_Vertex),
    (uint64_t)(WGPUVertexStepMode_Instance),
    (uint64_t)(WGPUVertexStepMode_Force32),
};
uint64_t wgpu_c_abi(uint32_t index) { return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT64_MAX; }
uint64_t wgpu_c_default(uint32_t index) {
    switch (index) {
    case 0: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 1: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)((value.vendor.data != NULL)); }
    case 2: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.vendor.length); }
    case 3: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)((value.architecture.data != NULL)); }
    case 4: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.architecture.length); }
    case 5: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)((value.device.data != NULL)); }
    case 6: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.device.length); }
    case 7: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)((value.description.data != NULL)); }
    case 8: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.description.length); }
    case 9: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.backendType); }
    case 10: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.adapterType); }
    case 11: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.vendorID); }
    case 12: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.deviceID); }
    case 13: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.subgroupMinSize); }
    case 14: { WGPUAdapterInfo value = WGPU_ADAPTER_INFO_INIT; return (uint64_t)(value.subgroupMaxSize); }
    case 15: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 16: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 17: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 18: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)((value.layout != NULL)); }
    case 19: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)(value.entryCount); }
    case 20: { WGPUBindGroupDescriptor value = WGPU_BIND_GROUP_DESCRIPTOR_INIT; return (uint64_t)((value.entries != NULL)); }
    case 21: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 22: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)(value.binding); }
    case 23: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)((value.buffer != NULL)); }
    case 24: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)(value.offset); }
    case 25: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)(value.size); }
    case 26: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)((value.sampler != NULL)); }
    case 27: { WGPUBindGroupEntry value = WGPU_BIND_GROUP_ENTRY_INIT; return (uint64_t)((value.textureView != NULL)); }
    case 28: { WGPUBindGroupLayoutDescriptor value = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 29: { WGPUBindGroupLayoutDescriptor value = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 30: { WGPUBindGroupLayoutDescriptor value = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 31: { WGPUBindGroupLayoutDescriptor value = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)(value.entryCount); }
    case 32: { WGPUBindGroupLayoutDescriptor value = WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.entries != NULL)); }
    case 33: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 34: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.binding); }
    case 35: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.visibility); }
    case 36: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.bindingArraySize); }
    case 37: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)((value.buffer.nextInChain != NULL)); }
    case 38: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.buffer.type); }
    case 39: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.buffer.hasDynamicOffset); }
    case 40: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.buffer.minBindingSize); }
    case 41: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)((value.sampler.nextInChain != NULL)); }
    case 42: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.sampler.type); }
    case 43: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)((value.texture.nextInChain != NULL)); }
    case 44: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.texture.sampleType); }
    case 45: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.texture.viewDimension); }
    case 46: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.texture.multisampled); }
    case 47: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)((value.storageTexture.nextInChain != NULL)); }
    case 48: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.storageTexture.access); }
    case 49: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.storageTexture.format); }
    case 50: { WGPUBindGroupLayoutEntry value = WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT; return (uint64_t)(value.storageTexture.viewDimension); }
    case 51: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.operation); }
    case 52: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.srcFactor); }
    case 53: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.dstFactor); }
    case 54: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.operation); }
    case 55: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.srcFactor); }
    case 56: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.dstFactor); }
    case 57: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.operation); }
    case 58: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.srcFactor); }
    case 59: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.dstFactor); }
    case 60: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 61: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 62: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 63: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.usage); }
    case 64: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.size); }
    case 65: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.mappedAtCreation); }
    case 66: { WGPUBufferMapCallbackInfo value = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 67: { WGPUBufferMapCallbackInfo value = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 68: { WGPUBufferMapCallbackInfo value = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 69: { WGPUBufferMapCallbackInfo value = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 70: { WGPUBufferMapCallbackInfo value = WGPU_BUFFER_MAP_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 71: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.r); }
    case 72: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.g); }
    case 73: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.b); }
    case 74: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.a); }
    case 75: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 76: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)(value.format); }
    case 77: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)((value.blend != NULL)); }
    case 78: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)(value.writeMask); }
    case 79: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 80: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 81: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 82: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.requiredFeatureCount); }
    case 83: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.requiredFeatures != NULL)); }
    case 84: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.requiredLimits != NULL)); }
    case 85: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.defaultQueue.nextInChain != NULL)); }
    case 86: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.defaultQueue.label.data != NULL)); }
    case 87: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.defaultQueue.label.length); }
    case 88: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.nextInChain != NULL)); }
    case 89: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.deviceLostCallbackInfo.mode); }
    case 90: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.callback != NULL)); }
    case 91: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.userdata1 != NULL)); }
    case 92: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.userdata2 != NULL)); }
    case 93: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.nextInChain != NULL)); }
    case 94: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.callback != NULL)); }
    case 95: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.userdata1 != NULL)); }
    case 96: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.userdata2 != NULL)); }
    case 97: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 98: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 99: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 100: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 101: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 102: { WGPUExtent3D value = WGPU_EXTENT_3D_INIT; return (uint64_t)(value.width); }
    case 103: { WGPUExtent3D value = WGPU_EXTENT_3D_INIT; return (uint64_t)(value.height); }
    case 104: { WGPUExtent3D value = WGPU_EXTENT_3D_INIT; return (uint64_t)(value.depthOrArrayLayers); }
    case 105: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 106: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.module != NULL)); }
    case 107: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.entryPoint.data != NULL)); }
    case 108: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.entryPoint.length); }
    case 109: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.constantCount); }
    case 110: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.constants != NULL)); }
    case 111: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.targetCount); }
    case 112: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.targets != NULL)); }
    case 113: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 114: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxTextureDimension1D); }
    case 115: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxTextureDimension2D); }
    case 116: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxTextureDimension3D); }
    case 117: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxTextureArrayLayers); }
    case 118: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxBindGroups); }
    case 119: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxBindGroupsPlusVertexBuffers); }
    case 120: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxBindingsPerBindGroup); }
    case 121: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxDynamicUniformBuffersPerPipelineLayout); }
    case 122: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxDynamicStorageBuffersPerPipelineLayout); }
    case 123: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxSampledTexturesPerShaderStage); }
    case 124: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxSamplersPerShaderStage); }
    case 125: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxStorageBuffersPerShaderStage); }
    case 126: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxStorageTexturesPerShaderStage); }
    case 127: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxUniformBuffersPerShaderStage); }
    case 128: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxUniformBufferBindingSize); }
    case 129: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxStorageBufferBindingSize); }
    case 130: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.minUniformBufferOffsetAlignment); }
    case 131: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.minStorageBufferOffsetAlignment); }
    case 132: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxVertexBuffers); }
    case 133: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxBufferSize); }
    case 134: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxVertexAttributes); }
    case 135: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxVertexBufferArrayStride); }
    case 136: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxInterStageShaderVariables); }
    case 137: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxColorAttachments); }
    case 138: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxColorAttachmentBytesPerSample); }
    case 139: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeWorkgroupStorageSize); }
    case 140: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeInvocationsPerWorkgroup); }
    case 141: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeWorkgroupSizeX); }
    case 142: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeWorkgroupSizeY); }
    case 143: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeWorkgroupSizeZ); }
    case 144: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxComputeWorkgroupsPerDimension); }
    case 145: { WGPULimits value = WGPU_LIMITS_INIT; return (uint64_t)(value.maxImmediateSize); }
    case 146: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 147: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.count); }
    case 148: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.mask); }
    case 149: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.alphaToCoverageEnabled); }
    case 150: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)((value.chain.next != NULL)); }
    case 151: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)(value.chain.sType); }
    case 152: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)(value.maxNonSamplerBindings); }
    case 153: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)(value.maxBindingArrayElementsPerShaderStage); }
    case 154: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)(value.maxBindingArraySamplerElementsPerShaderStage); }
    case 155: { WGPUNativeLimits value = WGPU_NATIVE_LIMITS_INIT; return (uint64_t)(value.maxMultiviewViewCount); }
    case 156: { WGPUOrigin3D value = WGPU_ORIGIN_3D_INIT; return (uint64_t)(value.x); }
    case 157: { WGPUOrigin3D value = WGPU_ORIGIN_3D_INIT; return (uint64_t)(value.y); }
    case 158: { WGPUOrigin3D value = WGPU_ORIGIN_3D_INIT; return (uint64_t)(value.z); }
    case 159: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 160: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 161: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 162: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)(value.bindGroupLayoutCount); }
    case 163: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)((value.bindGroupLayouts != NULL)); }
    case 164: { WGPUPipelineLayoutDescriptor value = WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT; return (uint64_t)(value.immediateSize); }
    case 165: { WGPUPopErrorScopeCallbackInfo value = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 166: { WGPUPopErrorScopeCallbackInfo value = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 167: { WGPUPopErrorScopeCallbackInfo value = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 168: { WGPUPopErrorScopeCallbackInfo value = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 169: { WGPUPopErrorScopeCallbackInfo value = WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 170: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 171: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.topology); }
    case 172: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.stripIndexFormat); }
    case 173: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.frontFace); }
    case 174: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.cullMode); }
    case 175: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.unclippedDepth); }
    case 176: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 177: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 178: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 179: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 180: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.view != NULL)); }
    case 181: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.depthSlice); }
    case 182: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.resolveTarget != NULL)); }
    case 183: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.loadOp); }
    case 184: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.storeOp); }
    case 185: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.r); }
    case 186: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.g); }
    case 187: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.b); }
    case 188: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.a); }
    case 189: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 190: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 191: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 192: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)(value.colorAttachmentCount); }
    case 193: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.colorAttachments != NULL)); }
    case 194: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.depthStencilAttachment != NULL)); }
    case 195: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.occlusionQuerySet != NULL)); }
    case 196: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.timestampWrites != NULL)); }
    case 197: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 198: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 199: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 200: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.layout != NULL)); }
    case 201: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.nextInChain != NULL)); }
    case 202: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.module != NULL)); }
    case 203: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.entryPoint.data != NULL)); }
    case 204: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.entryPoint.length); }
    case 205: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.constantCount); }
    case 206: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.constants != NULL)); }
    case 207: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.bufferCount); }
    case 208: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.buffers != NULL)); }
    case 209: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.primitive.nextInChain != NULL)); }
    case 210: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.topology); }
    case 211: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.stripIndexFormat); }
    case 212: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.frontFace); }
    case 213: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.cullMode); }
    case 214: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.unclippedDepth); }
    case 215: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.depthStencil != NULL)); }
    case 216: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.multisample.nextInChain != NULL)); }
    case 217: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.count); }
    case 218: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.mask); }
    case 219: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.alphaToCoverageEnabled); }
    case 220: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.fragment != NULL)); }
    case 221: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 222: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 223: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 224: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 225: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 226: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 227: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.featureLevel); }
    case 228: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.powerPreference); }
    case 229: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.forceFallbackAdapter); }
    case 230: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.backendType); }
    case 231: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)((value.compatibleSurface != NULL)); }
    case 232: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 233: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 234: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 235: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 236: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 237: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 238: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 239: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 240: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)((value.chain.next != NULL)); }
    case 241: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)(value.chain.sType); }
    case 242: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)((value.code.data != NULL)); }
    case 243: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)(value.code.length); }
    case 244: { WGPUStringView value = WGPU_STRING_VIEW_INIT; return (uint64_t)((value.data != NULL)); }
    case 245: { WGPUStringView value = WGPU_STRING_VIEW_INIT; return (uint64_t)(value.length); }
    case 246: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 247: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.usages); }
    case 248: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.formatCount); }
    case 249: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.formats != NULL)); }
    case 250: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.presentModeCount); }
    case 251: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.presentModes != NULL)); }
    case 252: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.alphaModeCount); }
    case 253: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.alphaModes != NULL)); }
    case 254: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 255: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.device != NULL)); }
    case 256: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.format); }
    case 257: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.usage); }
    case 258: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.width); }
    case 259: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.height); }
    case 260: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.viewFormatCount); }
    case 261: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.viewFormats != NULL)); }
    case 262: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.alphaMode); }
    case 263: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.presentMode); }
    case 264: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 265: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 266: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 267: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.chain.next != NULL)); }
    case 268: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)(value.chain.sType); }
    case 269: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.hinstance != NULL)); }
    case 270: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.hwnd != NULL)); }
    case 271: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 272: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)((value.texture != NULL)); }
    case 273: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)(value.status); }
    case 274: { WGPUTexelCopyBufferInfo value = WGPU_TEXEL_COPY_BUFFER_INFO_INIT; return (uint64_t)(value.layout.offset); }
    case 275: { WGPUTexelCopyBufferInfo value = WGPU_TEXEL_COPY_BUFFER_INFO_INIT; return (uint64_t)(value.layout.bytesPerRow); }
    case 276: { WGPUTexelCopyBufferInfo value = WGPU_TEXEL_COPY_BUFFER_INFO_INIT; return (uint64_t)(value.layout.rowsPerImage); }
    case 277: { WGPUTexelCopyBufferInfo value = WGPU_TEXEL_COPY_BUFFER_INFO_INIT; return (uint64_t)((value.buffer != NULL)); }
    case 278: { WGPUTexelCopyBufferLayout value = WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT; return (uint64_t)(value.offset); }
    case 279: { WGPUTexelCopyBufferLayout value = WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT; return (uint64_t)(value.bytesPerRow); }
    case 280: { WGPUTexelCopyBufferLayout value = WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT; return (uint64_t)(value.rowsPerImage); }
    case 281: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)((value.texture != NULL)); }
    case 282: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)(value.mipLevel); }
    case 283: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)(value.origin.x); }
    case 284: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)(value.origin.y); }
    case 285: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)(value.origin.z); }
    case 286: { WGPUTexelCopyTextureInfo value = WGPU_TEXEL_COPY_TEXTURE_INFO_INIT; return (uint64_t)(value.aspect); }
    case 287: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 288: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 289: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 290: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.usage); }
    case 291: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.dimension); }
    case 292: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.size.width); }
    case 293: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.size.height); }
    case 294: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.size.depthOrArrayLayers); }
    case 295: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.format); }
    case 296: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.mipLevelCount); }
    case 297: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.sampleCount); }
    case 298: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)(value.viewFormatCount); }
    case 299: { WGPUTextureDescriptor value = WGPU_TEXTURE_DESCRIPTOR_INIT; return (uint64_t)((value.viewFormats != NULL)); }
    case 300: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 301: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 302: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 303: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.format); }
    case 304: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.dimension); }
    case 305: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.baseMipLevel); }
    case 306: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.mipLevelCount); }
    case 307: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.baseArrayLayer); }
    case 308: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.arrayLayerCount); }
    case 309: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.aspect); }
    case 310: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.usage); }
    case 311: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 312: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 313: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 314: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 315: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 316: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.format); }
    case 317: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.offset); }
    case 318: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.shaderLocation); }
    case 319: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 320: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.stepMode); }
    case 321: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.arrayStride); }
    case 322: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.attributeCount); }
    case 323: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)((value.attributes != NULL)); }
    case 324: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 325: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.module != NULL)); }
    case 326: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.entryPoint.data != NULL)); }
    case 327: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.entryPoint.length); }
    case 328: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.constantCount); }
    case 329: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.constants != NULL)); }
    case 330: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.bufferCount); }
    case 331: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.buffers != NULL)); }
    default: return UINT64_MAX;
    }
}
