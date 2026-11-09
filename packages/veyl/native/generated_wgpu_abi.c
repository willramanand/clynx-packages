// GENERATED: independent C ABI facts, verification only.
#include <stdint.h>
#include <stddef.h>
#include <webgpu/wgpu.h>
static const uint64_t facts[] = {
    (uint64_t)(sizeof(WGPUAdapter)),
    (uint64_t)(_Alignof(WGPUAdapter)),
    (uint64_t)(sizeof(WGPUBackendType)),
    (uint64_t)(_Alignof(WGPUBackendType)),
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
    (uint64_t)(sizeof(WGPUBufferDescriptor)),
    (uint64_t)(_Alignof(WGPUBufferDescriptor)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, nextInChain)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, label)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, usage)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, size)),
    (uint64_t)(offsetof(WGPUBufferDescriptor, mappedAtCreation)),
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
    (uint64_t)(sizeof(WGPUErrorType)),
    (uint64_t)(_Alignof(WGPUErrorType)),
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
    (uint64_t)(sizeof(WGPUMultisampleState)),
    (uint64_t)(_Alignof(WGPUMultisampleState)),
    (uint64_t)(offsetof(WGPUMultisampleState, nextInChain)),
    (uint64_t)(offsetof(WGPUMultisampleState, count)),
    (uint64_t)(offsetof(WGPUMultisampleState, mask)),
    (uint64_t)(offsetof(WGPUMultisampleState, alphaToCoverageEnabled)),
    (uint64_t)(sizeof(WGPUNativeSurfaceGetCurrentTextureStatus)),
    (uint64_t)(_Alignof(WGPUNativeSurfaceGetCurrentTextureStatus)),
    (uint64_t)(sizeof(WGPUOptionalBool)),
    (uint64_t)(_Alignof(WGPUOptionalBool)),
    (uint64_t)(sizeof(WGPUPassTimestampWrites)),
    (uint64_t)(_Alignof(WGPUPassTimestampWrites)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, nextInChain)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, querySet)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, beginningOfPassWriteIndex)),
    (uint64_t)(offsetof(WGPUPassTimestampWrites, endOfPassWriteIndex)),
    (uint64_t)(sizeof(WGPUPipelineLayout)),
    (uint64_t)(_Alignof(WGPUPipelineLayout)),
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
    (uint64_t)(sizeof(WGPUTexture)),
    (uint64_t)(_Alignof(WGPUTexture)),
    (uint64_t)(sizeof(WGPUTextureAspect)),
    (uint64_t)(_Alignof(WGPUTextureAspect)),
    (uint64_t)(sizeof(WGPUTextureFormat)),
    (uint64_t)(_Alignof(WGPUTextureFormat)),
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
    (uint64_t)(WGPUSurfaceGetCurrentTextureStatus_Occluded),
    (uint64_t)(WGPUNativeSurfaceGetCurrentTextureStatus_Force32),
    (uint64_t)(WGPUOptionalBool_False),
    (uint64_t)(WGPUOptionalBool_True),
    (uint64_t)(WGPUOptionalBool_Undefined),
    (uint64_t)(WGPUOptionalBool_Force32),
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
    case 0: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.operation); }
    case 1: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.srcFactor); }
    case 2: { WGPUBlendComponent value = WGPU_BLEND_COMPONENT_INIT; return (uint64_t)(value.dstFactor); }
    case 3: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.operation); }
    case 4: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.srcFactor); }
    case 5: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.color.dstFactor); }
    case 6: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.operation); }
    case 7: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.srcFactor); }
    case 8: { WGPUBlendState value = WGPU_BLEND_STATE_INIT; return (uint64_t)(value.alpha.dstFactor); }
    case 9: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 10: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 11: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 12: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.usage); }
    case 13: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.size); }
    case 14: { WGPUBufferDescriptor value = WGPU_BUFFER_DESCRIPTOR_INIT; return (uint64_t)(value.mappedAtCreation); }
    case 15: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.r); }
    case 16: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.g); }
    case 17: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.b); }
    case 18: { WGPUColor value = WGPU_COLOR_INIT; return (uint64_t)(value.a); }
    case 19: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 20: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)(value.format); }
    case 21: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)((value.blend != NULL)); }
    case 22: { WGPUColorTargetState value = WGPU_COLOR_TARGET_STATE_INIT; return (uint64_t)(value.writeMask); }
    case 23: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 24: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 25: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 26: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.requiredFeatureCount); }
    case 27: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.requiredFeatures != NULL)); }
    case 28: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.requiredLimits != NULL)); }
    case 29: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.defaultQueue.nextInChain != NULL)); }
    case 30: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.defaultQueue.label.data != NULL)); }
    case 31: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.defaultQueue.label.length); }
    case 32: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.nextInChain != NULL)); }
    case 33: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)(value.deviceLostCallbackInfo.mode); }
    case 34: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.callback != NULL)); }
    case 35: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.userdata1 != NULL)); }
    case 36: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.deviceLostCallbackInfo.userdata2 != NULL)); }
    case 37: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.nextInChain != NULL)); }
    case 38: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.callback != NULL)); }
    case 39: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.userdata1 != NULL)); }
    case 40: { WGPUDeviceDescriptor value = WGPU_DEVICE_DESCRIPTOR_INIT; return (uint64_t)((value.uncapturedErrorCallbackInfo.userdata2 != NULL)); }
    case 41: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 42: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 43: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 44: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 45: { WGPUDeviceLostCallbackInfo value = WGPU_DEVICE_LOST_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 46: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 47: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.module != NULL)); }
    case 48: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.entryPoint.data != NULL)); }
    case 49: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.entryPoint.length); }
    case 50: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.constantCount); }
    case 51: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.constants != NULL)); }
    case 52: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)(value.targetCount); }
    case 53: { WGPUFragmentState value = WGPU_FRAGMENT_STATE_INIT; return (uint64_t)((value.targets != NULL)); }
    case 54: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 55: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.count); }
    case 56: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.mask); }
    case 57: { WGPUMultisampleState value = WGPU_MULTISAMPLE_STATE_INIT; return (uint64_t)(value.alphaToCoverageEnabled); }
    case 58: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 59: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.topology); }
    case 60: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.stripIndexFormat); }
    case 61: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.frontFace); }
    case 62: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.cullMode); }
    case 63: { WGPUPrimitiveState value = WGPU_PRIMITIVE_STATE_INIT; return (uint64_t)(value.unclippedDepth); }
    case 64: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 65: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 66: { WGPUQueueDescriptor value = WGPU_QUEUE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 67: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 68: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.view != NULL)); }
    case 69: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.depthSlice); }
    case 70: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)((value.resolveTarget != NULL)); }
    case 71: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.loadOp); }
    case 72: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.storeOp); }
    case 73: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.r); }
    case 74: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.g); }
    case 75: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.b); }
    case 76: { WGPURenderPassColorAttachment value = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT; return (uint64_t)(value.clearValue.a); }
    case 77: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 78: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 79: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 80: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)(value.colorAttachmentCount); }
    case 81: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.colorAttachments != NULL)); }
    case 82: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.depthStencilAttachment != NULL)); }
    case 83: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.occlusionQuerySet != NULL)); }
    case 84: { WGPURenderPassDescriptor value = WGPU_RENDER_PASS_DESCRIPTOR_INIT; return (uint64_t)((value.timestampWrites != NULL)); }
    case 85: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 86: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 87: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 88: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.layout != NULL)); }
    case 89: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.nextInChain != NULL)); }
    case 90: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.module != NULL)); }
    case 91: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.entryPoint.data != NULL)); }
    case 92: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.entryPoint.length); }
    case 93: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.constantCount); }
    case 94: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.constants != NULL)); }
    case 95: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.vertex.bufferCount); }
    case 96: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.vertex.buffers != NULL)); }
    case 97: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.primitive.nextInChain != NULL)); }
    case 98: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.topology); }
    case 99: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.stripIndexFormat); }
    case 100: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.frontFace); }
    case 101: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.cullMode); }
    case 102: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.primitive.unclippedDepth); }
    case 103: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.depthStencil != NULL)); }
    case 104: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.multisample.nextInChain != NULL)); }
    case 105: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.count); }
    case 106: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.mask); }
    case 107: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)(value.multisample.alphaToCoverageEnabled); }
    case 108: { WGPURenderPipelineDescriptor value = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; return (uint64_t)((value.fragment != NULL)); }
    case 109: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 110: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 111: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 112: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 113: { WGPURequestAdapterCallbackInfo value = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 114: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 115: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.featureLevel); }
    case 116: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.powerPreference); }
    case 117: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.forceFallbackAdapter); }
    case 118: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)(value.backendType); }
    case 119: { WGPURequestAdapterOptions value = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; return (uint64_t)((value.compatibleSurface != NULL)); }
    case 120: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 121: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)(value.mode); }
    case 122: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 123: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 124: { WGPURequestDeviceCallbackInfo value = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 125: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 126: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 127: { WGPUShaderModuleDescriptor value = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 128: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)((value.chain.next != NULL)); }
    case 129: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)(value.chain.sType); }
    case 130: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)((value.code.data != NULL)); }
    case 131: { WGPUShaderSourceWGSL value = WGPU_SHADER_SOURCE_WGSL_INIT; return (uint64_t)(value.code.length); }
    case 132: { WGPUStringView value = WGPU_STRING_VIEW_INIT; return (uint64_t)((value.data != NULL)); }
    case 133: { WGPUStringView value = WGPU_STRING_VIEW_INIT; return (uint64_t)(value.length); }
    case 134: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 135: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.usages); }
    case 136: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.formatCount); }
    case 137: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.formats != NULL)); }
    case 138: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.presentModeCount); }
    case 139: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.presentModes != NULL)); }
    case 140: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)(value.alphaModeCount); }
    case 141: { WGPUSurfaceCapabilities value = WGPU_SURFACE_CAPABILITIES_INIT; return (uint64_t)((value.alphaModes != NULL)); }
    case 142: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 143: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.device != NULL)); }
    case 144: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.format); }
    case 145: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.usage); }
    case 146: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.width); }
    case 147: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.height); }
    case 148: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.viewFormatCount); }
    case 149: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)((value.viewFormats != NULL)); }
    case 150: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.alphaMode); }
    case 151: { WGPUSurfaceConfiguration value = WGPU_SURFACE_CONFIGURATION_INIT; return (uint64_t)(value.presentMode); }
    case 152: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 153: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 154: { WGPUSurfaceDescriptor value = WGPU_SURFACE_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 155: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.chain.next != NULL)); }
    case 156: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)(value.chain.sType); }
    case 157: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.hinstance != NULL)); }
    case 158: { WGPUSurfaceSourceWindowsHWND value = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT; return (uint64_t)((value.hwnd != NULL)); }
    case 159: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 160: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)((value.texture != NULL)); }
    case 161: { WGPUSurfaceTexture value = WGPU_SURFACE_TEXTURE_INIT; return (uint64_t)(value.status); }
    case 162: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 163: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)((value.label.data != NULL)); }
    case 164: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.label.length); }
    case 165: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.format); }
    case 166: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.dimension); }
    case 167: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.baseMipLevel); }
    case 168: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.mipLevelCount); }
    case 169: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.baseArrayLayer); }
    case 170: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.arrayLayerCount); }
    case 171: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.aspect); }
    case 172: { WGPUTextureViewDescriptor value = WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT; return (uint64_t)(value.usage); }
    case 173: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 174: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.callback != NULL)); }
    case 175: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata1 != NULL)); }
    case 176: { WGPUUncapturedErrorCallbackInfo value = WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT; return (uint64_t)((value.userdata2 != NULL)); }
    case 177: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 178: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.format); }
    case 179: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.offset); }
    case 180: { WGPUVertexAttribute value = WGPU_VERTEX_ATTRIBUTE_INIT; return (uint64_t)(value.shaderLocation); }
    case 181: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 182: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.stepMode); }
    case 183: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.arrayStride); }
    case 184: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)(value.attributeCount); }
    case 185: { WGPUVertexBufferLayout value = WGPU_VERTEX_BUFFER_LAYOUT_INIT; return (uint64_t)((value.attributes != NULL)); }
    case 186: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.nextInChain != NULL)); }
    case 187: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.module != NULL)); }
    case 188: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.entryPoint.data != NULL)); }
    case 189: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.entryPoint.length); }
    case 190: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.constantCount); }
    case 191: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.constants != NULL)); }
    case 192: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)(value.bufferCount); }
    case 193: { WGPUVertexState value = WGPU_VERTEX_STATE_INIT; return (uint64_t)((value.buffers != NULL)); }
    default: return UINT64_MAX;
    }
}
