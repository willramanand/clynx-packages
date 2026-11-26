// GENERATED: C3 computations compared against independent C facts.
module wgpu::abi;
import wgpu::raw @public, std::io;
extern fn ulong wgpu_c_abi(uint index);
extern fn ulong wgpu_c_default(uint index);
const ulong[] FACTS = {
    (ulong)(WGPUAdapter::size),
    (ulong)(WGPUAdapter::alignment),
    (ulong)(WGPUAdapterInfo::size),
    (ulong)(WGPUAdapterInfo::alignment),
    (ulong)($reflect(WGPUAdapterInfo.nextInChain).offset),
    (ulong)($reflect(WGPUAdapterInfo.vendor).offset),
    (ulong)($reflect(WGPUAdapterInfo.architecture).offset),
    (ulong)($reflect(WGPUAdapterInfo.device).offset),
    (ulong)($reflect(WGPUAdapterInfo.description).offset),
    (ulong)($reflect(WGPUAdapterInfo.backendType).offset),
    (ulong)($reflect(WGPUAdapterInfo.adapterType).offset),
    (ulong)($reflect(WGPUAdapterInfo.vendorID).offset),
    (ulong)($reflect(WGPUAdapterInfo.deviceID).offset),
    (ulong)($reflect(WGPUAdapterInfo.subgroupMinSize).offset),
    (ulong)($reflect(WGPUAdapterInfo.subgroupMaxSize).offset),
    (ulong)(WGPUAdapterType::size),
    (ulong)(WGPUAdapterType::alignment),
    (ulong)(WGPUBackendType::size),
    (ulong)(WGPUBackendType::alignment),
    (ulong)(WGPUBindGroup::size),
    (ulong)(WGPUBindGroup::alignment),
    (ulong)(WGPUBindGroupDescriptor::size),
    (ulong)(WGPUBindGroupDescriptor::alignment),
    (ulong)($reflect(WGPUBindGroupDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUBindGroupDescriptor.label).offset),
    (ulong)($reflect(WGPUBindGroupDescriptor.layout).offset),
    (ulong)($reflect(WGPUBindGroupDescriptor.entryCount).offset),
    (ulong)($reflect(WGPUBindGroupDescriptor.entries).offset),
    (ulong)(WGPUBindGroupEntry::size),
    (ulong)(WGPUBindGroupEntry::alignment),
    (ulong)($reflect(WGPUBindGroupEntry.nextInChain).offset),
    (ulong)($reflect(WGPUBindGroupEntry.binding).offset),
    (ulong)($reflect(WGPUBindGroupEntry.buffer).offset),
    (ulong)($reflect(WGPUBindGroupEntry.offset).offset),
    (ulong)($reflect(WGPUBindGroupEntry.size).offset),
    (ulong)($reflect(WGPUBindGroupEntry.sampler).offset),
    (ulong)($reflect(WGPUBindGroupEntry.textureView).offset),
    (ulong)(WGPUBindGroupLayout::size),
    (ulong)(WGPUBindGroupLayout::alignment),
    (ulong)(WGPUBindGroupLayoutDescriptor::size),
    (ulong)(WGPUBindGroupLayoutDescriptor::alignment),
    (ulong)($reflect(WGPUBindGroupLayoutDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUBindGroupLayoutDescriptor.label).offset),
    (ulong)($reflect(WGPUBindGroupLayoutDescriptor.entryCount).offset),
    (ulong)($reflect(WGPUBindGroupLayoutDescriptor.entries).offset),
    (ulong)(WGPUBindGroupLayoutEntry::size),
    (ulong)(WGPUBindGroupLayoutEntry::alignment),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.nextInChain).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.binding).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.visibility).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.bindingArraySize).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.buffer).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.sampler).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.texture).offset),
    (ulong)($reflect(WGPUBindGroupLayoutEntry.storageTexture).offset),
    (ulong)(WGPUBlendComponent::size),
    (ulong)(WGPUBlendComponent::alignment),
    (ulong)($reflect(WGPUBlendComponent.operation).offset),
    (ulong)($reflect(WGPUBlendComponent.srcFactor).offset),
    (ulong)($reflect(WGPUBlendComponent.dstFactor).offset),
    (ulong)(WGPUBlendFactor::size),
    (ulong)(WGPUBlendFactor::alignment),
    (ulong)(WGPUBlendOperation::size),
    (ulong)(WGPUBlendOperation::alignment),
    (ulong)(WGPUBlendState::size),
    (ulong)(WGPUBlendState::alignment),
    (ulong)($reflect(WGPUBlendState.color).offset),
    (ulong)($reflect(WGPUBlendState.alpha).offset),
    (ulong)(WGPUBool::size),
    (ulong)(WGPUBool::alignment),
    (ulong)(WGPUBuffer::size),
    (ulong)(WGPUBuffer::alignment),
    (ulong)(WGPUBufferBindingLayout::size),
    (ulong)(WGPUBufferBindingLayout::alignment),
    (ulong)($reflect(WGPUBufferBindingLayout.nextInChain).offset),
    (ulong)($reflect(WGPUBufferBindingLayout.type).offset),
    (ulong)($reflect(WGPUBufferBindingLayout.hasDynamicOffset).offset),
    (ulong)($reflect(WGPUBufferBindingLayout.minBindingSize).offset),
    (ulong)(WGPUBufferBindingType::size),
    (ulong)(WGPUBufferBindingType::alignment),
    (ulong)(WGPUBufferDescriptor::size),
    (ulong)(WGPUBufferDescriptor::alignment),
    (ulong)($reflect(WGPUBufferDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUBufferDescriptor.label).offset),
    (ulong)($reflect(WGPUBufferDescriptor.usage).offset),
    (ulong)($reflect(WGPUBufferDescriptor.size).offset),
    (ulong)($reflect(WGPUBufferDescriptor.mappedAtCreation).offset),
    (ulong)(WGPUBufferMapCallbackInfo::size),
    (ulong)(WGPUBufferMapCallbackInfo::alignment),
    (ulong)($reflect(WGPUBufferMapCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPUBufferMapCallbackInfo.mode).offset),
    (ulong)($reflect(WGPUBufferMapCallbackInfo.callback).offset),
    (ulong)($reflect(WGPUBufferMapCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPUBufferMapCallbackInfo.userdata2).offset),
    (ulong)(WGPUBufferUsage::size),
    (ulong)(WGPUBufferUsage::alignment),
    (ulong)(WGPUCallbackMode::size),
    (ulong)(WGPUCallbackMode::alignment),
    (ulong)(WGPUChainedStruct::size),
    (ulong)(WGPUChainedStruct::alignment),
    (ulong)($reflect(WGPUChainedStruct.next).offset),
    (ulong)($reflect(WGPUChainedStruct.sType).offset),
    (ulong)(WGPUColor::size),
    (ulong)(WGPUColor::alignment),
    (ulong)($reflect(WGPUColor.r).offset),
    (ulong)($reflect(WGPUColor.g).offset),
    (ulong)($reflect(WGPUColor.b).offset),
    (ulong)($reflect(WGPUColor.a).offset),
    (ulong)(WGPUColorTargetState::size),
    (ulong)(WGPUColorTargetState::alignment),
    (ulong)($reflect(WGPUColorTargetState.nextInChain).offset),
    (ulong)($reflect(WGPUColorTargetState.format).offset),
    (ulong)($reflect(WGPUColorTargetState.blend).offset),
    (ulong)($reflect(WGPUColorTargetState.writeMask).offset),
    (ulong)(WGPUColorWriteMask::size),
    (ulong)(WGPUColorWriteMask::alignment),
    (ulong)(WGPUCommandBuffer::size),
    (ulong)(WGPUCommandBuffer::alignment),
    (ulong)(WGPUCommandBufferDescriptor::size),
    (ulong)(WGPUCommandBufferDescriptor::alignment),
    (ulong)($reflect(WGPUCommandBufferDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUCommandBufferDescriptor.label).offset),
    (ulong)(WGPUCommandEncoder::size),
    (ulong)(WGPUCommandEncoder::alignment),
    (ulong)(WGPUCommandEncoderDescriptor::size),
    (ulong)(WGPUCommandEncoderDescriptor::alignment),
    (ulong)($reflect(WGPUCommandEncoderDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUCommandEncoderDescriptor.label).offset),
    (ulong)(WGPUCompareFunction::size),
    (ulong)(WGPUCompareFunction::alignment),
    (ulong)(WGPUCompositeAlphaMode::size),
    (ulong)(WGPUCompositeAlphaMode::alignment),
    (ulong)(WGPUConstantEntry::size),
    (ulong)(WGPUConstantEntry::alignment),
    (ulong)($reflect(WGPUConstantEntry.nextInChain).offset),
    (ulong)($reflect(WGPUConstantEntry.key).offset),
    (ulong)($reflect(WGPUConstantEntry.value).offset),
    (ulong)(WGPUCullMode::size),
    (ulong)(WGPUCullMode::alignment),
    (ulong)(WGPUDepthStencilState::size),
    (ulong)(WGPUDepthStencilState::alignment),
    (ulong)($reflect(WGPUDepthStencilState.nextInChain).offset),
    (ulong)($reflect(WGPUDepthStencilState.format).offset),
    (ulong)($reflect(WGPUDepthStencilState.depthWriteEnabled).offset),
    (ulong)($reflect(WGPUDepthStencilState.depthCompare).offset),
    (ulong)($reflect(WGPUDepthStencilState.stencilFront).offset),
    (ulong)($reflect(WGPUDepthStencilState.stencilBack).offset),
    (ulong)($reflect(WGPUDepthStencilState.stencilReadMask).offset),
    (ulong)($reflect(WGPUDepthStencilState.stencilWriteMask).offset),
    (ulong)($reflect(WGPUDepthStencilState.depthBias).offset),
    (ulong)($reflect(WGPUDepthStencilState.depthBiasSlopeScale).offset),
    (ulong)($reflect(WGPUDepthStencilState.depthBiasClamp).offset),
    (ulong)(WGPUDevice::size),
    (ulong)(WGPUDevice::alignment),
    (ulong)(WGPUDeviceDescriptor::size),
    (ulong)(WGPUDeviceDescriptor::alignment),
    (ulong)($reflect(WGPUDeviceDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.label).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.requiredFeatureCount).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.requiredFeatures).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.requiredLimits).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.defaultQueue).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.deviceLostCallbackInfo).offset),
    (ulong)($reflect(WGPUDeviceDescriptor.uncapturedErrorCallbackInfo).offset),
    (ulong)(WGPUDeviceLostCallbackInfo::size),
    (ulong)(WGPUDeviceLostCallbackInfo::alignment),
    (ulong)($reflect(WGPUDeviceLostCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPUDeviceLostCallbackInfo.mode).offset),
    (ulong)($reflect(WGPUDeviceLostCallbackInfo.callback).offset),
    (ulong)($reflect(WGPUDeviceLostCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPUDeviceLostCallbackInfo.userdata2).offset),
    (ulong)(WGPUDeviceLostReason::size),
    (ulong)(WGPUDeviceLostReason::alignment),
    (ulong)(WGPUErrorFilter::size),
    (ulong)(WGPUErrorFilter::alignment),
    (ulong)(WGPUErrorType::size),
    (ulong)(WGPUErrorType::alignment),
    (ulong)(WGPUExtent3D::size),
    (ulong)(WGPUExtent3D::alignment),
    (ulong)($reflect(WGPUExtent3D.width).offset),
    (ulong)($reflect(WGPUExtent3D.height).offset),
    (ulong)($reflect(WGPUExtent3D.depthOrArrayLayers).offset),
    (ulong)(WGPUFeatureLevel::size),
    (ulong)(WGPUFeatureLevel::alignment),
    (ulong)(WGPUFeatureName::size),
    (ulong)(WGPUFeatureName::alignment),
    (ulong)(WGPUFlags::size),
    (ulong)(WGPUFlags::alignment),
    (ulong)(WGPUFragmentState::size),
    (ulong)(WGPUFragmentState::alignment),
    (ulong)($reflect(WGPUFragmentState.nextInChain).offset),
    (ulong)($reflect(WGPUFragmentState.module_).offset),
    (ulong)($reflect(WGPUFragmentState.entryPoint).offset),
    (ulong)($reflect(WGPUFragmentState.constantCount).offset),
    (ulong)($reflect(WGPUFragmentState.constants).offset),
    (ulong)($reflect(WGPUFragmentState.targetCount).offset),
    (ulong)($reflect(WGPUFragmentState.targets).offset),
    (ulong)(WGPUFrontFace::size),
    (ulong)(WGPUFrontFace::alignment),
    (ulong)(WGPUFuture::size),
    (ulong)(WGPUFuture::alignment),
    (ulong)($reflect(WGPUFuture.id).offset),
    (ulong)(WGPUIndexFormat::size),
    (ulong)(WGPUIndexFormat::alignment),
    (ulong)(WGPUInstance::size),
    (ulong)(WGPUInstance::alignment),
    (ulong)(WGPUInstanceDescriptor::size),
    (ulong)(WGPUInstanceDescriptor::alignment),
    (ulong)($reflect(WGPUInstanceDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUInstanceDescriptor.requiredFeatureCount).offset),
    (ulong)($reflect(WGPUInstanceDescriptor.requiredFeatures).offset),
    (ulong)($reflect(WGPUInstanceDescriptor.requiredLimits).offset),
    (ulong)(WGPUInstanceFeatureName::size),
    (ulong)(WGPUInstanceFeatureName::alignment),
    (ulong)(WGPUInstanceLimits::size),
    (ulong)(WGPUInstanceLimits::alignment),
    (ulong)($reflect(WGPUInstanceLimits.nextInChain).offset),
    (ulong)($reflect(WGPUInstanceLimits.timedWaitAnyMaxCount).offset),
    (ulong)(WGPULimits::size),
    (ulong)(WGPULimits::alignment),
    (ulong)($reflect(WGPULimits.nextInChain).offset),
    (ulong)($reflect(WGPULimits.maxTextureDimension1D).offset),
    (ulong)($reflect(WGPULimits.maxTextureDimension2D).offset),
    (ulong)($reflect(WGPULimits.maxTextureDimension3D).offset),
    (ulong)($reflect(WGPULimits.maxTextureArrayLayers).offset),
    (ulong)($reflect(WGPULimits.maxBindGroups).offset),
    (ulong)($reflect(WGPULimits.maxBindGroupsPlusVertexBuffers).offset),
    (ulong)($reflect(WGPULimits.maxBindingsPerBindGroup).offset),
    (ulong)($reflect(WGPULimits.maxDynamicUniformBuffersPerPipelineLayout).offset),
    (ulong)($reflect(WGPULimits.maxDynamicStorageBuffersPerPipelineLayout).offset),
    (ulong)($reflect(WGPULimits.maxSampledTexturesPerShaderStage).offset),
    (ulong)($reflect(WGPULimits.maxSamplersPerShaderStage).offset),
    (ulong)($reflect(WGPULimits.maxStorageBuffersPerShaderStage).offset),
    (ulong)($reflect(WGPULimits.maxStorageTexturesPerShaderStage).offset),
    (ulong)($reflect(WGPULimits.maxUniformBuffersPerShaderStage).offset),
    (ulong)($reflect(WGPULimits.maxUniformBufferBindingSize).offset),
    (ulong)($reflect(WGPULimits.maxStorageBufferBindingSize).offset),
    (ulong)($reflect(WGPULimits.minUniformBufferOffsetAlignment).offset),
    (ulong)($reflect(WGPULimits.minStorageBufferOffsetAlignment).offset),
    (ulong)($reflect(WGPULimits.maxVertexBuffers).offset),
    (ulong)($reflect(WGPULimits.maxBufferSize).offset),
    (ulong)($reflect(WGPULimits.maxVertexAttributes).offset),
    (ulong)($reflect(WGPULimits.maxVertexBufferArrayStride).offset),
    (ulong)($reflect(WGPULimits.maxInterStageShaderVariables).offset),
    (ulong)($reflect(WGPULimits.maxColorAttachments).offset),
    (ulong)($reflect(WGPULimits.maxColorAttachmentBytesPerSample).offset),
    (ulong)($reflect(WGPULimits.maxComputeWorkgroupStorageSize).offset),
    (ulong)($reflect(WGPULimits.maxComputeInvocationsPerWorkgroup).offset),
    (ulong)($reflect(WGPULimits.maxComputeWorkgroupSizeX).offset),
    (ulong)($reflect(WGPULimits.maxComputeWorkgroupSizeY).offset),
    (ulong)($reflect(WGPULimits.maxComputeWorkgroupSizeZ).offset),
    (ulong)($reflect(WGPULimits.maxComputeWorkgroupsPerDimension).offset),
    (ulong)($reflect(WGPULimits.maxImmediateSize).offset),
    (ulong)(WGPULoadOp::size),
    (ulong)(WGPULoadOp::alignment),
    (ulong)(WGPUMapAsyncStatus::size),
    (ulong)(WGPUMapAsyncStatus::alignment),
    (ulong)(WGPUMapMode::size),
    (ulong)(WGPUMapMode::alignment),
    (ulong)(WGPUMultisampleState::size),
    (ulong)(WGPUMultisampleState::alignment),
    (ulong)($reflect(WGPUMultisampleState.nextInChain).offset),
    (ulong)($reflect(WGPUMultisampleState.count).offset),
    (ulong)($reflect(WGPUMultisampleState.mask).offset),
    (ulong)($reflect(WGPUMultisampleState.alphaToCoverageEnabled).offset),
    (ulong)(WGPUNativeLimits::size),
    (ulong)(WGPUNativeLimits::alignment),
    (ulong)($reflect(WGPUNativeLimits.chain).offset),
    (ulong)($reflect(WGPUNativeLimits.maxNonSamplerBindings).offset),
    (ulong)($reflect(WGPUNativeLimits.maxBindingArrayElementsPerShaderStage).offset),
    (ulong)($reflect(WGPUNativeLimits.maxBindingArraySamplerElementsPerShaderStage).offset),
    (ulong)($reflect(WGPUNativeLimits.maxMultiviewViewCount).offset),
    (ulong)(WGPUNativeSType::size),
    (ulong)(WGPUNativeSType::alignment),
    (ulong)(WGPUNativeSurfaceGetCurrentTextureStatus::size),
    (ulong)(WGPUNativeSurfaceGetCurrentTextureStatus::alignment),
    (ulong)(WGPUOptionalBool::size),
    (ulong)(WGPUOptionalBool::alignment),
    (ulong)(WGPUOrigin3D::size),
    (ulong)(WGPUOrigin3D::alignment),
    (ulong)($reflect(WGPUOrigin3D.x).offset),
    (ulong)($reflect(WGPUOrigin3D.y).offset),
    (ulong)($reflect(WGPUOrigin3D.z).offset),
    (ulong)(WGPUPassTimestampWrites::size),
    (ulong)(WGPUPassTimestampWrites::alignment),
    (ulong)($reflect(WGPUPassTimestampWrites.nextInChain).offset),
    (ulong)($reflect(WGPUPassTimestampWrites.querySet).offset),
    (ulong)($reflect(WGPUPassTimestampWrites.beginningOfPassWriteIndex).offset),
    (ulong)($reflect(WGPUPassTimestampWrites.endOfPassWriteIndex).offset),
    (ulong)(WGPUPipelineLayout::size),
    (ulong)(WGPUPipelineLayout::alignment),
    (ulong)(WGPUPipelineLayoutDescriptor::size),
    (ulong)(WGPUPipelineLayoutDescriptor::alignment),
    (ulong)($reflect(WGPUPipelineLayoutDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUPipelineLayoutDescriptor.label).offset),
    (ulong)($reflect(WGPUPipelineLayoutDescriptor.bindGroupLayoutCount).offset),
    (ulong)($reflect(WGPUPipelineLayoutDescriptor.bindGroupLayouts).offset),
    (ulong)($reflect(WGPUPipelineLayoutDescriptor.immediateSize).offset),
    (ulong)(WGPUPopErrorScopeCallbackInfo::size),
    (ulong)(WGPUPopErrorScopeCallbackInfo::alignment),
    (ulong)($reflect(WGPUPopErrorScopeCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPUPopErrorScopeCallbackInfo.mode).offset),
    (ulong)($reflect(WGPUPopErrorScopeCallbackInfo.callback).offset),
    (ulong)($reflect(WGPUPopErrorScopeCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPUPopErrorScopeCallbackInfo.userdata2).offset),
    (ulong)(WGPUPopErrorScopeStatus::size),
    (ulong)(WGPUPopErrorScopeStatus::alignment),
    (ulong)(WGPUPowerPreference::size),
    (ulong)(WGPUPowerPreference::alignment),
    (ulong)(WGPUPresentMode::size),
    (ulong)(WGPUPresentMode::alignment),
    (ulong)(WGPUPrimitiveState::size),
    (ulong)(WGPUPrimitiveState::alignment),
    (ulong)($reflect(WGPUPrimitiveState.nextInChain).offset),
    (ulong)($reflect(WGPUPrimitiveState.topology).offset),
    (ulong)($reflect(WGPUPrimitiveState.stripIndexFormat).offset),
    (ulong)($reflect(WGPUPrimitiveState.frontFace).offset),
    (ulong)($reflect(WGPUPrimitiveState.cullMode).offset),
    (ulong)($reflect(WGPUPrimitiveState.unclippedDepth).offset),
    (ulong)(WGPUPrimitiveTopology::size),
    (ulong)(WGPUPrimitiveTopology::alignment),
    (ulong)(WGPUQuerySet::size),
    (ulong)(WGPUQuerySet::alignment),
    (ulong)(WGPUQueue::size),
    (ulong)(WGPUQueue::alignment),
    (ulong)(WGPUQueueDescriptor::size),
    (ulong)(WGPUQueueDescriptor::alignment),
    (ulong)($reflect(WGPUQueueDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUQueueDescriptor.label).offset),
    (ulong)(WGPURenderPassColorAttachment::size),
    (ulong)(WGPURenderPassColorAttachment::alignment),
    (ulong)($reflect(WGPURenderPassColorAttachment.nextInChain).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.view).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.depthSlice).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.resolveTarget).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.loadOp).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.storeOp).offset),
    (ulong)($reflect(WGPURenderPassColorAttachment.clearValue).offset),
    (ulong)(WGPURenderPassDepthStencilAttachment::size),
    (ulong)(WGPURenderPassDepthStencilAttachment::alignment),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.nextInChain).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.view).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.depthLoadOp).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.depthStoreOp).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.depthClearValue).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.depthReadOnly).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.stencilLoadOp).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.stencilStoreOp).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.stencilClearValue).offset),
    (ulong)($reflect(WGPURenderPassDepthStencilAttachment.stencilReadOnly).offset),
    (ulong)(WGPURenderPassDescriptor::size),
    (ulong)(WGPURenderPassDescriptor::alignment),
    (ulong)($reflect(WGPURenderPassDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.label).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.colorAttachmentCount).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.colorAttachments).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.depthStencilAttachment).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.occlusionQuerySet).offset),
    (ulong)($reflect(WGPURenderPassDescriptor.timestampWrites).offset),
    (ulong)(WGPURenderPassEncoder::size),
    (ulong)(WGPURenderPassEncoder::alignment),
    (ulong)(WGPURenderPipeline::size),
    (ulong)(WGPURenderPipeline::alignment),
    (ulong)(WGPURenderPipelineDescriptor::size),
    (ulong)(WGPURenderPipelineDescriptor::alignment),
    (ulong)($reflect(WGPURenderPipelineDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.label).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.layout).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.vertex).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.primitive).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.depthStencil).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.multisample).offset),
    (ulong)($reflect(WGPURenderPipelineDescriptor.fragment).offset),
    (ulong)(WGPURequestAdapterCallbackInfo::size),
    (ulong)(WGPURequestAdapterCallbackInfo::alignment),
    (ulong)($reflect(WGPURequestAdapterCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPURequestAdapterCallbackInfo.mode).offset),
    (ulong)($reflect(WGPURequestAdapterCallbackInfo.callback).offset),
    (ulong)($reflect(WGPURequestAdapterCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPURequestAdapterCallbackInfo.userdata2).offset),
    (ulong)(WGPURequestAdapterOptions::size),
    (ulong)(WGPURequestAdapterOptions::alignment),
    (ulong)($reflect(WGPURequestAdapterOptions.nextInChain).offset),
    (ulong)($reflect(WGPURequestAdapterOptions.featureLevel).offset),
    (ulong)($reflect(WGPURequestAdapterOptions.powerPreference).offset),
    (ulong)($reflect(WGPURequestAdapterOptions.forceFallbackAdapter).offset),
    (ulong)($reflect(WGPURequestAdapterOptions.backendType).offset),
    (ulong)($reflect(WGPURequestAdapterOptions.compatibleSurface).offset),
    (ulong)(WGPURequestAdapterStatus::size),
    (ulong)(WGPURequestAdapterStatus::alignment),
    (ulong)(WGPURequestDeviceCallbackInfo::size),
    (ulong)(WGPURequestDeviceCallbackInfo::alignment),
    (ulong)($reflect(WGPURequestDeviceCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPURequestDeviceCallbackInfo.mode).offset),
    (ulong)($reflect(WGPURequestDeviceCallbackInfo.callback).offset),
    (ulong)($reflect(WGPURequestDeviceCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPURequestDeviceCallbackInfo.userdata2).offset),
    (ulong)(WGPURequestDeviceStatus::size),
    (ulong)(WGPURequestDeviceStatus::alignment),
    (ulong)(WGPUSType::size),
    (ulong)(WGPUSType::alignment),
    (ulong)(WGPUSampler::size),
    (ulong)(WGPUSampler::alignment),
    (ulong)(WGPUSamplerBindingLayout::size),
    (ulong)(WGPUSamplerBindingLayout::alignment),
    (ulong)($reflect(WGPUSamplerBindingLayout.nextInChain).offset),
    (ulong)($reflect(WGPUSamplerBindingLayout.type).offset),
    (ulong)(WGPUSamplerBindingType::size),
    (ulong)(WGPUSamplerBindingType::alignment),
    (ulong)(WGPUShaderModule::size),
    (ulong)(WGPUShaderModule::alignment),
    (ulong)(WGPUShaderModuleDescriptor::size),
    (ulong)(WGPUShaderModuleDescriptor::alignment),
    (ulong)($reflect(WGPUShaderModuleDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUShaderModuleDescriptor.label).offset),
    (ulong)(WGPUShaderSourceWGSL::size),
    (ulong)(WGPUShaderSourceWGSL::alignment),
    (ulong)($reflect(WGPUShaderSourceWGSL.chain).offset),
    (ulong)($reflect(WGPUShaderSourceWGSL.code).offset),
    (ulong)(WGPUShaderStage::size),
    (ulong)(WGPUShaderStage::alignment),
    (ulong)(WGPUStatus::size),
    (ulong)(WGPUStatus::alignment),
    (ulong)(WGPUStencilFaceState::size),
    (ulong)(WGPUStencilFaceState::alignment),
    (ulong)($reflect(WGPUStencilFaceState.compare).offset),
    (ulong)($reflect(WGPUStencilFaceState.failOp).offset),
    (ulong)($reflect(WGPUStencilFaceState.depthFailOp).offset),
    (ulong)($reflect(WGPUStencilFaceState.passOp).offset),
    (ulong)(WGPUStencilOperation::size),
    (ulong)(WGPUStencilOperation::alignment),
    (ulong)(WGPUStorageTextureAccess::size),
    (ulong)(WGPUStorageTextureAccess::alignment),
    (ulong)(WGPUStorageTextureBindingLayout::size),
    (ulong)(WGPUStorageTextureBindingLayout::alignment),
    (ulong)($reflect(WGPUStorageTextureBindingLayout.nextInChain).offset),
    (ulong)($reflect(WGPUStorageTextureBindingLayout.access).offset),
    (ulong)($reflect(WGPUStorageTextureBindingLayout.format).offset),
    (ulong)($reflect(WGPUStorageTextureBindingLayout.viewDimension).offset),
    (ulong)(WGPUStoreOp::size),
    (ulong)(WGPUStoreOp::alignment),
    (ulong)(WGPUStringView::size),
    (ulong)(WGPUStringView::alignment),
    (ulong)($reflect(WGPUStringView.data).offset),
    (ulong)($reflect(WGPUStringView.length).offset),
    (ulong)(WGPUSubmissionIndex::size),
    (ulong)(WGPUSubmissionIndex::alignment),
    (ulong)(WGPUSurface::size),
    (ulong)(WGPUSurface::alignment),
    (ulong)(WGPUSurfaceCapabilities::size),
    (ulong)(WGPUSurfaceCapabilities::alignment),
    (ulong)($reflect(WGPUSurfaceCapabilities.nextInChain).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.usages).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.formatCount).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.formats).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.presentModeCount).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.presentModes).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.alphaModeCount).offset),
    (ulong)($reflect(WGPUSurfaceCapabilities.alphaModes).offset),
    (ulong)(WGPUSurfaceConfiguration::size),
    (ulong)(WGPUSurfaceConfiguration::alignment),
    (ulong)($reflect(WGPUSurfaceConfiguration.nextInChain).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.device).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.format).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.usage).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.width).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.height).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.viewFormatCount).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.viewFormats).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.alphaMode).offset),
    (ulong)($reflect(WGPUSurfaceConfiguration.presentMode).offset),
    (ulong)(WGPUSurfaceDescriptor::size),
    (ulong)(WGPUSurfaceDescriptor::alignment),
    (ulong)($reflect(WGPUSurfaceDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUSurfaceDescriptor.label).offset),
    (ulong)(WGPUSurfaceGetCurrentTextureStatus::size),
    (ulong)(WGPUSurfaceGetCurrentTextureStatus::alignment),
    (ulong)(WGPUSurfaceSourceWindowsHWND::size),
    (ulong)(WGPUSurfaceSourceWindowsHWND::alignment),
    (ulong)($reflect(WGPUSurfaceSourceWindowsHWND.chain).offset),
    (ulong)($reflect(WGPUSurfaceSourceWindowsHWND.hinstance).offset),
    (ulong)($reflect(WGPUSurfaceSourceWindowsHWND.hwnd).offset),
    (ulong)(WGPUSurfaceTexture::size),
    (ulong)(WGPUSurfaceTexture::alignment),
    (ulong)($reflect(WGPUSurfaceTexture.nextInChain).offset),
    (ulong)($reflect(WGPUSurfaceTexture.texture).offset),
    (ulong)($reflect(WGPUSurfaceTexture.status).offset),
    (ulong)(WGPUTexelCopyBufferInfo::size),
    (ulong)(WGPUTexelCopyBufferInfo::alignment),
    (ulong)($reflect(WGPUTexelCopyBufferInfo.layout).offset),
    (ulong)($reflect(WGPUTexelCopyBufferInfo.buffer).offset),
    (ulong)(WGPUTexelCopyBufferLayout::size),
    (ulong)(WGPUTexelCopyBufferLayout::alignment),
    (ulong)($reflect(WGPUTexelCopyBufferLayout.offset).offset),
    (ulong)($reflect(WGPUTexelCopyBufferLayout.bytesPerRow).offset),
    (ulong)($reflect(WGPUTexelCopyBufferLayout.rowsPerImage).offset),
    (ulong)(WGPUTexelCopyTextureInfo::size),
    (ulong)(WGPUTexelCopyTextureInfo::alignment),
    (ulong)($reflect(WGPUTexelCopyTextureInfo.texture).offset),
    (ulong)($reflect(WGPUTexelCopyTextureInfo.mipLevel).offset),
    (ulong)($reflect(WGPUTexelCopyTextureInfo.origin).offset),
    (ulong)($reflect(WGPUTexelCopyTextureInfo.aspect).offset),
    (ulong)(WGPUTexture::size),
    (ulong)(WGPUTexture::alignment),
    (ulong)(WGPUTextureAspect::size),
    (ulong)(WGPUTextureAspect::alignment),
    (ulong)(WGPUTextureBindingLayout::size),
    (ulong)(WGPUTextureBindingLayout::alignment),
    (ulong)($reflect(WGPUTextureBindingLayout.nextInChain).offset),
    (ulong)($reflect(WGPUTextureBindingLayout.sampleType).offset),
    (ulong)($reflect(WGPUTextureBindingLayout.viewDimension).offset),
    (ulong)($reflect(WGPUTextureBindingLayout.multisampled).offset),
    (ulong)(WGPUTextureDescriptor::size),
    (ulong)(WGPUTextureDescriptor::alignment),
    (ulong)($reflect(WGPUTextureDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUTextureDescriptor.label).offset),
    (ulong)($reflect(WGPUTextureDescriptor.usage).offset),
    (ulong)($reflect(WGPUTextureDescriptor.dimension).offset),
    (ulong)($reflect(WGPUTextureDescriptor.size).offset),
    (ulong)($reflect(WGPUTextureDescriptor.format).offset),
    (ulong)($reflect(WGPUTextureDescriptor.mipLevelCount).offset),
    (ulong)($reflect(WGPUTextureDescriptor.sampleCount).offset),
    (ulong)($reflect(WGPUTextureDescriptor.viewFormatCount).offset),
    (ulong)($reflect(WGPUTextureDescriptor.viewFormats).offset),
    (ulong)(WGPUTextureDimension::size),
    (ulong)(WGPUTextureDimension::alignment),
    (ulong)(WGPUTextureFormat::size),
    (ulong)(WGPUTextureFormat::alignment),
    (ulong)(WGPUTextureSampleType::size),
    (ulong)(WGPUTextureSampleType::alignment),
    (ulong)(WGPUTextureUsage::size),
    (ulong)(WGPUTextureUsage::alignment),
    (ulong)(WGPUTextureView::size),
    (ulong)(WGPUTextureView::alignment),
    (ulong)(WGPUTextureViewDescriptor::size),
    (ulong)(WGPUTextureViewDescriptor::alignment),
    (ulong)($reflect(WGPUTextureViewDescriptor.nextInChain).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.label).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.format).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.dimension).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.baseMipLevel).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.mipLevelCount).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.baseArrayLayer).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.arrayLayerCount).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.aspect).offset),
    (ulong)($reflect(WGPUTextureViewDescriptor.usage).offset),
    (ulong)(WGPUTextureViewDimension::size),
    (ulong)(WGPUTextureViewDimension::alignment),
    (ulong)(WGPUUncapturedErrorCallbackInfo::size),
    (ulong)(WGPUUncapturedErrorCallbackInfo::alignment),
    (ulong)($reflect(WGPUUncapturedErrorCallbackInfo.nextInChain).offset),
    (ulong)($reflect(WGPUUncapturedErrorCallbackInfo.callback).offset),
    (ulong)($reflect(WGPUUncapturedErrorCallbackInfo.userdata1).offset),
    (ulong)($reflect(WGPUUncapturedErrorCallbackInfo.userdata2).offset),
    (ulong)(WGPUVertexAttribute::size),
    (ulong)(WGPUVertexAttribute::alignment),
    (ulong)($reflect(WGPUVertexAttribute.nextInChain).offset),
    (ulong)($reflect(WGPUVertexAttribute.format).offset),
    (ulong)($reflect(WGPUVertexAttribute.offset).offset),
    (ulong)($reflect(WGPUVertexAttribute.shaderLocation).offset),
    (ulong)(WGPUVertexBufferLayout::size),
    (ulong)(WGPUVertexBufferLayout::alignment),
    (ulong)($reflect(WGPUVertexBufferLayout.nextInChain).offset),
    (ulong)($reflect(WGPUVertexBufferLayout.stepMode).offset),
    (ulong)($reflect(WGPUVertexBufferLayout.arrayStride).offset),
    (ulong)($reflect(WGPUVertexBufferLayout.attributeCount).offset),
    (ulong)($reflect(WGPUVertexBufferLayout.attributes).offset),
    (ulong)(WGPUVertexFormat::size),
    (ulong)(WGPUVertexFormat::alignment),
    (ulong)(WGPUVertexState::size),
    (ulong)(WGPUVertexState::alignment),
    (ulong)($reflect(WGPUVertexState.nextInChain).offset),
    (ulong)($reflect(WGPUVertexState.module_).offset),
    (ulong)($reflect(WGPUVertexState.entryPoint).offset),
    (ulong)($reflect(WGPUVertexState.constantCount).offset),
    (ulong)($reflect(WGPUVertexState.constants).offset),
    (ulong)($reflect(WGPUVertexState.bufferCount).offset),
    (ulong)($reflect(WGPUVertexState.buffers).offset),
    (ulong)(WGPUVertexStepMode::size),
    (ulong)(WGPUVertexStepMode::alignment),
    (ulong)((ulong)raw::ADAPTER_TYPE_DISCRETE_GPU),
    (ulong)((ulong)raw::ADAPTER_TYPE_INTEGRATED_GPU),
    (ulong)((ulong)raw::ADAPTER_TYPE_CPU),
    (ulong)((ulong)raw::ADAPTER_TYPE_UNKNOWN),
    (ulong)((ulong)raw::ADAPTER_TYPE_FORCE32),
    (ulong)((ulong)raw::BACKEND_TYPE_UNDEFINED),
    (ulong)((ulong)raw::BACKEND_TYPE_NULL),
    (ulong)((ulong)raw::BACKEND_TYPE_WEB_GPU),
    (ulong)((ulong)raw::BACKEND_TYPE_D3_D11),
    (ulong)((ulong)raw::BACKEND_TYPE_D3_D12),
    (ulong)((ulong)raw::BACKEND_TYPE_METAL),
    (ulong)((ulong)raw::BACKEND_TYPE_VULKAN),
    (ulong)((ulong)raw::BACKEND_TYPE_OPEN_GL),
    (ulong)((ulong)raw::BACKEND_TYPE_OPEN_GLES),
    (ulong)((ulong)raw::BACKEND_TYPE_FORCE32),
    (ulong)((ulong)raw::BLEND_FACTOR_UNDEFINED),
    (ulong)((ulong)raw::BLEND_FACTOR_ZERO),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE),
    (ulong)((ulong)raw::BLEND_FACTOR_SRC),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_SRC),
    (ulong)((ulong)raw::BLEND_FACTOR_SRC_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_DST),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_DST),
    (ulong)((ulong)raw::BLEND_FACTOR_DST_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_DST_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_SRC_ALPHA_SATURATED),
    (ulong)((ulong)raw::BLEND_FACTOR_CONSTANT),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_CONSTANT),
    (ulong)((ulong)raw::BLEND_FACTOR_SRC1),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_SRC1),
    (ulong)((ulong)raw::BLEND_FACTOR_SRC1_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_ONE_MINUS_SRC1_ALPHA),
    (ulong)((ulong)raw::BLEND_FACTOR_FORCE32),
    (ulong)((ulong)raw::BLEND_OPERATION_UNDEFINED),
    (ulong)((ulong)raw::BLEND_OPERATION_ADD),
    (ulong)((ulong)raw::BLEND_OPERATION_SUBTRACT),
    (ulong)((ulong)raw::BLEND_OPERATION_REVERSE_SUBTRACT),
    (ulong)((ulong)raw::BLEND_OPERATION_MIN),
    (ulong)((ulong)raw::BLEND_OPERATION_MAX),
    (ulong)((ulong)raw::BLEND_OPERATION_FORCE32),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_BINDING_NOT_USED),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_UNDEFINED),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_UNIFORM),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_STORAGE),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_READ_ONLY_STORAGE),
    (ulong)((ulong)raw::BUFFER_BINDING_TYPE_FORCE32),
    (ulong)((ulong)raw::CALLBACK_MODE_WAIT_ANY_ONLY),
    (ulong)((ulong)raw::CALLBACK_MODE_ALLOW_PROCESS_EVENTS),
    (ulong)((ulong)raw::CALLBACK_MODE_ALLOW_SPONTANEOUS),
    (ulong)((ulong)raw::CALLBACK_MODE_FORCE32),
    (ulong)((ulong)raw::COMPARE_FUNCTION_UNDEFINED),
    (ulong)((ulong)raw::COMPARE_FUNCTION_NEVER),
    (ulong)((ulong)raw::COMPARE_FUNCTION_LESS),
    (ulong)((ulong)raw::COMPARE_FUNCTION_EQUAL),
    (ulong)((ulong)raw::COMPARE_FUNCTION_LESS_EQUAL),
    (ulong)((ulong)raw::COMPARE_FUNCTION_GREATER),
    (ulong)((ulong)raw::COMPARE_FUNCTION_NOT_EQUAL),
    (ulong)((ulong)raw::COMPARE_FUNCTION_GREATER_EQUAL),
    (ulong)((ulong)raw::COMPARE_FUNCTION_ALWAYS),
    (ulong)((ulong)raw::COMPARE_FUNCTION_FORCE32),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_AUTO),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_OPAQUE),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_PREMULTIPLIED),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_UNPREMULTIPLIED),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_INHERIT),
    (ulong)((ulong)raw::COMPOSITE_ALPHA_MODE_FORCE32),
    (ulong)((ulong)raw::CULL_MODE_UNDEFINED),
    (ulong)((ulong)raw::CULL_MODE_NONE),
    (ulong)((ulong)raw::CULL_MODE_FRONT),
    (ulong)((ulong)raw::CULL_MODE_BACK),
    (ulong)((ulong)raw::CULL_MODE_FORCE32),
    (ulong)((ulong)raw::DEVICE_LOST_REASON_UNKNOWN),
    (ulong)((ulong)raw::DEVICE_LOST_REASON_DESTROYED),
    (ulong)((ulong)raw::DEVICE_LOST_REASON_CALLBACK_CANCELLED),
    (ulong)((ulong)raw::DEVICE_LOST_REASON_FAILED_CREATION),
    (ulong)((ulong)raw::DEVICE_LOST_REASON_FORCE32),
    (ulong)((ulong)raw::ERROR_FILTER_VALIDATION),
    (ulong)((ulong)raw::ERROR_FILTER_OUT_OF_MEMORY),
    (ulong)((ulong)raw::ERROR_FILTER_INTERNAL),
    (ulong)((ulong)raw::ERROR_FILTER_FORCE32),
    (ulong)((ulong)raw::ERROR_TYPE_NO_ERROR),
    (ulong)((ulong)raw::ERROR_TYPE_VALIDATION),
    (ulong)((ulong)raw::ERROR_TYPE_OUT_OF_MEMORY),
    (ulong)((ulong)raw::ERROR_TYPE_INTERNAL),
    (ulong)((ulong)raw::ERROR_TYPE_UNKNOWN),
    (ulong)((ulong)raw::ERROR_TYPE_FORCE32),
    (ulong)((ulong)raw::FEATURE_LEVEL_UNDEFINED),
    (ulong)((ulong)raw::FEATURE_LEVEL_COMPATIBILITY),
    (ulong)((ulong)raw::FEATURE_LEVEL_CORE),
    (ulong)((ulong)raw::FEATURE_LEVEL_FORCE32),
    (ulong)((ulong)raw::FEATURE_NAME_CORE_FEATURES_AND_LIMITS),
    (ulong)((ulong)raw::FEATURE_NAME_DEPTH_CLIP_CONTROL),
    (ulong)((ulong)raw::FEATURE_NAME_DEPTH32_FLOAT_STENCIL8),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPRESSION_BC),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPRESSION_BC_SLICED3_D),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPRESSION_ETC2),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPRESSION_ASTC),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPRESSION_ASTC_SLICED3_D),
    (ulong)((ulong)raw::FEATURE_NAME_TIMESTAMP_QUERY),
    (ulong)((ulong)raw::FEATURE_NAME_INDIRECT_FIRST_INSTANCE),
    (ulong)((ulong)raw::FEATURE_NAME_SHADER_F16),
    (ulong)((ulong)raw::FEATURE_NAME_RG11_B10_UFLOAT_RENDERABLE),
    (ulong)((ulong)raw::FEATURE_NAME_BGRA8_UNORM_STORAGE),
    (ulong)((ulong)raw::FEATURE_NAME_FLOAT32_FILTERABLE),
    (ulong)((ulong)raw::FEATURE_NAME_FLOAT32_BLENDABLE),
    (ulong)((ulong)raw::FEATURE_NAME_CLIP_DISTANCES),
    (ulong)((ulong)raw::FEATURE_NAME_DUAL_SOURCE_BLENDING),
    (ulong)((ulong)raw::FEATURE_NAME_SUBGROUPS),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_FORMATS_TIER1),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_FORMATS_TIER2),
    (ulong)((ulong)raw::FEATURE_NAME_PRIMITIVE_INDEX),
    (ulong)((ulong)raw::FEATURE_NAME_TEXTURE_COMPONENT_SWIZZLE),
    (ulong)((ulong)raw::FEATURE_NAME_FORCE32),
    (ulong)((ulong)raw::FRONT_FACE_UNDEFINED),
    (ulong)((ulong)raw::FRONT_FACE_CCW),
    (ulong)((ulong)raw::FRONT_FACE_CW),
    (ulong)((ulong)raw::FRONT_FACE_FORCE32),
    (ulong)((ulong)raw::INDEX_FORMAT_UNDEFINED),
    (ulong)((ulong)raw::INDEX_FORMAT_UINT16),
    (ulong)((ulong)raw::INDEX_FORMAT_UINT32),
    (ulong)((ulong)raw::INDEX_FORMAT_FORCE32),
    (ulong)((ulong)raw::INSTANCE_FEATURE_NAME_TIMED_WAIT_ANY),
    (ulong)((ulong)raw::INSTANCE_FEATURE_NAME_SHADER_SOURCE_SPIRV),
    (ulong)((ulong)raw::INSTANCE_FEATURE_NAME_MULTIPLE_DEVICES_PER_ADAPTER),
    (ulong)((ulong)raw::INSTANCE_FEATURE_NAME_FORCE32),
    (ulong)((ulong)raw::LOAD_OP_UNDEFINED),
    (ulong)((ulong)raw::LOAD_OP_LOAD),
    (ulong)((ulong)raw::LOAD_OP_CLEAR),
    (ulong)((ulong)raw::LOAD_OP_FORCE32),
    (ulong)((ulong)raw::MAP_ASYNC_STATUS_SUCCESS),
    (ulong)((ulong)raw::MAP_ASYNC_STATUS_CALLBACK_CANCELLED),
    (ulong)((ulong)raw::MAP_ASYNC_STATUS_ERROR),
    (ulong)((ulong)raw::MAP_ASYNC_STATUS_ABORTED),
    (ulong)((ulong)raw::MAP_ASYNC_STATUS_FORCE32),
    (ulong)((ulong)raw::S_TYPE_DEVICE_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_NATIVE_LIMITS),
    (ulong)((ulong)raw::S_TYPE_SHADER_SOURCE_GLSL),
    (ulong)((ulong)raw::S_TYPE_INSTANCE_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_BIND_GROUP_ENTRY_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_BIND_GROUP_LAYOUT_ENTRY_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_QUERY_SET_DESCRIPTOR_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_SURFACE_CONFIGURATION_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_SWAP_CHAIN_PANEL),
    (ulong)((ulong)raw::S_TYPE_PRIMITIVE_STATE_EXTRAS),
    (ulong)((ulong)raw::S_TYPE_SAMPLER_DESCRIPTOR_EXTRAS),
    (ulong)((ulong)raw::NATIVE_S_TYPE_FORCE32),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_OCCLUDED),
    (ulong)((ulong)raw::NATIVE_SURFACE_GET_CURRENT_TEXTURE_STATUS_FORCE32),
    (ulong)((ulong)raw::OPTIONAL_BOOL_FALSE),
    (ulong)((ulong)raw::OPTIONAL_BOOL_TRUE),
    (ulong)((ulong)raw::OPTIONAL_BOOL_UNDEFINED),
    (ulong)((ulong)raw::OPTIONAL_BOOL_FORCE32),
    (ulong)((ulong)raw::POP_ERROR_SCOPE_STATUS_SUCCESS),
    (ulong)((ulong)raw::POP_ERROR_SCOPE_STATUS_CALLBACK_CANCELLED),
    (ulong)((ulong)raw::POP_ERROR_SCOPE_STATUS_ERROR),
    (ulong)((ulong)raw::POP_ERROR_SCOPE_STATUS_FORCE32),
    (ulong)((ulong)raw::POWER_PREFERENCE_UNDEFINED),
    (ulong)((ulong)raw::POWER_PREFERENCE_LOW_POWER),
    (ulong)((ulong)raw::POWER_PREFERENCE_HIGH_PERFORMANCE),
    (ulong)((ulong)raw::POWER_PREFERENCE_FORCE32),
    (ulong)((ulong)raw::PRESENT_MODE_UNDEFINED),
    (ulong)((ulong)raw::PRESENT_MODE_FIFO),
    (ulong)((ulong)raw::PRESENT_MODE_FIFO_RELAXED),
    (ulong)((ulong)raw::PRESENT_MODE_IMMEDIATE),
    (ulong)((ulong)raw::PRESENT_MODE_MAILBOX),
    (ulong)((ulong)raw::PRESENT_MODE_FORCE32),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_UNDEFINED),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_POINT_LIST),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_LINE_LIST),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_LINE_STRIP),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_TRIANGLE_LIST),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP),
    (ulong)((ulong)raw::PRIMITIVE_TOPOLOGY_FORCE32),
    (ulong)((ulong)raw::REQUEST_ADAPTER_STATUS_SUCCESS),
    (ulong)((ulong)raw::REQUEST_ADAPTER_STATUS_CALLBACK_CANCELLED),
    (ulong)((ulong)raw::REQUEST_ADAPTER_STATUS_UNAVAILABLE),
    (ulong)((ulong)raw::REQUEST_ADAPTER_STATUS_ERROR),
    (ulong)((ulong)raw::REQUEST_ADAPTER_STATUS_FORCE32),
    (ulong)((ulong)raw::REQUEST_DEVICE_STATUS_SUCCESS),
    (ulong)((ulong)raw::REQUEST_DEVICE_STATUS_CALLBACK_CANCELLED),
    (ulong)((ulong)raw::REQUEST_DEVICE_STATUS_ERROR),
    (ulong)((ulong)raw::REQUEST_DEVICE_STATUS_FORCE32),
    (ulong)((ulong)raw::S_TYPE_SHADER_SOURCE_SPIRV),
    (ulong)((ulong)raw::S_TYPE_SHADER_SOURCE_WGSL),
    (ulong)((ulong)raw::S_TYPE_RENDER_PASS_MAX_DRAW_COUNT),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_METAL_LAYER),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_WINDOWS_HWND),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_XLIB_WINDOW),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_WAYLAND_SURFACE),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_ANDROID_NATIVE_WINDOW),
    (ulong)((ulong)raw::S_TYPE_SURFACE_SOURCE_XCB_WINDOW),
    (ulong)((ulong)raw::S_TYPE_SURFACE_COLOR_MANAGEMENT),
    (ulong)((ulong)raw::S_TYPE_REQUEST_ADAPTER_WEB_XR_OPTIONS),
    (ulong)((ulong)raw::S_TYPE_TEXTURE_COMPONENT_SWIZZLE_DESCRIPTOR),
    (ulong)((ulong)raw::S_TYPE_EXTERNAL_TEXTURE_BINDING_LAYOUT),
    (ulong)((ulong)raw::S_TYPE_EXTERNAL_TEXTURE_BINDING_ENTRY),
    (ulong)((ulong)raw::S_TYPE_COMPATIBILITY_MODE_LIMITS),
    (ulong)((ulong)raw::S_TYPE_TEXTURE_BINDING_VIEW_DIMENSION),
    (ulong)((ulong)raw::S_TYPE_FORCE32),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_BINDING_NOT_USED),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_UNDEFINED),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_FILTERING),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_NON_FILTERING),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_COMPARISON),
    (ulong)((ulong)raw::SAMPLER_BINDING_TYPE_FORCE32),
    (ulong)((ulong)raw::STATUS_SUCCESS),
    (ulong)((ulong)raw::STATUS_ERROR),
    (ulong)((ulong)raw::STATUS_FORCE32),
    (ulong)((ulong)raw::STENCIL_OPERATION_UNDEFINED),
    (ulong)((ulong)raw::STENCIL_OPERATION_KEEP),
    (ulong)((ulong)raw::STENCIL_OPERATION_ZERO),
    (ulong)((ulong)raw::STENCIL_OPERATION_REPLACE),
    (ulong)((ulong)raw::STENCIL_OPERATION_INVERT),
    (ulong)((ulong)raw::STENCIL_OPERATION_INCREMENT_CLAMP),
    (ulong)((ulong)raw::STENCIL_OPERATION_DECREMENT_CLAMP),
    (ulong)((ulong)raw::STENCIL_OPERATION_INCREMENT_WRAP),
    (ulong)((ulong)raw::STENCIL_OPERATION_DECREMENT_WRAP),
    (ulong)((ulong)raw::STENCIL_OPERATION_FORCE32),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_BINDING_NOT_USED),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_UNDEFINED),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_WRITE_ONLY),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_READ_ONLY),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_READ_WRITE),
    (ulong)((ulong)raw::STORAGE_TEXTURE_ACCESS_FORCE32),
    (ulong)((ulong)raw::STORE_OP_UNDEFINED),
    (ulong)((ulong)raw::STORE_OP_STORE),
    (ulong)((ulong)raw::STORE_OP_DISCARD),
    (ulong)((ulong)raw::STORE_OP_FORCE32),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_OPTIMAL),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_SUBOPTIMAL),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_TIMEOUT),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_OUTDATED),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_LOST),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_ERROR),
    (ulong)((ulong)raw::SURFACE_GET_CURRENT_TEXTURE_STATUS_FORCE32),
    (ulong)((ulong)raw::TEXTURE_ASPECT_UNDEFINED),
    (ulong)((ulong)raw::TEXTURE_ASPECT_ALL),
    (ulong)((ulong)raw::TEXTURE_ASPECT_STENCIL_ONLY),
    (ulong)((ulong)raw::TEXTURE_ASPECT_DEPTH_ONLY),
    (ulong)((ulong)raw::TEXTURE_ASPECT_FORCE32),
    (ulong)((ulong)raw::TEXTURE_DIMENSION_UNDEFINED),
    (ulong)((ulong)raw::TEXTURE_DIMENSION_1_D),
    (ulong)((ulong)raw::TEXTURE_DIMENSION_2_D),
    (ulong)((ulong)raw::TEXTURE_DIMENSION_3_D),
    (ulong)((ulong)raw::TEXTURE_DIMENSION_FORCE32),
    (ulong)((ulong)raw::TEXTURE_FORMAT_UNDEFINED),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R8_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R8_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R8_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R16_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R16_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R16_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R16_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R16_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG8_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG8_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG8_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R32_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R32_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_R32_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG16_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG16_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG16_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG16_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG16_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA8_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA8_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA8_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BGRA8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BGRA8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGB10_A2_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGB10_A2_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG11_B10_UFLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGB9_E5_UFLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG32_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG32_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RG32_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA16_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA16_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA16_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA16_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA16_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA32_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA32_UINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_RGBA32_SINT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_STENCIL8),
    (ulong)((ulong)raw::TEXTURE_FORMAT_DEPTH16_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_DEPTH24_PLUS),
    (ulong)((ulong)raw::TEXTURE_FORMAT_DEPTH24_PLUS_STENCIL8),
    (ulong)((ulong)raw::TEXTURE_FORMAT_DEPTH32_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_DEPTH32_FLOAT_STENCIL8),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC1_RGBA_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC1_RGBA_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC2_RGBA_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC2_RGBA_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC3_RGBA_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC3_RGBA_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC4_R_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC4_R_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC5_RG_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC5_RG_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC6_HRGB_UFLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC6_HRGB_FLOAT),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC7_RGBA_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_BC7_RGBA_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGB8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGB8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGB8_A1_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGB8_A1_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGBA8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ETC2_RGBA8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_EACR11_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_EACR11_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_EACRG11_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_EACRG11_SNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC4X4_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC4X4_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC5X4_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC5X4_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC5X5_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC5X5_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC6X5_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC6X5_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC6X6_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC6X6_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X5_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X5_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X6_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X6_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC8X8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X5_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X5_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X6_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X6_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X8_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X8_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X10_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC10X10_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC12X10_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC12X10_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC12X12_UNORM),
    (ulong)((ulong)raw::TEXTURE_FORMAT_ASTC12X12_UNORM_SRGB),
    (ulong)((ulong)raw::TEXTURE_FORMAT_FORCE32),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_BINDING_NOT_USED),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_UNDEFINED),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_FLOAT),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_UNFILTERABLE_FLOAT),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_DEPTH),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_SINT),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_UINT),
    (ulong)((ulong)raw::TEXTURE_SAMPLE_TYPE_FORCE32),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_UNDEFINED),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_1_D),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_2_D),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_2_D_ARRAY),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_CUBE),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_CUBE_ARRAY),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_3_D),
    (ulong)((ulong)raw::TEXTURE_VIEW_DIMENSION_FORCE32),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT8),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT8X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT8X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT8),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT8X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT8X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM8),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM8X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM8X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM8),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM8X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM8X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT16),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT16X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT16X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT16),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT16X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT16X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM16),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM16X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM16X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM16),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM16X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_SNORM16X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT16),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT16X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT16X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT32),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT32X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT32X3),
    (ulong)((ulong)raw::VERTEX_FORMAT_FLOAT32X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT32),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT32X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT32X3),
    (ulong)((ulong)raw::VERTEX_FORMAT_UINT32X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT32),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT32X2),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT32X3),
    (ulong)((ulong)raw::VERTEX_FORMAT_SINT32X4),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM10_10_10_2),
    (ulong)((ulong)raw::VERTEX_FORMAT_UNORM8X4_BGRA),
    (ulong)((ulong)raw::VERTEX_FORMAT_FORCE32),
    (ulong)((ulong)raw::VERTEX_STEP_MODE_UNDEFINED),
    (ulong)((ulong)raw::VERTEX_STEP_MODE_VERTEX),
    (ulong)((ulong)raw::VERTEX_STEP_MODE_INSTANCE),
    (ulong)((ulong)raw::VERTEX_STEP_MODE_FORCE32),
};
const String[] LABELS = {
"WGPUAdapter.size",
"WGPUAdapter.alignment",
"WGPUAdapterInfo.size",
"WGPUAdapterInfo.alignment",
"WGPUAdapterInfo.nextInChain",
"WGPUAdapterInfo.vendor",
"WGPUAdapterInfo.architecture",
"WGPUAdapterInfo.device",
"WGPUAdapterInfo.description",
"WGPUAdapterInfo.backendType",
"WGPUAdapterInfo.adapterType",
"WGPUAdapterInfo.vendorID",
"WGPUAdapterInfo.deviceID",
"WGPUAdapterInfo.subgroupMinSize",
"WGPUAdapterInfo.subgroupMaxSize",
"WGPUAdapterType.size",
"WGPUAdapterType.alignment",
"WGPUBackendType.size",
"WGPUBackendType.alignment",
"WGPUBindGroup.size",
"WGPUBindGroup.alignment",
"WGPUBindGroupDescriptor.size",
"WGPUBindGroupDescriptor.alignment",
"WGPUBindGroupDescriptor.nextInChain",
"WGPUBindGroupDescriptor.label",
"WGPUBindGroupDescriptor.layout",
"WGPUBindGroupDescriptor.entryCount",
"WGPUBindGroupDescriptor.entries",
"WGPUBindGroupEntry.size",
"WGPUBindGroupEntry.alignment",
"WGPUBindGroupEntry.nextInChain",
"WGPUBindGroupEntry.binding",
"WGPUBindGroupEntry.buffer",
"WGPUBindGroupEntry.offset",
"WGPUBindGroupEntry.size",
"WGPUBindGroupEntry.sampler",
"WGPUBindGroupEntry.textureView",
"WGPUBindGroupLayout.size",
"WGPUBindGroupLayout.alignment",
"WGPUBindGroupLayoutDescriptor.size",
"WGPUBindGroupLayoutDescriptor.alignment",
"WGPUBindGroupLayoutDescriptor.nextInChain",
"WGPUBindGroupLayoutDescriptor.label",
"WGPUBindGroupLayoutDescriptor.entryCount",
"WGPUBindGroupLayoutDescriptor.entries",
"WGPUBindGroupLayoutEntry.size",
"WGPUBindGroupLayoutEntry.alignment",
"WGPUBindGroupLayoutEntry.nextInChain",
"WGPUBindGroupLayoutEntry.binding",
"WGPUBindGroupLayoutEntry.visibility",
"WGPUBindGroupLayoutEntry.bindingArraySize",
"WGPUBindGroupLayoutEntry.buffer",
"WGPUBindGroupLayoutEntry.sampler",
"WGPUBindGroupLayoutEntry.texture",
"WGPUBindGroupLayoutEntry.storageTexture",
"WGPUBlendComponent.size",
"WGPUBlendComponent.alignment",
"WGPUBlendComponent.operation",
"WGPUBlendComponent.srcFactor",
"WGPUBlendComponent.dstFactor",
"WGPUBlendFactor.size",
"WGPUBlendFactor.alignment",
"WGPUBlendOperation.size",
"WGPUBlendOperation.alignment",
"WGPUBlendState.size",
"WGPUBlendState.alignment",
"WGPUBlendState.color",
"WGPUBlendState.alpha",
"WGPUBool.size",
"WGPUBool.alignment",
"WGPUBuffer.size",
"WGPUBuffer.alignment",
"WGPUBufferBindingLayout.size",
"WGPUBufferBindingLayout.alignment",
"WGPUBufferBindingLayout.nextInChain",
"WGPUBufferBindingLayout.type",
"WGPUBufferBindingLayout.hasDynamicOffset",
"WGPUBufferBindingLayout.minBindingSize",
"WGPUBufferBindingType.size",
"WGPUBufferBindingType.alignment",
"WGPUBufferDescriptor.size",
"WGPUBufferDescriptor.alignment",
"WGPUBufferDescriptor.nextInChain",
"WGPUBufferDescriptor.label",
"WGPUBufferDescriptor.usage",
"WGPUBufferDescriptor.size",
"WGPUBufferDescriptor.mappedAtCreation",
"WGPUBufferMapCallbackInfo.size",
"WGPUBufferMapCallbackInfo.alignment",
"WGPUBufferMapCallbackInfo.nextInChain",
"WGPUBufferMapCallbackInfo.mode",
"WGPUBufferMapCallbackInfo.callback",
"WGPUBufferMapCallbackInfo.userdata1",
"WGPUBufferMapCallbackInfo.userdata2",
"WGPUBufferUsage.size",
"WGPUBufferUsage.alignment",
"WGPUCallbackMode.size",
"WGPUCallbackMode.alignment",
"WGPUChainedStruct.size",
"WGPUChainedStruct.alignment",
"WGPUChainedStruct.next",
"WGPUChainedStruct.sType",
"WGPUColor.size",
"WGPUColor.alignment",
"WGPUColor.r",
"WGPUColor.g",
"WGPUColor.b",
"WGPUColor.a",
"WGPUColorTargetState.size",
"WGPUColorTargetState.alignment",
"WGPUColorTargetState.nextInChain",
"WGPUColorTargetState.format",
"WGPUColorTargetState.blend",
"WGPUColorTargetState.writeMask",
"WGPUColorWriteMask.size",
"WGPUColorWriteMask.alignment",
"WGPUCommandBuffer.size",
"WGPUCommandBuffer.alignment",
"WGPUCommandBufferDescriptor.size",
"WGPUCommandBufferDescriptor.alignment",
"WGPUCommandBufferDescriptor.nextInChain",
"WGPUCommandBufferDescriptor.label",
"WGPUCommandEncoder.size",
"WGPUCommandEncoder.alignment",
"WGPUCommandEncoderDescriptor.size",
"WGPUCommandEncoderDescriptor.alignment",
"WGPUCommandEncoderDescriptor.nextInChain",
"WGPUCommandEncoderDescriptor.label",
"WGPUCompareFunction.size",
"WGPUCompareFunction.alignment",
"WGPUCompositeAlphaMode.size",
"WGPUCompositeAlphaMode.alignment",
"WGPUConstantEntry.size",
"WGPUConstantEntry.alignment",
"WGPUConstantEntry.nextInChain",
"WGPUConstantEntry.key",
"WGPUConstantEntry.value",
"WGPUCullMode.size",
"WGPUCullMode.alignment",
"WGPUDepthStencilState.size",
"WGPUDepthStencilState.alignment",
"WGPUDepthStencilState.nextInChain",
"WGPUDepthStencilState.format",
"WGPUDepthStencilState.depthWriteEnabled",
"WGPUDepthStencilState.depthCompare",
"WGPUDepthStencilState.stencilFront",
"WGPUDepthStencilState.stencilBack",
"WGPUDepthStencilState.stencilReadMask",
"WGPUDepthStencilState.stencilWriteMask",
"WGPUDepthStencilState.depthBias",
"WGPUDepthStencilState.depthBiasSlopeScale",
"WGPUDepthStencilState.depthBiasClamp",
"WGPUDevice.size",
"WGPUDevice.alignment",
"WGPUDeviceDescriptor.size",
"WGPUDeviceDescriptor.alignment",
"WGPUDeviceDescriptor.nextInChain",
"WGPUDeviceDescriptor.label",
"WGPUDeviceDescriptor.requiredFeatureCount",
"WGPUDeviceDescriptor.requiredFeatures",
"WGPUDeviceDescriptor.requiredLimits",
"WGPUDeviceDescriptor.defaultQueue",
"WGPUDeviceDescriptor.deviceLostCallbackInfo",
"WGPUDeviceDescriptor.uncapturedErrorCallbackInfo",
"WGPUDeviceLostCallbackInfo.size",
"WGPUDeviceLostCallbackInfo.alignment",
"WGPUDeviceLostCallbackInfo.nextInChain",
"WGPUDeviceLostCallbackInfo.mode",
"WGPUDeviceLostCallbackInfo.callback",
"WGPUDeviceLostCallbackInfo.userdata1",
"WGPUDeviceLostCallbackInfo.userdata2",
"WGPUDeviceLostReason.size",
"WGPUDeviceLostReason.alignment",
"WGPUErrorFilter.size",
"WGPUErrorFilter.alignment",
"WGPUErrorType.size",
"WGPUErrorType.alignment",
"WGPUExtent3D.size",
"WGPUExtent3D.alignment",
"WGPUExtent3D.width",
"WGPUExtent3D.height",
"WGPUExtent3D.depthOrArrayLayers",
"WGPUFeatureLevel.size",
"WGPUFeatureLevel.alignment",
"WGPUFeatureName.size",
"WGPUFeatureName.alignment",
"WGPUFlags.size",
"WGPUFlags.alignment",
"WGPUFragmentState.size",
"WGPUFragmentState.alignment",
"WGPUFragmentState.nextInChain",
"WGPUFragmentState.module",
"WGPUFragmentState.entryPoint",
"WGPUFragmentState.constantCount",
"WGPUFragmentState.constants",
"WGPUFragmentState.targetCount",
"WGPUFragmentState.targets",
"WGPUFrontFace.size",
"WGPUFrontFace.alignment",
"WGPUFuture.size",
"WGPUFuture.alignment",
"WGPUFuture.id",
"WGPUIndexFormat.size",
"WGPUIndexFormat.alignment",
"WGPUInstance.size",
"WGPUInstance.alignment",
"WGPUInstanceDescriptor.size",
"WGPUInstanceDescriptor.alignment",
"WGPUInstanceDescriptor.nextInChain",
"WGPUInstanceDescriptor.requiredFeatureCount",
"WGPUInstanceDescriptor.requiredFeatures",
"WGPUInstanceDescriptor.requiredLimits",
"WGPUInstanceFeatureName.size",
"WGPUInstanceFeatureName.alignment",
"WGPUInstanceLimits.size",
"WGPUInstanceLimits.alignment",
"WGPUInstanceLimits.nextInChain",
"WGPUInstanceLimits.timedWaitAnyMaxCount",
"WGPULimits.size",
"WGPULimits.alignment",
"WGPULimits.nextInChain",
"WGPULimits.maxTextureDimension1D",
"WGPULimits.maxTextureDimension2D",
"WGPULimits.maxTextureDimension3D",
"WGPULimits.maxTextureArrayLayers",
"WGPULimits.maxBindGroups",
"WGPULimits.maxBindGroupsPlusVertexBuffers",
"WGPULimits.maxBindingsPerBindGroup",
"WGPULimits.maxDynamicUniformBuffersPerPipelineLayout",
"WGPULimits.maxDynamicStorageBuffersPerPipelineLayout",
"WGPULimits.maxSampledTexturesPerShaderStage",
"WGPULimits.maxSamplersPerShaderStage",
"WGPULimits.maxStorageBuffersPerShaderStage",
"WGPULimits.maxStorageTexturesPerShaderStage",
"WGPULimits.maxUniformBuffersPerShaderStage",
"WGPULimits.maxUniformBufferBindingSize",
"WGPULimits.maxStorageBufferBindingSize",
"WGPULimits.minUniformBufferOffsetAlignment",
"WGPULimits.minStorageBufferOffsetAlignment",
"WGPULimits.maxVertexBuffers",
"WGPULimits.maxBufferSize",
"WGPULimits.maxVertexAttributes",
"WGPULimits.maxVertexBufferArrayStride",
"WGPULimits.maxInterStageShaderVariables",
"WGPULimits.maxColorAttachments",
"WGPULimits.maxColorAttachmentBytesPerSample",
"WGPULimits.maxComputeWorkgroupStorageSize",
"WGPULimits.maxComputeInvocationsPerWorkgroup",
"WGPULimits.maxComputeWorkgroupSizeX",
"WGPULimits.maxComputeWorkgroupSizeY",
"WGPULimits.maxComputeWorkgroupSizeZ",
"WGPULimits.maxComputeWorkgroupsPerDimension",
"WGPULimits.maxImmediateSize",
"WGPULoadOp.size",
"WGPULoadOp.alignment",
"WGPUMapAsyncStatus.size",
"WGPUMapAsyncStatus.alignment",
"WGPUMapMode.size",
"WGPUMapMode.alignment",
"WGPUMultisampleState.size",
"WGPUMultisampleState.alignment",
"WGPUMultisampleState.nextInChain",
"WGPUMultisampleState.count",
"WGPUMultisampleState.mask",
"WGPUMultisampleState.alphaToCoverageEnabled",
"WGPUNativeLimits.size",
"WGPUNativeLimits.alignment",
"WGPUNativeLimits.chain",
"WGPUNativeLimits.maxNonSamplerBindings",
"WGPUNativeLimits.maxBindingArrayElementsPerShaderStage",
"WGPUNativeLimits.maxBindingArraySamplerElementsPerShaderStage",
"WGPUNativeLimits.maxMultiviewViewCount",
"WGPUNativeSType.size",
"WGPUNativeSType.alignment",
"WGPUNativeSurfaceGetCurrentTextureStatus.size",
"WGPUNativeSurfaceGetCurrentTextureStatus.alignment",
"WGPUOptionalBool.size",
"WGPUOptionalBool.alignment",
"WGPUOrigin3D.size",
"WGPUOrigin3D.alignment",
"WGPUOrigin3D.x",
"WGPUOrigin3D.y",
"WGPUOrigin3D.z",
"WGPUPassTimestampWrites.size",
"WGPUPassTimestampWrites.alignment",
"WGPUPassTimestampWrites.nextInChain",
"WGPUPassTimestampWrites.querySet",
"WGPUPassTimestampWrites.beginningOfPassWriteIndex",
"WGPUPassTimestampWrites.endOfPassWriteIndex",
"WGPUPipelineLayout.size",
"WGPUPipelineLayout.alignment",
"WGPUPipelineLayoutDescriptor.size",
"WGPUPipelineLayoutDescriptor.alignment",
"WGPUPipelineLayoutDescriptor.nextInChain",
"WGPUPipelineLayoutDescriptor.label",
"WGPUPipelineLayoutDescriptor.bindGroupLayoutCount",
"WGPUPipelineLayoutDescriptor.bindGroupLayouts",
"WGPUPipelineLayoutDescriptor.immediateSize",
"WGPUPopErrorScopeCallbackInfo.size",
"WGPUPopErrorScopeCallbackInfo.alignment",
"WGPUPopErrorScopeCallbackInfo.nextInChain",
"WGPUPopErrorScopeCallbackInfo.mode",
"WGPUPopErrorScopeCallbackInfo.callback",
"WGPUPopErrorScopeCallbackInfo.userdata1",
"WGPUPopErrorScopeCallbackInfo.userdata2",
"WGPUPopErrorScopeStatus.size",
"WGPUPopErrorScopeStatus.alignment",
"WGPUPowerPreference.size",
"WGPUPowerPreference.alignment",
"WGPUPresentMode.size",
"WGPUPresentMode.alignment",
"WGPUPrimitiveState.size",
"WGPUPrimitiveState.alignment",
"WGPUPrimitiveState.nextInChain",
"WGPUPrimitiveState.topology",
"WGPUPrimitiveState.stripIndexFormat",
"WGPUPrimitiveState.frontFace",
"WGPUPrimitiveState.cullMode",
"WGPUPrimitiveState.unclippedDepth",
"WGPUPrimitiveTopology.size",
"WGPUPrimitiveTopology.alignment",
"WGPUQuerySet.size",
"WGPUQuerySet.alignment",
"WGPUQueue.size",
"WGPUQueue.alignment",
"WGPUQueueDescriptor.size",
"WGPUQueueDescriptor.alignment",
"WGPUQueueDescriptor.nextInChain",
"WGPUQueueDescriptor.label",
"WGPURenderPassColorAttachment.size",
"WGPURenderPassColorAttachment.alignment",
"WGPURenderPassColorAttachment.nextInChain",
"WGPURenderPassColorAttachment.view",
"WGPURenderPassColorAttachment.depthSlice",
"WGPURenderPassColorAttachment.resolveTarget",
"WGPURenderPassColorAttachment.loadOp",
"WGPURenderPassColorAttachment.storeOp",
"WGPURenderPassColorAttachment.clearValue",
"WGPURenderPassDepthStencilAttachment.size",
"WGPURenderPassDepthStencilAttachment.alignment",
"WGPURenderPassDepthStencilAttachment.nextInChain",
"WGPURenderPassDepthStencilAttachment.view",
"WGPURenderPassDepthStencilAttachment.depthLoadOp",
"WGPURenderPassDepthStencilAttachment.depthStoreOp",
"WGPURenderPassDepthStencilAttachment.depthClearValue",
"WGPURenderPassDepthStencilAttachment.depthReadOnly",
"WGPURenderPassDepthStencilAttachment.stencilLoadOp",
"WGPURenderPassDepthStencilAttachment.stencilStoreOp",
"WGPURenderPassDepthStencilAttachment.stencilClearValue",
"WGPURenderPassDepthStencilAttachment.stencilReadOnly",
"WGPURenderPassDescriptor.size",
"WGPURenderPassDescriptor.alignment",
"WGPURenderPassDescriptor.nextInChain",
"WGPURenderPassDescriptor.label",
"WGPURenderPassDescriptor.colorAttachmentCount",
"WGPURenderPassDescriptor.colorAttachments",
"WGPURenderPassDescriptor.depthStencilAttachment",
"WGPURenderPassDescriptor.occlusionQuerySet",
"WGPURenderPassDescriptor.timestampWrites",
"WGPURenderPassEncoder.size",
"WGPURenderPassEncoder.alignment",
"WGPURenderPipeline.size",
"WGPURenderPipeline.alignment",
"WGPURenderPipelineDescriptor.size",
"WGPURenderPipelineDescriptor.alignment",
"WGPURenderPipelineDescriptor.nextInChain",
"WGPURenderPipelineDescriptor.label",
"WGPURenderPipelineDescriptor.layout",
"WGPURenderPipelineDescriptor.vertex",
"WGPURenderPipelineDescriptor.primitive",
"WGPURenderPipelineDescriptor.depthStencil",
"WGPURenderPipelineDescriptor.multisample",
"WGPURenderPipelineDescriptor.fragment",
"WGPURequestAdapterCallbackInfo.size",
"WGPURequestAdapterCallbackInfo.alignment",
"WGPURequestAdapterCallbackInfo.nextInChain",
"WGPURequestAdapterCallbackInfo.mode",
"WGPURequestAdapterCallbackInfo.callback",
"WGPURequestAdapterCallbackInfo.userdata1",
"WGPURequestAdapterCallbackInfo.userdata2",
"WGPURequestAdapterOptions.size",
"WGPURequestAdapterOptions.alignment",
"WGPURequestAdapterOptions.nextInChain",
"WGPURequestAdapterOptions.featureLevel",
"WGPURequestAdapterOptions.powerPreference",
"WGPURequestAdapterOptions.forceFallbackAdapter",
"WGPURequestAdapterOptions.backendType",
"WGPURequestAdapterOptions.compatibleSurface",
"WGPURequestAdapterStatus.size",
"WGPURequestAdapterStatus.alignment",
"WGPURequestDeviceCallbackInfo.size",
"WGPURequestDeviceCallbackInfo.alignment",
"WGPURequestDeviceCallbackInfo.nextInChain",
"WGPURequestDeviceCallbackInfo.mode",
"WGPURequestDeviceCallbackInfo.callback",
"WGPURequestDeviceCallbackInfo.userdata1",
"WGPURequestDeviceCallbackInfo.userdata2",
"WGPURequestDeviceStatus.size",
"WGPURequestDeviceStatus.alignment",
"WGPUSType.size",
"WGPUSType.alignment",
"WGPUSampler.size",
"WGPUSampler.alignment",
"WGPUSamplerBindingLayout.size",
"WGPUSamplerBindingLayout.alignment",
"WGPUSamplerBindingLayout.nextInChain",
"WGPUSamplerBindingLayout.type",
"WGPUSamplerBindingType.size",
"WGPUSamplerBindingType.alignment",
"WGPUShaderModule.size",
"WGPUShaderModule.alignment",
"WGPUShaderModuleDescriptor.size",
"WGPUShaderModuleDescriptor.alignment",
"WGPUShaderModuleDescriptor.nextInChain",
"WGPUShaderModuleDescriptor.label",
"WGPUShaderSourceWGSL.size",
"WGPUShaderSourceWGSL.alignment",
"WGPUShaderSourceWGSL.chain",
"WGPUShaderSourceWGSL.code",
"WGPUShaderStage.size",
"WGPUShaderStage.alignment",
"WGPUStatus.size",
"WGPUStatus.alignment",
"WGPUStencilFaceState.size",
"WGPUStencilFaceState.alignment",
"WGPUStencilFaceState.compare",
"WGPUStencilFaceState.failOp",
"WGPUStencilFaceState.depthFailOp",
"WGPUStencilFaceState.passOp",
"WGPUStencilOperation.size",
"WGPUStencilOperation.alignment",
"WGPUStorageTextureAccess.size",
"WGPUStorageTextureAccess.alignment",
"WGPUStorageTextureBindingLayout.size",
"WGPUStorageTextureBindingLayout.alignment",
"WGPUStorageTextureBindingLayout.nextInChain",
"WGPUStorageTextureBindingLayout.access",
"WGPUStorageTextureBindingLayout.format",
"WGPUStorageTextureBindingLayout.viewDimension",
"WGPUStoreOp.size",
"WGPUStoreOp.alignment",
"WGPUStringView.size",
"WGPUStringView.alignment",
"WGPUStringView.data",
"WGPUStringView.length",
"WGPUSubmissionIndex.size",
"WGPUSubmissionIndex.alignment",
"WGPUSurface.size",
"WGPUSurface.alignment",
"WGPUSurfaceCapabilities.size",
"WGPUSurfaceCapabilities.alignment",
"WGPUSurfaceCapabilities.nextInChain",
"WGPUSurfaceCapabilities.usages",
"WGPUSurfaceCapabilities.formatCount",
"WGPUSurfaceCapabilities.formats",
"WGPUSurfaceCapabilities.presentModeCount",
"WGPUSurfaceCapabilities.presentModes",
"WGPUSurfaceCapabilities.alphaModeCount",
"WGPUSurfaceCapabilities.alphaModes",
"WGPUSurfaceConfiguration.size",
"WGPUSurfaceConfiguration.alignment",
"WGPUSurfaceConfiguration.nextInChain",
"WGPUSurfaceConfiguration.device",
"WGPUSurfaceConfiguration.format",
"WGPUSurfaceConfiguration.usage",
"WGPUSurfaceConfiguration.width",
"WGPUSurfaceConfiguration.height",
"WGPUSurfaceConfiguration.viewFormatCount",
"WGPUSurfaceConfiguration.viewFormats",
"WGPUSurfaceConfiguration.alphaMode",
"WGPUSurfaceConfiguration.presentMode",
"WGPUSurfaceDescriptor.size",
"WGPUSurfaceDescriptor.alignment",
"WGPUSurfaceDescriptor.nextInChain",
"WGPUSurfaceDescriptor.label",
"WGPUSurfaceGetCurrentTextureStatus.size",
"WGPUSurfaceGetCurrentTextureStatus.alignment",
"WGPUSurfaceSourceWindowsHWND.size",
"WGPUSurfaceSourceWindowsHWND.alignment",
"WGPUSurfaceSourceWindowsHWND.chain",
"WGPUSurfaceSourceWindowsHWND.hinstance",
"WGPUSurfaceSourceWindowsHWND.hwnd",
"WGPUSurfaceTexture.size",
"WGPUSurfaceTexture.alignment",
"WGPUSurfaceTexture.nextInChain",
"WGPUSurfaceTexture.texture",
"WGPUSurfaceTexture.status",
"WGPUTexelCopyBufferInfo.size",
"WGPUTexelCopyBufferInfo.alignment",
"WGPUTexelCopyBufferInfo.layout",
"WGPUTexelCopyBufferInfo.buffer",
"WGPUTexelCopyBufferLayout.size",
"WGPUTexelCopyBufferLayout.alignment",
"WGPUTexelCopyBufferLayout.offset",
"WGPUTexelCopyBufferLayout.bytesPerRow",
"WGPUTexelCopyBufferLayout.rowsPerImage",
"WGPUTexelCopyTextureInfo.size",
"WGPUTexelCopyTextureInfo.alignment",
"WGPUTexelCopyTextureInfo.texture",
"WGPUTexelCopyTextureInfo.mipLevel",
"WGPUTexelCopyTextureInfo.origin",
"WGPUTexelCopyTextureInfo.aspect",
"WGPUTexture.size",
"WGPUTexture.alignment",
"WGPUTextureAspect.size",
"WGPUTextureAspect.alignment",
"WGPUTextureBindingLayout.size",
"WGPUTextureBindingLayout.alignment",
"WGPUTextureBindingLayout.nextInChain",
"WGPUTextureBindingLayout.sampleType",
"WGPUTextureBindingLayout.viewDimension",
"WGPUTextureBindingLayout.multisampled",
"WGPUTextureDescriptor.size",
"WGPUTextureDescriptor.alignment",
"WGPUTextureDescriptor.nextInChain",
"WGPUTextureDescriptor.label",
"WGPUTextureDescriptor.usage",
"WGPUTextureDescriptor.dimension",
"WGPUTextureDescriptor.size",
"WGPUTextureDescriptor.format",
"WGPUTextureDescriptor.mipLevelCount",
"WGPUTextureDescriptor.sampleCount",
"WGPUTextureDescriptor.viewFormatCount",
"WGPUTextureDescriptor.viewFormats",
"WGPUTextureDimension.size",
"WGPUTextureDimension.alignment",
"WGPUTextureFormat.size",
"WGPUTextureFormat.alignment",
"WGPUTextureSampleType.size",
"WGPUTextureSampleType.alignment",
"WGPUTextureUsage.size",
"WGPUTextureUsage.alignment",
"WGPUTextureView.size",
"WGPUTextureView.alignment",
"WGPUTextureViewDescriptor.size",
"WGPUTextureViewDescriptor.alignment",
"WGPUTextureViewDescriptor.nextInChain",
"WGPUTextureViewDescriptor.label",
"WGPUTextureViewDescriptor.format",
"WGPUTextureViewDescriptor.dimension",
"WGPUTextureViewDescriptor.baseMipLevel",
"WGPUTextureViewDescriptor.mipLevelCount",
"WGPUTextureViewDescriptor.baseArrayLayer",
"WGPUTextureViewDescriptor.arrayLayerCount",
"WGPUTextureViewDescriptor.aspect",
"WGPUTextureViewDescriptor.usage",
"WGPUTextureViewDimension.size",
"WGPUTextureViewDimension.alignment",
"WGPUUncapturedErrorCallbackInfo.size",
"WGPUUncapturedErrorCallbackInfo.alignment",
"WGPUUncapturedErrorCallbackInfo.nextInChain",
"WGPUUncapturedErrorCallbackInfo.callback",
"WGPUUncapturedErrorCallbackInfo.userdata1",
"WGPUUncapturedErrorCallbackInfo.userdata2",
"WGPUVertexAttribute.size",
"WGPUVertexAttribute.alignment",
"WGPUVertexAttribute.nextInChain",
"WGPUVertexAttribute.format",
"WGPUVertexAttribute.offset",
"WGPUVertexAttribute.shaderLocation",
"WGPUVertexBufferLayout.size",
"WGPUVertexBufferLayout.alignment",
"WGPUVertexBufferLayout.nextInChain",
"WGPUVertexBufferLayout.stepMode",
"WGPUVertexBufferLayout.arrayStride",
"WGPUVertexBufferLayout.attributeCount",
"WGPUVertexBufferLayout.attributes",
"WGPUVertexFormat.size",
"WGPUVertexFormat.alignment",
"WGPUVertexState.size",
"WGPUVertexState.alignment",
"WGPUVertexState.nextInChain",
"WGPUVertexState.module",
"WGPUVertexState.entryPoint",
"WGPUVertexState.constantCount",
"WGPUVertexState.constants",
"WGPUVertexState.bufferCount",
"WGPUVertexState.buffers",
"WGPUVertexStepMode.size",
"WGPUVertexStepMode.alignment",
"WGPUAdapterType_DiscreteGPU",
"WGPUAdapterType_IntegratedGPU",
"WGPUAdapterType_CPU",
"WGPUAdapterType_Unknown",
"WGPUAdapterType_Force32",
"WGPUBackendType_Undefined",
"WGPUBackendType_Null",
"WGPUBackendType_WebGPU",
"WGPUBackendType_D3D11",
"WGPUBackendType_D3D12",
"WGPUBackendType_Metal",
"WGPUBackendType_Vulkan",
"WGPUBackendType_OpenGL",
"WGPUBackendType_OpenGLES",
"WGPUBackendType_Force32",
"WGPUBlendFactor_Undefined",
"WGPUBlendFactor_Zero",
"WGPUBlendFactor_One",
"WGPUBlendFactor_Src",
"WGPUBlendFactor_OneMinusSrc",
"WGPUBlendFactor_SrcAlpha",
"WGPUBlendFactor_OneMinusSrcAlpha",
"WGPUBlendFactor_Dst",
"WGPUBlendFactor_OneMinusDst",
"WGPUBlendFactor_DstAlpha",
"WGPUBlendFactor_OneMinusDstAlpha",
"WGPUBlendFactor_SrcAlphaSaturated",
"WGPUBlendFactor_Constant",
"WGPUBlendFactor_OneMinusConstant",
"WGPUBlendFactor_Src1",
"WGPUBlendFactor_OneMinusSrc1",
"WGPUBlendFactor_Src1Alpha",
"WGPUBlendFactor_OneMinusSrc1Alpha",
"WGPUBlendFactor_Force32",
"WGPUBlendOperation_Undefined",
"WGPUBlendOperation_Add",
"WGPUBlendOperation_Subtract",
"WGPUBlendOperation_ReverseSubtract",
"WGPUBlendOperation_Min",
"WGPUBlendOperation_Max",
"WGPUBlendOperation_Force32",
"WGPUBufferBindingType_BindingNotUsed",
"WGPUBufferBindingType_Undefined",
"WGPUBufferBindingType_Uniform",
"WGPUBufferBindingType_Storage",
"WGPUBufferBindingType_ReadOnlyStorage",
"WGPUBufferBindingType_Force32",
"WGPUCallbackMode_WaitAnyOnly",
"WGPUCallbackMode_AllowProcessEvents",
"WGPUCallbackMode_AllowSpontaneous",
"WGPUCallbackMode_Force32",
"WGPUCompareFunction_Undefined",
"WGPUCompareFunction_Never",
"WGPUCompareFunction_Less",
"WGPUCompareFunction_Equal",
"WGPUCompareFunction_LessEqual",
"WGPUCompareFunction_Greater",
"WGPUCompareFunction_NotEqual",
"WGPUCompareFunction_GreaterEqual",
"WGPUCompareFunction_Always",
"WGPUCompareFunction_Force32",
"WGPUCompositeAlphaMode_Auto",
"WGPUCompositeAlphaMode_Opaque",
"WGPUCompositeAlphaMode_Premultiplied",
"WGPUCompositeAlphaMode_Unpremultiplied",
"WGPUCompositeAlphaMode_Inherit",
"WGPUCompositeAlphaMode_Force32",
"WGPUCullMode_Undefined",
"WGPUCullMode_None",
"WGPUCullMode_Front",
"WGPUCullMode_Back",
"WGPUCullMode_Force32",
"WGPUDeviceLostReason_Unknown",
"WGPUDeviceLostReason_Destroyed",
"WGPUDeviceLostReason_CallbackCancelled",
"WGPUDeviceLostReason_FailedCreation",
"WGPUDeviceLostReason_Force32",
"WGPUErrorFilter_Validation",
"WGPUErrorFilter_OutOfMemory",
"WGPUErrorFilter_Internal",
"WGPUErrorFilter_Force32",
"WGPUErrorType_NoError",
"WGPUErrorType_Validation",
"WGPUErrorType_OutOfMemory",
"WGPUErrorType_Internal",
"WGPUErrorType_Unknown",
"WGPUErrorType_Force32",
"WGPUFeatureLevel_Undefined",
"WGPUFeatureLevel_Compatibility",
"WGPUFeatureLevel_Core",
"WGPUFeatureLevel_Force32",
"WGPUFeatureName_CoreFeaturesAndLimits",
"WGPUFeatureName_DepthClipControl",
"WGPUFeatureName_Depth32FloatStencil8",
"WGPUFeatureName_TextureCompressionBC",
"WGPUFeatureName_TextureCompressionBCSliced3D",
"WGPUFeatureName_TextureCompressionETC2",
"WGPUFeatureName_TextureCompressionASTC",
"WGPUFeatureName_TextureCompressionASTCSliced3D",
"WGPUFeatureName_TimestampQuery",
"WGPUFeatureName_IndirectFirstInstance",
"WGPUFeatureName_ShaderF16",
"WGPUFeatureName_RG11B10UfloatRenderable",
"WGPUFeatureName_BGRA8UnormStorage",
"WGPUFeatureName_Float32Filterable",
"WGPUFeatureName_Float32Blendable",
"WGPUFeatureName_ClipDistances",
"WGPUFeatureName_DualSourceBlending",
"WGPUFeatureName_Subgroups",
"WGPUFeatureName_TextureFormatsTier1",
"WGPUFeatureName_TextureFormatsTier2",
"WGPUFeatureName_PrimitiveIndex",
"WGPUFeatureName_TextureComponentSwizzle",
"WGPUFeatureName_Force32",
"WGPUFrontFace_Undefined",
"WGPUFrontFace_CCW",
"WGPUFrontFace_CW",
"WGPUFrontFace_Force32",
"WGPUIndexFormat_Undefined",
"WGPUIndexFormat_Uint16",
"WGPUIndexFormat_Uint32",
"WGPUIndexFormat_Force32",
"WGPUInstanceFeatureName_TimedWaitAny",
"WGPUInstanceFeatureName_ShaderSourceSPIRV",
"WGPUInstanceFeatureName_MultipleDevicesPerAdapter",
"WGPUInstanceFeatureName_Force32",
"WGPULoadOp_Undefined",
"WGPULoadOp_Load",
"WGPULoadOp_Clear",
"WGPULoadOp_Force32",
"WGPUMapAsyncStatus_Success",
"WGPUMapAsyncStatus_CallbackCancelled",
"WGPUMapAsyncStatus_Error",
"WGPUMapAsyncStatus_Aborted",
"WGPUMapAsyncStatus_Force32",
"WGPUSType_DeviceExtras",
"WGPUSType_NativeLimits",
"WGPUSType_ShaderSourceGLSL",
"WGPUSType_InstanceExtras",
"WGPUSType_BindGroupEntryExtras",
"WGPUSType_BindGroupLayoutEntryExtras",
"WGPUSType_QuerySetDescriptorExtras",
"WGPUSType_SurfaceConfigurationExtras",
"WGPUSType_SurfaceSourceSwapChainPanel",
"WGPUSType_PrimitiveStateExtras",
"WGPUSType_SamplerDescriptorExtras",
"WGPUNativeSType_Force32",
"WGPUSurfaceGetCurrentTextureStatus_Occluded",
"WGPUNativeSurfaceGetCurrentTextureStatus_Force32",
"WGPUOptionalBool_False",
"WGPUOptionalBool_True",
"WGPUOptionalBool_Undefined",
"WGPUOptionalBool_Force32",
"WGPUPopErrorScopeStatus_Success",
"WGPUPopErrorScopeStatus_CallbackCancelled",
"WGPUPopErrorScopeStatus_Error",
"WGPUPopErrorScopeStatus_Force32",
"WGPUPowerPreference_Undefined",
"WGPUPowerPreference_LowPower",
"WGPUPowerPreference_HighPerformance",
"WGPUPowerPreference_Force32",
"WGPUPresentMode_Undefined",
"WGPUPresentMode_Fifo",
"WGPUPresentMode_FifoRelaxed",
"WGPUPresentMode_Immediate",
"WGPUPresentMode_Mailbox",
"WGPUPresentMode_Force32",
"WGPUPrimitiveTopology_Undefined",
"WGPUPrimitiveTopology_PointList",
"WGPUPrimitiveTopology_LineList",
"WGPUPrimitiveTopology_LineStrip",
"WGPUPrimitiveTopology_TriangleList",
"WGPUPrimitiveTopology_TriangleStrip",
"WGPUPrimitiveTopology_Force32",
"WGPURequestAdapterStatus_Success",
"WGPURequestAdapterStatus_CallbackCancelled",
"WGPURequestAdapterStatus_Unavailable",
"WGPURequestAdapterStatus_Error",
"WGPURequestAdapterStatus_Force32",
"WGPURequestDeviceStatus_Success",
"WGPURequestDeviceStatus_CallbackCancelled",
"WGPURequestDeviceStatus_Error",
"WGPURequestDeviceStatus_Force32",
"WGPUSType_ShaderSourceSPIRV",
"WGPUSType_ShaderSourceWGSL",
"WGPUSType_RenderPassMaxDrawCount",
"WGPUSType_SurfaceSourceMetalLayer",
"WGPUSType_SurfaceSourceWindowsHWND",
"WGPUSType_SurfaceSourceXlibWindow",
"WGPUSType_SurfaceSourceWaylandSurface",
"WGPUSType_SurfaceSourceAndroidNativeWindow",
"WGPUSType_SurfaceSourceXCBWindow",
"WGPUSType_SurfaceColorManagement",
"WGPUSType_RequestAdapterWebXROptions",
"WGPUSType_TextureComponentSwizzleDescriptor",
"WGPUSType_ExternalTextureBindingLayout",
"WGPUSType_ExternalTextureBindingEntry",
"WGPUSType_CompatibilityModeLimits",
"WGPUSType_TextureBindingViewDimension",
"WGPUSType_Force32",
"WGPUSamplerBindingType_BindingNotUsed",
"WGPUSamplerBindingType_Undefined",
"WGPUSamplerBindingType_Filtering",
"WGPUSamplerBindingType_NonFiltering",
"WGPUSamplerBindingType_Comparison",
"WGPUSamplerBindingType_Force32",
"WGPUStatus_Success",
"WGPUStatus_Error",
"WGPUStatus_Force32",
"WGPUStencilOperation_Undefined",
"WGPUStencilOperation_Keep",
"WGPUStencilOperation_Zero",
"WGPUStencilOperation_Replace",
"WGPUStencilOperation_Invert",
"WGPUStencilOperation_IncrementClamp",
"WGPUStencilOperation_DecrementClamp",
"WGPUStencilOperation_IncrementWrap",
"WGPUStencilOperation_DecrementWrap",
"WGPUStencilOperation_Force32",
"WGPUStorageTextureAccess_BindingNotUsed",
"WGPUStorageTextureAccess_Undefined",
"WGPUStorageTextureAccess_WriteOnly",
"WGPUStorageTextureAccess_ReadOnly",
"WGPUStorageTextureAccess_ReadWrite",
"WGPUStorageTextureAccess_Force32",
"WGPUStoreOp_Undefined",
"WGPUStoreOp_Store",
"WGPUStoreOp_Discard",
"WGPUStoreOp_Force32",
"WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal",
"WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal",
"WGPUSurfaceGetCurrentTextureStatus_Timeout",
"WGPUSurfaceGetCurrentTextureStatus_Outdated",
"WGPUSurfaceGetCurrentTextureStatus_Lost",
"WGPUSurfaceGetCurrentTextureStatus_Error",
"WGPUSurfaceGetCurrentTextureStatus_Force32",
"WGPUTextureAspect_Undefined",
"WGPUTextureAspect_All",
"WGPUTextureAspect_StencilOnly",
"WGPUTextureAspect_DepthOnly",
"WGPUTextureAspect_Force32",
"WGPUTextureDimension_Undefined",
"WGPUTextureDimension_1D",
"WGPUTextureDimension_2D",
"WGPUTextureDimension_3D",
"WGPUTextureDimension_Force32",
"WGPUTextureFormat_Undefined",
"WGPUTextureFormat_R8Unorm",
"WGPUTextureFormat_R8Snorm",
"WGPUTextureFormat_R8Uint",
"WGPUTextureFormat_R8Sint",
"WGPUTextureFormat_R16Unorm",
"WGPUTextureFormat_R16Snorm",
"WGPUTextureFormat_R16Uint",
"WGPUTextureFormat_R16Sint",
"WGPUTextureFormat_R16Float",
"WGPUTextureFormat_RG8Unorm",
"WGPUTextureFormat_RG8Snorm",
"WGPUTextureFormat_RG8Uint",
"WGPUTextureFormat_RG8Sint",
"WGPUTextureFormat_R32Float",
"WGPUTextureFormat_R32Uint",
"WGPUTextureFormat_R32Sint",
"WGPUTextureFormat_RG16Unorm",
"WGPUTextureFormat_RG16Snorm",
"WGPUTextureFormat_RG16Uint",
"WGPUTextureFormat_RG16Sint",
"WGPUTextureFormat_RG16Float",
"WGPUTextureFormat_RGBA8Unorm",
"WGPUTextureFormat_RGBA8UnormSrgb",
"WGPUTextureFormat_RGBA8Snorm",
"WGPUTextureFormat_RGBA8Uint",
"WGPUTextureFormat_RGBA8Sint",
"WGPUTextureFormat_BGRA8Unorm",
"WGPUTextureFormat_BGRA8UnormSrgb",
"WGPUTextureFormat_RGB10A2Uint",
"WGPUTextureFormat_RGB10A2Unorm",
"WGPUTextureFormat_RG11B10Ufloat",
"WGPUTextureFormat_RGB9E5Ufloat",
"WGPUTextureFormat_RG32Float",
"WGPUTextureFormat_RG32Uint",
"WGPUTextureFormat_RG32Sint",
"WGPUTextureFormat_RGBA16Unorm",
"WGPUTextureFormat_RGBA16Snorm",
"WGPUTextureFormat_RGBA16Uint",
"WGPUTextureFormat_RGBA16Sint",
"WGPUTextureFormat_RGBA16Float",
"WGPUTextureFormat_RGBA32Float",
"WGPUTextureFormat_RGBA32Uint",
"WGPUTextureFormat_RGBA32Sint",
"WGPUTextureFormat_Stencil8",
"WGPUTextureFormat_Depth16Unorm",
"WGPUTextureFormat_Depth24Plus",
"WGPUTextureFormat_Depth24PlusStencil8",
"WGPUTextureFormat_Depth32Float",
"WGPUTextureFormat_Depth32FloatStencil8",
"WGPUTextureFormat_BC1RGBAUnorm",
"WGPUTextureFormat_BC1RGBAUnormSrgb",
"WGPUTextureFormat_BC2RGBAUnorm",
"WGPUTextureFormat_BC2RGBAUnormSrgb",
"WGPUTextureFormat_BC3RGBAUnorm",
"WGPUTextureFormat_BC3RGBAUnormSrgb",
"WGPUTextureFormat_BC4RUnorm",
"WGPUTextureFormat_BC4RSnorm",
"WGPUTextureFormat_BC5RGUnorm",
"WGPUTextureFormat_BC5RGSnorm",
"WGPUTextureFormat_BC6HRGBUfloat",
"WGPUTextureFormat_BC6HRGBFloat",
"WGPUTextureFormat_BC7RGBAUnorm",
"WGPUTextureFormat_BC7RGBAUnormSrgb",
"WGPUTextureFormat_ETC2RGB8Unorm",
"WGPUTextureFormat_ETC2RGB8UnormSrgb",
"WGPUTextureFormat_ETC2RGB8A1Unorm",
"WGPUTextureFormat_ETC2RGB8A1UnormSrgb",
"WGPUTextureFormat_ETC2RGBA8Unorm",
"WGPUTextureFormat_ETC2RGBA8UnormSrgb",
"WGPUTextureFormat_EACR11Unorm",
"WGPUTextureFormat_EACR11Snorm",
"WGPUTextureFormat_EACRG11Unorm",
"WGPUTextureFormat_EACRG11Snorm",
"WGPUTextureFormat_ASTC4x4Unorm",
"WGPUTextureFormat_ASTC4x4UnormSrgb",
"WGPUTextureFormat_ASTC5x4Unorm",
"WGPUTextureFormat_ASTC5x4UnormSrgb",
"WGPUTextureFormat_ASTC5x5Unorm",
"WGPUTextureFormat_ASTC5x5UnormSrgb",
"WGPUTextureFormat_ASTC6x5Unorm",
"WGPUTextureFormat_ASTC6x5UnormSrgb",
"WGPUTextureFormat_ASTC6x6Unorm",
"WGPUTextureFormat_ASTC6x6UnormSrgb",
"WGPUTextureFormat_ASTC8x5Unorm",
"WGPUTextureFormat_ASTC8x5UnormSrgb",
"WGPUTextureFormat_ASTC8x6Unorm",
"WGPUTextureFormat_ASTC8x6UnormSrgb",
"WGPUTextureFormat_ASTC8x8Unorm",
"WGPUTextureFormat_ASTC8x8UnormSrgb",
"WGPUTextureFormat_ASTC10x5Unorm",
"WGPUTextureFormat_ASTC10x5UnormSrgb",
"WGPUTextureFormat_ASTC10x6Unorm",
"WGPUTextureFormat_ASTC10x6UnormSrgb",
"WGPUTextureFormat_ASTC10x8Unorm",
"WGPUTextureFormat_ASTC10x8UnormSrgb",
"WGPUTextureFormat_ASTC10x10Unorm",
"WGPUTextureFormat_ASTC10x10UnormSrgb",
"WGPUTextureFormat_ASTC12x10Unorm",
"WGPUTextureFormat_ASTC12x10UnormSrgb",
"WGPUTextureFormat_ASTC12x12Unorm",
"WGPUTextureFormat_ASTC12x12UnormSrgb",
"WGPUTextureFormat_Force32",
"WGPUTextureSampleType_BindingNotUsed",
"WGPUTextureSampleType_Undefined",
"WGPUTextureSampleType_Float",
"WGPUTextureSampleType_UnfilterableFloat",
"WGPUTextureSampleType_Depth",
"WGPUTextureSampleType_Sint",
"WGPUTextureSampleType_Uint",
"WGPUTextureSampleType_Force32",
"WGPUTextureViewDimension_Undefined",
"WGPUTextureViewDimension_1D",
"WGPUTextureViewDimension_2D",
"WGPUTextureViewDimension_2DArray",
"WGPUTextureViewDimension_Cube",
"WGPUTextureViewDimension_CubeArray",
"WGPUTextureViewDimension_3D",
"WGPUTextureViewDimension_Force32",
"WGPUVertexFormat_Uint8",
"WGPUVertexFormat_Uint8x2",
"WGPUVertexFormat_Uint8x4",
"WGPUVertexFormat_Sint8",
"WGPUVertexFormat_Sint8x2",
"WGPUVertexFormat_Sint8x4",
"WGPUVertexFormat_Unorm8",
"WGPUVertexFormat_Unorm8x2",
"WGPUVertexFormat_Unorm8x4",
"WGPUVertexFormat_Snorm8",
"WGPUVertexFormat_Snorm8x2",
"WGPUVertexFormat_Snorm8x4",
"WGPUVertexFormat_Uint16",
"WGPUVertexFormat_Uint16x2",
"WGPUVertexFormat_Uint16x4",
"WGPUVertexFormat_Sint16",
"WGPUVertexFormat_Sint16x2",
"WGPUVertexFormat_Sint16x4",
"WGPUVertexFormat_Unorm16",
"WGPUVertexFormat_Unorm16x2",
"WGPUVertexFormat_Unorm16x4",
"WGPUVertexFormat_Snorm16",
"WGPUVertexFormat_Snorm16x2",
"WGPUVertexFormat_Snorm16x4",
"WGPUVertexFormat_Float16",
"WGPUVertexFormat_Float16x2",
"WGPUVertexFormat_Float16x4",
"WGPUVertexFormat_Float32",
"WGPUVertexFormat_Float32x2",
"WGPUVertexFormat_Float32x3",
"WGPUVertexFormat_Float32x4",
"WGPUVertexFormat_Uint32",
"WGPUVertexFormat_Uint32x2",
"WGPUVertexFormat_Uint32x3",
"WGPUVertexFormat_Uint32x4",
"WGPUVertexFormat_Sint32",
"WGPUVertexFormat_Sint32x2",
"WGPUVertexFormat_Sint32x3",
"WGPUVertexFormat_Sint32x4",
"WGPUVertexFormat_Unorm10_10_10_2",
"WGPUVertexFormat_Unorm8x4BGRA",
"WGPUVertexFormat_Force32",
"WGPUVertexStepMode_Undefined",
"WGPUVertexStepMode_Vertex",
"WGPUVertexStepMode_Instance",
"WGPUVertexStepMode_Force32",
};
fn bool verify()
{
    foreach (i, expected : FACTS)
    {
        if (wgpu_c_abi((uint)i) != expected)
        {
            io::eprintfn("ABI mismatch: %s", LABELS[i]);
            return false;
        }
    }
    io::printfn("wgpu C/C3 ABI verified: %d layout and enum facts", FACTS.len);
    return verify_defaults();
}
fn bool verify_defaults()
{
    WGPUAdapterInfo value0 = raw::init_adapter_info();
    WGPUBindGroupDescriptor value1 = raw::init_bind_group_descriptor();
    WGPUBindGroupEntry value2 = raw::init_bind_group_entry();
    WGPUBindGroupLayoutDescriptor value3 = raw::init_bind_group_layout_descriptor();
    WGPUBindGroupLayoutEntry value4 = raw::init_bind_group_layout_entry();
    WGPUBlendComponent value5 = raw::init_blend_component();
    WGPUBlendState value6 = raw::init_blend_state();
    WGPUBufferDescriptor value7 = raw::init_buffer_descriptor();
    WGPUBufferMapCallbackInfo value8 = raw::init_buffer_map_callback_info();
    WGPUColor value9 = raw::init_color();
    WGPUColorTargetState value10 = raw::init_color_target_state();
    WGPUDeviceDescriptor value11 = raw::init_device_descriptor();
    WGPUDeviceLostCallbackInfo value12 = raw::init_device_lost_callback_info();
    WGPUExtent3D value13 = raw::init_extent3_d();
    WGPUFragmentState value14 = raw::init_fragment_state();
    WGPULimits value15 = raw::init_limits();
    WGPUMultisampleState value16 = raw::init_multisample_state();
    WGPUNativeLimits value17 = raw::init_native_limits();
    WGPUOrigin3D value18 = raw::init_origin3_d();
    WGPUPipelineLayoutDescriptor value19 = raw::init_pipeline_layout_descriptor();
    WGPUPopErrorScopeCallbackInfo value20 = raw::init_pop_error_scope_callback_info();
    WGPUPrimitiveState value21 = raw::init_primitive_state();
    WGPUQueueDescriptor value22 = raw::init_queue_descriptor();
    WGPURenderPassColorAttachment value23 = raw::init_render_pass_color_attachment();
    WGPURenderPassDescriptor value24 = raw::init_render_pass_descriptor();
    WGPURenderPipelineDescriptor value25 = raw::init_render_pipeline_descriptor();
    WGPURequestAdapterCallbackInfo value26 = raw::init_request_adapter_callback_info();
    WGPURequestAdapterOptions value27 = raw::init_request_adapter_options();
    WGPURequestDeviceCallbackInfo value28 = raw::init_request_device_callback_info();
    WGPUShaderModuleDescriptor value29 = raw::init_shader_module_descriptor();
    WGPUShaderSourceWGSL value30 = raw::init_shader_source_wgsl();
    WGPUStringView value31 = raw::init_string_view();
    WGPUSurfaceCapabilities value32 = raw::init_surface_capabilities();
    WGPUSurfaceConfiguration value33 = raw::init_surface_configuration();
    WGPUSurfaceDescriptor value34 = raw::init_surface_descriptor();
    WGPUSurfaceSourceWindowsHWND value35 = raw::init_surface_source_windows_hwnd();
    WGPUSurfaceTexture value36 = raw::init_surface_texture();
    WGPUTexelCopyBufferInfo value37 = raw::init_texel_copy_buffer_info();
    WGPUTexelCopyBufferLayout value38 = raw::init_texel_copy_buffer_layout();
    WGPUTexelCopyTextureInfo value39 = raw::init_texel_copy_texture_info();
    WGPUTextureDescriptor value40 = raw::init_texture_descriptor();
    WGPUTextureViewDescriptor value41 = raw::init_texture_view_descriptor();
    WGPUUncapturedErrorCallbackInfo value42 = raw::init_uncaptured_error_callback_info();
    WGPUVertexAttribute value43 = raw::init_vertex_attribute();
    WGPUVertexBufferLayout value44 = raw::init_vertex_buffer_layout();
    WGPUVertexState value45 = raw::init_vertex_state();
    if (wgpu_c_default(0) != (ulong)((bool)value0.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(1) != (ulong)((bool)value0.vendor.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.vendor.data");
        return false;
    }
    if (wgpu_c_default(2) != (ulong)(value0.vendor.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.vendor.length");
        return false;
    }
    if (wgpu_c_default(3) != (ulong)((bool)value0.architecture.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.architecture.data");
        return false;
    }
    if (wgpu_c_default(4) != (ulong)(value0.architecture.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.architecture.length");
        return false;
    }
    if (wgpu_c_default(5) != (ulong)((bool)value0.device.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.device.data");
        return false;
    }
    if (wgpu_c_default(6) != (ulong)(value0.device.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.device.length");
        return false;
    }
    if (wgpu_c_default(7) != (ulong)((bool)value0.description.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.description.data");
        return false;
    }
    if (wgpu_c_default(8) != (ulong)(value0.description.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.description.length");
        return false;
    }
    if (wgpu_c_default(9) != (ulong)(value0.backendType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.backendType");
        return false;
    }
    if (wgpu_c_default(10) != (ulong)(value0.adapterType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.adapterType");
        return false;
    }
    if (wgpu_c_default(11) != (ulong)(value0.vendorID))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.vendorID");
        return false;
    }
    if (wgpu_c_default(12) != (ulong)(value0.deviceID))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.deviceID");
        return false;
    }
    if (wgpu_c_default(13) != (ulong)(value0.subgroupMinSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.subgroupMinSize");
        return false;
    }
    if (wgpu_c_default(14) != (ulong)(value0.subgroupMaxSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ADAPTER_INFO_INIT.subgroupMaxSize");
        return false;
    }
    if (wgpu_c_default(15) != (ulong)((bool)value1.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(16) != (ulong)((bool)value1.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(17) != (ulong)(value1.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(18) != (ulong)((bool)value1.layout))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.layout");
        return false;
    }
    if (wgpu_c_default(19) != (ulong)(value1.entryCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.entryCount");
        return false;
    }
    if (wgpu_c_default(20) != (ulong)((bool)value1.entries))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_DESCRIPTOR_INIT.entries");
        return false;
    }
    if (wgpu_c_default(21) != (ulong)((bool)value2.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(22) != (ulong)(value2.binding))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.binding");
        return false;
    }
    if (wgpu_c_default(23) != (ulong)((bool)value2.buffer))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.buffer");
        return false;
    }
    if (wgpu_c_default(24) != (ulong)(value2.offset))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.offset");
        return false;
    }
    if (wgpu_c_default(25) != (ulong)(value2.size))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.size");
        return false;
    }
    if (wgpu_c_default(26) != (ulong)((bool)value2.sampler))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.sampler");
        return false;
    }
    if (wgpu_c_default(27) != (ulong)((bool)value2.textureView))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_ENTRY_INIT.textureView");
        return false;
    }
    if (wgpu_c_default(28) != (ulong)((bool)value3.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(29) != (ulong)((bool)value3.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(30) != (ulong)(value3.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(31) != (ulong)(value3.entryCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT.entryCount");
        return false;
    }
    if (wgpu_c_default(32) != (ulong)((bool)value3.entries))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_DESCRIPTOR_INIT.entries");
        return false;
    }
    if (wgpu_c_default(33) != (ulong)((bool)value4.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(34) != (ulong)(value4.binding))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.binding");
        return false;
    }
    if (wgpu_c_default(35) != (ulong)(value4.visibility))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.visibility");
        return false;
    }
    if (wgpu_c_default(36) != (ulong)(value4.bindingArraySize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.bindingArraySize");
        return false;
    }
    if (wgpu_c_default(37) != (ulong)((bool)value4.buffer.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.buffer.nextInChain");
        return false;
    }
    if (wgpu_c_default(38) != (ulong)(value4.buffer.type))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.buffer.type");
        return false;
    }
    if (wgpu_c_default(39) != (ulong)(value4.buffer.hasDynamicOffset))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.buffer.hasDynamicOffset");
        return false;
    }
    if (wgpu_c_default(40) != (ulong)(value4.buffer.minBindingSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.buffer.minBindingSize");
        return false;
    }
    if (wgpu_c_default(41) != (ulong)((bool)value4.sampler.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.sampler.nextInChain");
        return false;
    }
    if (wgpu_c_default(42) != (ulong)(value4.sampler.type))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.sampler.type");
        return false;
    }
    if (wgpu_c_default(43) != (ulong)((bool)value4.texture.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.texture.nextInChain");
        return false;
    }
    if (wgpu_c_default(44) != (ulong)(value4.texture.sampleType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.texture.sampleType");
        return false;
    }
    if (wgpu_c_default(45) != (ulong)(value4.texture.viewDimension))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.texture.viewDimension");
        return false;
    }
    if (wgpu_c_default(46) != (ulong)(value4.texture.multisampled))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.texture.multisampled");
        return false;
    }
    if (wgpu_c_default(47) != (ulong)((bool)value4.storageTexture.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.storageTexture.nextInChain");
        return false;
    }
    if (wgpu_c_default(48) != (ulong)(value4.storageTexture.access))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.storageTexture.access");
        return false;
    }
    if (wgpu_c_default(49) != (ulong)(value4.storageTexture.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.storageTexture.format");
        return false;
    }
    if (wgpu_c_default(50) != (ulong)(value4.storageTexture.viewDimension))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BIND_GROUP_LAYOUT_ENTRY_INIT.storageTexture.viewDimension");
        return false;
    }
    if (wgpu_c_default(51) != (ulong)(value5.operation))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_COMPONENT_INIT.operation");
        return false;
    }
    if (wgpu_c_default(52) != (ulong)(value5.srcFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_COMPONENT_INIT.srcFactor");
        return false;
    }
    if (wgpu_c_default(53) != (ulong)(value5.dstFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_COMPONENT_INIT.dstFactor");
        return false;
    }
    if (wgpu_c_default(54) != (ulong)(value6.color.operation))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.color.operation");
        return false;
    }
    if (wgpu_c_default(55) != (ulong)(value6.color.srcFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.color.srcFactor");
        return false;
    }
    if (wgpu_c_default(56) != (ulong)(value6.color.dstFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.color.dstFactor");
        return false;
    }
    if (wgpu_c_default(57) != (ulong)(value6.alpha.operation))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.alpha.operation");
        return false;
    }
    if (wgpu_c_default(58) != (ulong)(value6.alpha.srcFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.alpha.srcFactor");
        return false;
    }
    if (wgpu_c_default(59) != (ulong)(value6.alpha.dstFactor))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BLEND_STATE_INIT.alpha.dstFactor");
        return false;
    }
    if (wgpu_c_default(60) != (ulong)((bool)value7.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(61) != (ulong)((bool)value7.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(62) != (ulong)(value7.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(63) != (ulong)(value7.usage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.usage");
        return false;
    }
    if (wgpu_c_default(64) != (ulong)(value7.size))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.size");
        return false;
    }
    if (wgpu_c_default(65) != (ulong)(value7.mappedAtCreation))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_DESCRIPTOR_INIT.mappedAtCreation");
        return false;
    }
    if (wgpu_c_default(66) != (ulong)((bool)value8.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_MAP_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(67) != (ulong)(value8.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_MAP_CALLBACK_INFO_INIT.mode");
        return false;
    }
    if (wgpu_c_default(68) != (ulong)((bool)value8.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_MAP_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(69) != (ulong)((bool)value8.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_MAP_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(70) != (ulong)((bool)value8.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_BUFFER_MAP_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(71) != (ulong)(value9.r))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_INIT.r");
        return false;
    }
    if (wgpu_c_default(72) != (ulong)(value9.g))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_INIT.g");
        return false;
    }
    if (wgpu_c_default(73) != (ulong)(value9.b))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_INIT.b");
        return false;
    }
    if (wgpu_c_default(74) != (ulong)(value9.a))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_INIT.a");
        return false;
    }
    if (wgpu_c_default(75) != (ulong)((bool)value10.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_TARGET_STATE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(76) != (ulong)(value10.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_TARGET_STATE_INIT.format");
        return false;
    }
    if (wgpu_c_default(77) != (ulong)((bool)value10.blend))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_TARGET_STATE_INIT.blend");
        return false;
    }
    if (wgpu_c_default(78) != (ulong)(value10.writeMask))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_COLOR_TARGET_STATE_INIT.writeMask");
        return false;
    }
    if (wgpu_c_default(79) != (ulong)((bool)value11.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(80) != (ulong)((bool)value11.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(81) != (ulong)(value11.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(82) != (ulong)(value11.requiredFeatureCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.requiredFeatureCount");
        return false;
    }
    if (wgpu_c_default(83) != (ulong)((bool)value11.requiredFeatures))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.requiredFeatures");
        return false;
    }
    if (wgpu_c_default(84) != (ulong)((bool)value11.requiredLimits))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.requiredLimits");
        return false;
    }
    if (wgpu_c_default(85) != (ulong)((bool)value11.defaultQueue.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.defaultQueue.nextInChain");
        return false;
    }
    if (wgpu_c_default(86) != (ulong)((bool)value11.defaultQueue.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.defaultQueue.label.data");
        return false;
    }
    if (wgpu_c_default(87) != (ulong)(value11.defaultQueue.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.defaultQueue.label.length");
        return false;
    }
    if (wgpu_c_default(88) != (ulong)((bool)value11.deviceLostCallbackInfo.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.deviceLostCallbackInfo.nextInChain");
        return false;
    }
    if (wgpu_c_default(89) != (ulong)(value11.deviceLostCallbackInfo.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.deviceLostCallbackInfo.mode");
        return false;
    }
    if (wgpu_c_default(90) != (ulong)((bool)value11.deviceLostCallbackInfo.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.deviceLostCallbackInfo.callback");
        return false;
    }
    if (wgpu_c_default(91) != (ulong)((bool)value11.deviceLostCallbackInfo.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.deviceLostCallbackInfo.userdata1");
        return false;
    }
    if (wgpu_c_default(92) != (ulong)((bool)value11.deviceLostCallbackInfo.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.deviceLostCallbackInfo.userdata2");
        return false;
    }
    if (wgpu_c_default(93) != (ulong)((bool)value11.uncapturedErrorCallbackInfo.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.uncapturedErrorCallbackInfo.nextInChain");
        return false;
    }
    if (wgpu_c_default(94) != (ulong)((bool)value11.uncapturedErrorCallbackInfo.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.uncapturedErrorCallbackInfo.callback");
        return false;
    }
    if (wgpu_c_default(95) != (ulong)((bool)value11.uncapturedErrorCallbackInfo.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.uncapturedErrorCallbackInfo.userdata1");
        return false;
    }
    if (wgpu_c_default(96) != (ulong)((bool)value11.uncapturedErrorCallbackInfo.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_DESCRIPTOR_INIT.uncapturedErrorCallbackInfo.userdata2");
        return false;
    }
    if (wgpu_c_default(97) != (ulong)((bool)value12.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_LOST_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(98) != (ulong)(value12.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_LOST_CALLBACK_INFO_INIT.mode");
        return false;
    }
    if (wgpu_c_default(99) != (ulong)((bool)value12.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_LOST_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(100) != (ulong)((bool)value12.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_LOST_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(101) != (ulong)((bool)value12.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_DEVICE_LOST_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(102) != (ulong)(value13.width))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_EXTENT_3D_INIT.width");
        return false;
    }
    if (wgpu_c_default(103) != (ulong)(value13.height))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_EXTENT_3D_INIT.height");
        return false;
    }
    if (wgpu_c_default(104) != (ulong)(value13.depthOrArrayLayers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_EXTENT_3D_INIT.depthOrArrayLayers");
        return false;
    }
    if (wgpu_c_default(105) != (ulong)((bool)value14.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(106) != (ulong)((bool)value14.module_))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.module");
        return false;
    }
    if (wgpu_c_default(107) != (ulong)((bool)value14.entryPoint.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.entryPoint.data");
        return false;
    }
    if (wgpu_c_default(108) != (ulong)(value14.entryPoint.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.entryPoint.length");
        return false;
    }
    if (wgpu_c_default(109) != (ulong)(value14.constantCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.constantCount");
        return false;
    }
    if (wgpu_c_default(110) != (ulong)((bool)value14.constants))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.constants");
        return false;
    }
    if (wgpu_c_default(111) != (ulong)(value14.targetCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.targetCount");
        return false;
    }
    if (wgpu_c_default(112) != (ulong)((bool)value14.targets))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_FRAGMENT_STATE_INIT.targets");
        return false;
    }
    if (wgpu_c_default(113) != (ulong)((bool)value15.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(114) != (ulong)(value15.maxTextureDimension1D))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxTextureDimension1D");
        return false;
    }
    if (wgpu_c_default(115) != (ulong)(value15.maxTextureDimension2D))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxTextureDimension2D");
        return false;
    }
    if (wgpu_c_default(116) != (ulong)(value15.maxTextureDimension3D))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxTextureDimension3D");
        return false;
    }
    if (wgpu_c_default(117) != (ulong)(value15.maxTextureArrayLayers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxTextureArrayLayers");
        return false;
    }
    if (wgpu_c_default(118) != (ulong)(value15.maxBindGroups))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxBindGroups");
        return false;
    }
    if (wgpu_c_default(119) != (ulong)(value15.maxBindGroupsPlusVertexBuffers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxBindGroupsPlusVertexBuffers");
        return false;
    }
    if (wgpu_c_default(120) != (ulong)(value15.maxBindingsPerBindGroup))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxBindingsPerBindGroup");
        return false;
    }
    if (wgpu_c_default(121) != (ulong)(value15.maxDynamicUniformBuffersPerPipelineLayout))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxDynamicUniformBuffersPerPipelineLayout");
        return false;
    }
    if (wgpu_c_default(122) != (ulong)(value15.maxDynamicStorageBuffersPerPipelineLayout))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxDynamicStorageBuffersPerPipelineLayout");
        return false;
    }
    if (wgpu_c_default(123) != (ulong)(value15.maxSampledTexturesPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxSampledTexturesPerShaderStage");
        return false;
    }
    if (wgpu_c_default(124) != (ulong)(value15.maxSamplersPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxSamplersPerShaderStage");
        return false;
    }
    if (wgpu_c_default(125) != (ulong)(value15.maxStorageBuffersPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxStorageBuffersPerShaderStage");
        return false;
    }
    if (wgpu_c_default(126) != (ulong)(value15.maxStorageTexturesPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxStorageTexturesPerShaderStage");
        return false;
    }
    if (wgpu_c_default(127) != (ulong)(value15.maxUniformBuffersPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxUniformBuffersPerShaderStage");
        return false;
    }
    if (wgpu_c_default(128) != (ulong)(value15.maxUniformBufferBindingSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxUniformBufferBindingSize");
        return false;
    }
    if (wgpu_c_default(129) != (ulong)(value15.maxStorageBufferBindingSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxStorageBufferBindingSize");
        return false;
    }
    if (wgpu_c_default(130) != (ulong)(value15.minUniformBufferOffsetAlignment))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.minUniformBufferOffsetAlignment");
        return false;
    }
    if (wgpu_c_default(131) != (ulong)(value15.minStorageBufferOffsetAlignment))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.minStorageBufferOffsetAlignment");
        return false;
    }
    if (wgpu_c_default(132) != (ulong)(value15.maxVertexBuffers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxVertexBuffers");
        return false;
    }
    if (wgpu_c_default(133) != (ulong)(value15.maxBufferSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxBufferSize");
        return false;
    }
    if (wgpu_c_default(134) != (ulong)(value15.maxVertexAttributes))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxVertexAttributes");
        return false;
    }
    if (wgpu_c_default(135) != (ulong)(value15.maxVertexBufferArrayStride))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxVertexBufferArrayStride");
        return false;
    }
    if (wgpu_c_default(136) != (ulong)(value15.maxInterStageShaderVariables))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxInterStageShaderVariables");
        return false;
    }
    if (wgpu_c_default(137) != (ulong)(value15.maxColorAttachments))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxColorAttachments");
        return false;
    }
    if (wgpu_c_default(138) != (ulong)(value15.maxColorAttachmentBytesPerSample))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxColorAttachmentBytesPerSample");
        return false;
    }
    if (wgpu_c_default(139) != (ulong)(value15.maxComputeWorkgroupStorageSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeWorkgroupStorageSize");
        return false;
    }
    if (wgpu_c_default(140) != (ulong)(value15.maxComputeInvocationsPerWorkgroup))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeInvocationsPerWorkgroup");
        return false;
    }
    if (wgpu_c_default(141) != (ulong)(value15.maxComputeWorkgroupSizeX))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeWorkgroupSizeX");
        return false;
    }
    if (wgpu_c_default(142) != (ulong)(value15.maxComputeWorkgroupSizeY))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeWorkgroupSizeY");
        return false;
    }
    if (wgpu_c_default(143) != (ulong)(value15.maxComputeWorkgroupSizeZ))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeWorkgroupSizeZ");
        return false;
    }
    if (wgpu_c_default(144) != (ulong)(value15.maxComputeWorkgroupsPerDimension))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxComputeWorkgroupsPerDimension");
        return false;
    }
    if (wgpu_c_default(145) != (ulong)(value15.maxImmediateSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_LIMITS_INIT.maxImmediateSize");
        return false;
    }
    if (wgpu_c_default(146) != (ulong)((bool)value16.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_MULTISAMPLE_STATE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(147) != (ulong)(value16.count))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_MULTISAMPLE_STATE_INIT.count");
        return false;
    }
    if (wgpu_c_default(148) != (ulong)(value16.mask))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_MULTISAMPLE_STATE_INIT.mask");
        return false;
    }
    if (wgpu_c_default(149) != (ulong)(value16.alphaToCoverageEnabled))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_MULTISAMPLE_STATE_INIT.alphaToCoverageEnabled");
        return false;
    }
    if (wgpu_c_default(150) != (ulong)((bool)value17.chain.next))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.chain.next");
        return false;
    }
    if (wgpu_c_default(151) != (ulong)(value17.chain.sType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.chain.sType");
        return false;
    }
    if (wgpu_c_default(152) != (ulong)(value17.maxNonSamplerBindings))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.maxNonSamplerBindings");
        return false;
    }
    if (wgpu_c_default(153) != (ulong)(value17.maxBindingArrayElementsPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.maxBindingArrayElementsPerShaderStage");
        return false;
    }
    if (wgpu_c_default(154) != (ulong)(value17.maxBindingArraySamplerElementsPerShaderStage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.maxBindingArraySamplerElementsPerShaderStage");
        return false;
    }
    if (wgpu_c_default(155) != (ulong)(value17.maxMultiviewViewCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_NATIVE_LIMITS_INIT.maxMultiviewViewCount");
        return false;
    }
    if (wgpu_c_default(156) != (ulong)(value18.x))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ORIGIN_3D_INIT.x");
        return false;
    }
    if (wgpu_c_default(157) != (ulong)(value18.y))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ORIGIN_3D_INIT.y");
        return false;
    }
    if (wgpu_c_default(158) != (ulong)(value18.z))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_ORIGIN_3D_INIT.z");
        return false;
    }
    if (wgpu_c_default(159) != (ulong)((bool)value19.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(160) != (ulong)((bool)value19.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(161) != (ulong)(value19.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(162) != (ulong)(value19.bindGroupLayoutCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.bindGroupLayoutCount");
        return false;
    }
    if (wgpu_c_default(163) != (ulong)((bool)value19.bindGroupLayouts))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.bindGroupLayouts");
        return false;
    }
    if (wgpu_c_default(164) != (ulong)(value19.immediateSize))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PIPELINE_LAYOUT_DESCRIPTOR_INIT.immediateSize");
        return false;
    }
    if (wgpu_c_default(165) != (ulong)((bool)value20.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(166) != (ulong)(value20.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT.mode");
        return false;
    }
    if (wgpu_c_default(167) != (ulong)((bool)value20.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(168) != (ulong)((bool)value20.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(169) != (ulong)((bool)value20.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_POP_ERROR_SCOPE_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(170) != (ulong)((bool)value21.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(171) != (ulong)(value21.topology))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.topology");
        return false;
    }
    if (wgpu_c_default(172) != (ulong)(value21.stripIndexFormat))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.stripIndexFormat");
        return false;
    }
    if (wgpu_c_default(173) != (ulong)(value21.frontFace))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.frontFace");
        return false;
    }
    if (wgpu_c_default(174) != (ulong)(value21.cullMode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.cullMode");
        return false;
    }
    if (wgpu_c_default(175) != (ulong)(value21.unclippedDepth))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_PRIMITIVE_STATE_INIT.unclippedDepth");
        return false;
    }
    if (wgpu_c_default(176) != (ulong)((bool)value22.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_QUEUE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(177) != (ulong)((bool)value22.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_QUEUE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(178) != (ulong)(value22.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_QUEUE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(179) != (ulong)((bool)value23.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(180) != (ulong)((bool)value23.view))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.view");
        return false;
    }
    if (wgpu_c_default(181) != (ulong)(value23.depthSlice))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.depthSlice");
        return false;
    }
    if (wgpu_c_default(182) != (ulong)((bool)value23.resolveTarget))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.resolveTarget");
        return false;
    }
    if (wgpu_c_default(183) != (ulong)(value23.loadOp))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.loadOp");
        return false;
    }
    if (wgpu_c_default(184) != (ulong)(value23.storeOp))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.storeOp");
        return false;
    }
    if (wgpu_c_default(185) != (ulong)(value23.clearValue.r))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.clearValue.r");
        return false;
    }
    if (wgpu_c_default(186) != (ulong)(value23.clearValue.g))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.clearValue.g");
        return false;
    }
    if (wgpu_c_default(187) != (ulong)(value23.clearValue.b))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.clearValue.b");
        return false;
    }
    if (wgpu_c_default(188) != (ulong)(value23.clearValue.a))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT.clearValue.a");
        return false;
    }
    if (wgpu_c_default(189) != (ulong)((bool)value24.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(190) != (ulong)((bool)value24.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(191) != (ulong)(value24.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(192) != (ulong)(value24.colorAttachmentCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.colorAttachmentCount");
        return false;
    }
    if (wgpu_c_default(193) != (ulong)((bool)value24.colorAttachments))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.colorAttachments");
        return false;
    }
    if (wgpu_c_default(194) != (ulong)((bool)value24.depthStencilAttachment))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.depthStencilAttachment");
        return false;
    }
    if (wgpu_c_default(195) != (ulong)((bool)value24.occlusionQuerySet))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.occlusionQuerySet");
        return false;
    }
    if (wgpu_c_default(196) != (ulong)((bool)value24.timestampWrites))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PASS_DESCRIPTOR_INIT.timestampWrites");
        return false;
    }
    if (wgpu_c_default(197) != (ulong)((bool)value25.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(198) != (ulong)((bool)value25.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(199) != (ulong)(value25.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(200) != (ulong)((bool)value25.layout))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.layout");
        return false;
    }
    if (wgpu_c_default(201) != (ulong)((bool)value25.vertex.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.nextInChain");
        return false;
    }
    if (wgpu_c_default(202) != (ulong)((bool)value25.vertex.module_))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.module");
        return false;
    }
    if (wgpu_c_default(203) != (ulong)((bool)value25.vertex.entryPoint.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.entryPoint.data");
        return false;
    }
    if (wgpu_c_default(204) != (ulong)(value25.vertex.entryPoint.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.entryPoint.length");
        return false;
    }
    if (wgpu_c_default(205) != (ulong)(value25.vertex.constantCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.constantCount");
        return false;
    }
    if (wgpu_c_default(206) != (ulong)((bool)value25.vertex.constants))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.constants");
        return false;
    }
    if (wgpu_c_default(207) != (ulong)(value25.vertex.bufferCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.bufferCount");
        return false;
    }
    if (wgpu_c_default(208) != (ulong)((bool)value25.vertex.buffers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.vertex.buffers");
        return false;
    }
    if (wgpu_c_default(209) != (ulong)((bool)value25.primitive.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.nextInChain");
        return false;
    }
    if (wgpu_c_default(210) != (ulong)(value25.primitive.topology))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.topology");
        return false;
    }
    if (wgpu_c_default(211) != (ulong)(value25.primitive.stripIndexFormat))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.stripIndexFormat");
        return false;
    }
    if (wgpu_c_default(212) != (ulong)(value25.primitive.frontFace))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.frontFace");
        return false;
    }
    if (wgpu_c_default(213) != (ulong)(value25.primitive.cullMode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.cullMode");
        return false;
    }
    if (wgpu_c_default(214) != (ulong)(value25.primitive.unclippedDepth))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.primitive.unclippedDepth");
        return false;
    }
    if (wgpu_c_default(215) != (ulong)((bool)value25.depthStencil))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.depthStencil");
        return false;
    }
    if (wgpu_c_default(216) != (ulong)((bool)value25.multisample.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.multisample.nextInChain");
        return false;
    }
    if (wgpu_c_default(217) != (ulong)(value25.multisample.count))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.multisample.count");
        return false;
    }
    if (wgpu_c_default(218) != (ulong)(value25.multisample.mask))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.multisample.mask");
        return false;
    }
    if (wgpu_c_default(219) != (ulong)(value25.multisample.alphaToCoverageEnabled))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.multisample.alphaToCoverageEnabled");
        return false;
    }
    if (wgpu_c_default(220) != (ulong)((bool)value25.fragment))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT.fragment");
        return false;
    }
    if (wgpu_c_default(221) != (ulong)((bool)value26.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(222) != (ulong)(value26.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT.mode");
        return false;
    }
    if (wgpu_c_default(223) != (ulong)((bool)value26.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(224) != (ulong)((bool)value26.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(225) != (ulong)((bool)value26.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(226) != (ulong)((bool)value27.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(227) != (ulong)(value27.featureLevel))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.featureLevel");
        return false;
    }
    if (wgpu_c_default(228) != (ulong)(value27.powerPreference))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.powerPreference");
        return false;
    }
    if (wgpu_c_default(229) != (ulong)(value27.forceFallbackAdapter))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.forceFallbackAdapter");
        return false;
    }
    if (wgpu_c_default(230) != (ulong)(value27.backendType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.backendType");
        return false;
    }
    if (wgpu_c_default(231) != (ulong)((bool)value27.compatibleSurface))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_ADAPTER_OPTIONS_INIT.compatibleSurface");
        return false;
    }
    if (wgpu_c_default(232) != (ulong)((bool)value28.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(233) != (ulong)(value28.mode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT.mode");
        return false;
    }
    if (wgpu_c_default(234) != (ulong)((bool)value28.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(235) != (ulong)((bool)value28.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(236) != (ulong)((bool)value28.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(237) != (ulong)((bool)value29.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_MODULE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(238) != (ulong)((bool)value29.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_MODULE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(239) != (ulong)(value29.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_MODULE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(240) != (ulong)((bool)value30.chain.next))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_SOURCE_WGSL_INIT.chain.next");
        return false;
    }
    if (wgpu_c_default(241) != (ulong)(value30.chain.sType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_SOURCE_WGSL_INIT.chain.sType");
        return false;
    }
    if (wgpu_c_default(242) != (ulong)((bool)value30.code.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_SOURCE_WGSL_INIT.code.data");
        return false;
    }
    if (wgpu_c_default(243) != (ulong)(value30.code.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SHADER_SOURCE_WGSL_INIT.code.length");
        return false;
    }
    if (wgpu_c_default(244) != (ulong)((bool)value31.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_STRING_VIEW_INIT.data");
        return false;
    }
    if (wgpu_c_default(245) != (ulong)(value31.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_STRING_VIEW_INIT.length");
        return false;
    }
    if (wgpu_c_default(246) != (ulong)((bool)value32.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(247) != (ulong)(value32.usages))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.usages");
        return false;
    }
    if (wgpu_c_default(248) != (ulong)(value32.formatCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.formatCount");
        return false;
    }
    if (wgpu_c_default(249) != (ulong)((bool)value32.formats))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.formats");
        return false;
    }
    if (wgpu_c_default(250) != (ulong)(value32.presentModeCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.presentModeCount");
        return false;
    }
    if (wgpu_c_default(251) != (ulong)((bool)value32.presentModes))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.presentModes");
        return false;
    }
    if (wgpu_c_default(252) != (ulong)(value32.alphaModeCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.alphaModeCount");
        return false;
    }
    if (wgpu_c_default(253) != (ulong)((bool)value32.alphaModes))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CAPABILITIES_INIT.alphaModes");
        return false;
    }
    if (wgpu_c_default(254) != (ulong)((bool)value33.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(255) != (ulong)((bool)value33.device))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.device");
        return false;
    }
    if (wgpu_c_default(256) != (ulong)(value33.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.format");
        return false;
    }
    if (wgpu_c_default(257) != (ulong)(value33.usage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.usage");
        return false;
    }
    if (wgpu_c_default(258) != (ulong)(value33.width))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.width");
        return false;
    }
    if (wgpu_c_default(259) != (ulong)(value33.height))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.height");
        return false;
    }
    if (wgpu_c_default(260) != (ulong)(value33.viewFormatCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.viewFormatCount");
        return false;
    }
    if (wgpu_c_default(261) != (ulong)((bool)value33.viewFormats))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.viewFormats");
        return false;
    }
    if (wgpu_c_default(262) != (ulong)(value33.alphaMode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.alphaMode");
        return false;
    }
    if (wgpu_c_default(263) != (ulong)(value33.presentMode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_CONFIGURATION_INIT.presentMode");
        return false;
    }
    if (wgpu_c_default(264) != (ulong)((bool)value34.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(265) != (ulong)((bool)value34.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(266) != (ulong)(value34.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(267) != (ulong)((bool)value35.chain.next))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT.chain.next");
        return false;
    }
    if (wgpu_c_default(268) != (ulong)(value35.chain.sType))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT.chain.sType");
        return false;
    }
    if (wgpu_c_default(269) != (ulong)((bool)value35.hinstance))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT.hinstance");
        return false;
    }
    if (wgpu_c_default(270) != (ulong)((bool)value35.hwnd))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT.hwnd");
        return false;
    }
    if (wgpu_c_default(271) != (ulong)((bool)value36.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_TEXTURE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(272) != (ulong)((bool)value36.texture))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_TEXTURE_INIT.texture");
        return false;
    }
    if (wgpu_c_default(273) != (ulong)(value36.status))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_SURFACE_TEXTURE_INIT.status");
        return false;
    }
    if (wgpu_c_default(274) != (ulong)(value37.layout.offset))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_INFO_INIT.layout.offset");
        return false;
    }
    if (wgpu_c_default(275) != (ulong)(value37.layout.bytesPerRow))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_INFO_INIT.layout.bytesPerRow");
        return false;
    }
    if (wgpu_c_default(276) != (ulong)(value37.layout.rowsPerImage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_INFO_INIT.layout.rowsPerImage");
        return false;
    }
    if (wgpu_c_default(277) != (ulong)((bool)value37.buffer))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_INFO_INIT.buffer");
        return false;
    }
    if (wgpu_c_default(278) != (ulong)(value38.offset))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT.offset");
        return false;
    }
    if (wgpu_c_default(279) != (ulong)(value38.bytesPerRow))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT.bytesPerRow");
        return false;
    }
    if (wgpu_c_default(280) != (ulong)(value38.rowsPerImage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_BUFFER_LAYOUT_INIT.rowsPerImage");
        return false;
    }
    if (wgpu_c_default(281) != (ulong)((bool)value39.texture))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.texture");
        return false;
    }
    if (wgpu_c_default(282) != (ulong)(value39.mipLevel))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.mipLevel");
        return false;
    }
    if (wgpu_c_default(283) != (ulong)(value39.origin.x))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.origin.x");
        return false;
    }
    if (wgpu_c_default(284) != (ulong)(value39.origin.y))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.origin.y");
        return false;
    }
    if (wgpu_c_default(285) != (ulong)(value39.origin.z))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.origin.z");
        return false;
    }
    if (wgpu_c_default(286) != (ulong)(value39.aspect))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXEL_COPY_TEXTURE_INFO_INIT.aspect");
        return false;
    }
    if (wgpu_c_default(287) != (ulong)((bool)value40.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(288) != (ulong)((bool)value40.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(289) != (ulong)(value40.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(290) != (ulong)(value40.usage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.usage");
        return false;
    }
    if (wgpu_c_default(291) != (ulong)(value40.dimension))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.dimension");
        return false;
    }
    if (wgpu_c_default(292) != (ulong)(value40.size.width))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.size.width");
        return false;
    }
    if (wgpu_c_default(293) != (ulong)(value40.size.height))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.size.height");
        return false;
    }
    if (wgpu_c_default(294) != (ulong)(value40.size.depthOrArrayLayers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.size.depthOrArrayLayers");
        return false;
    }
    if (wgpu_c_default(295) != (ulong)(value40.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.format");
        return false;
    }
    if (wgpu_c_default(296) != (ulong)(value40.mipLevelCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.mipLevelCount");
        return false;
    }
    if (wgpu_c_default(297) != (ulong)(value40.sampleCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.sampleCount");
        return false;
    }
    if (wgpu_c_default(298) != (ulong)(value40.viewFormatCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.viewFormatCount");
        return false;
    }
    if (wgpu_c_default(299) != (ulong)((bool)value40.viewFormats))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_DESCRIPTOR_INIT.viewFormats");
        return false;
    }
    if (wgpu_c_default(300) != (ulong)((bool)value41.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(301) != (ulong)((bool)value41.label.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.label.data");
        return false;
    }
    if (wgpu_c_default(302) != (ulong)(value41.label.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.label.length");
        return false;
    }
    if (wgpu_c_default(303) != (ulong)(value41.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.format");
        return false;
    }
    if (wgpu_c_default(304) != (ulong)(value41.dimension))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.dimension");
        return false;
    }
    if (wgpu_c_default(305) != (ulong)(value41.baseMipLevel))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.baseMipLevel");
        return false;
    }
    if (wgpu_c_default(306) != (ulong)(value41.mipLevelCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.mipLevelCount");
        return false;
    }
    if (wgpu_c_default(307) != (ulong)(value41.baseArrayLayer))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.baseArrayLayer");
        return false;
    }
    if (wgpu_c_default(308) != (ulong)(value41.arrayLayerCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.arrayLayerCount");
        return false;
    }
    if (wgpu_c_default(309) != (ulong)(value41.aspect))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.aspect");
        return false;
    }
    if (wgpu_c_default(310) != (ulong)(value41.usage))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_TEXTURE_VIEW_DESCRIPTOR_INIT.usage");
        return false;
    }
    if (wgpu_c_default(311) != (ulong)((bool)value42.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(312) != (ulong)((bool)value42.callback))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT.callback");
        return false;
    }
    if (wgpu_c_default(313) != (ulong)((bool)value42.userdata1))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT.userdata1");
        return false;
    }
    if (wgpu_c_default(314) != (ulong)((bool)value42.userdata2))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_UNCAPTURED_ERROR_CALLBACK_INFO_INIT.userdata2");
        return false;
    }
    if (wgpu_c_default(315) != (ulong)((bool)value43.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_ATTRIBUTE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(316) != (ulong)(value43.format))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_ATTRIBUTE_INIT.format");
        return false;
    }
    if (wgpu_c_default(317) != (ulong)(value43.offset))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_ATTRIBUTE_INIT.offset");
        return false;
    }
    if (wgpu_c_default(318) != (ulong)(value43.shaderLocation))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_ATTRIBUTE_INIT.shaderLocation");
        return false;
    }
    if (wgpu_c_default(319) != (ulong)((bool)value44.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_BUFFER_LAYOUT_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(320) != (ulong)(value44.stepMode))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_BUFFER_LAYOUT_INIT.stepMode");
        return false;
    }
    if (wgpu_c_default(321) != (ulong)(value44.arrayStride))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_BUFFER_LAYOUT_INIT.arrayStride");
        return false;
    }
    if (wgpu_c_default(322) != (ulong)(value44.attributeCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_BUFFER_LAYOUT_INIT.attributeCount");
        return false;
    }
    if (wgpu_c_default(323) != (ulong)((bool)value44.attributes))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_BUFFER_LAYOUT_INIT.attributes");
        return false;
    }
    if (wgpu_c_default(324) != (ulong)((bool)value45.nextInChain))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.nextInChain");
        return false;
    }
    if (wgpu_c_default(325) != (ulong)((bool)value45.module_))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.module");
        return false;
    }
    if (wgpu_c_default(326) != (ulong)((bool)value45.entryPoint.data))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.entryPoint.data");
        return false;
    }
    if (wgpu_c_default(327) != (ulong)(value45.entryPoint.length))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.entryPoint.length");
        return false;
    }
    if (wgpu_c_default(328) != (ulong)(value45.constantCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.constantCount");
        return false;
    }
    if (wgpu_c_default(329) != (ulong)((bool)value45.constants))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.constants");
        return false;
    }
    if (wgpu_c_default(330) != (ulong)(value45.bufferCount))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.bufferCount");
        return false;
    }
    if (wgpu_c_default(331) != (ulong)((bool)value45.buffers))
    {
        io::eprintfn("wgpu default mismatch: %s", "WGPU_VERTEX_STATE_INIT.buffers");
        return false;
    }
    io::printn("wgpu C/C3 descriptor defaults verified: 332 fields");
    return true;
}
