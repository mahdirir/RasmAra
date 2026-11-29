// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Native Vulkan scene renderer shim. This is the proven offscreen path from
// examples/vulkan_offscreen.c refactored into a library function: no main(),
// no exit(), every failure is returned as a stable status code. The caller
// supplies SPIR-V words, a flattened vertex/index buffer and one MVP per draw.
#ifndef RASMARA_VK_SCENE_SHIM_H
#define RASMARA_VK_SCENE_SHIM_H

#ifdef RASMARA_VK_NATIVE

#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <vulkan/vulkan.h>

// Return codes for rasmara_vk_render_scene(). 0 means success; the rest are
// stable so the V layer can turn them into descriptive errors.
typedef enum RvsStatus {
	RVS_OK = 0,
	RVS_ERR_ARGS = 1, // bad dimensions, sizes, SPIR-V or draw ranges
	RVS_ERR_VULKAN = 2, // a Vulkan call returned a non-success VkResult
	RVS_ERR_NO_DEVICE = 3, // no physical device / no suitable memory type
	RVS_ERR_NO_QUEUE = 4, // no queue family with VK_QUEUE_GRAPHICS_BIT
	RVS_ERR_NO_MEMORY_TYPE = 5, // no memory type satisfies the requested properties
	RVS_ERR_SHADER = 6 // shader module creation failed
} RvsStatus;

// All Vulkan objects live in one struct so a single cleanup path can release
// exactly the resources that were created before a failure.
typedef struct RvsCtx {
	VkInstance inst;
	VkPhysicalDevice pd;
	VkDevice dev;
	VkQueue queue;
	uint32_t qfi;
	VkBuffer vbuf;
	VkDeviceMemory vmem;
	VkBuffer ibuf;
	VkDeviceMemory ibmem;
	VkImage img;
	VkDeviceMemory imgmem;
	VkImageView view;
	VkBuffer rbuf;
	VkDeviceMemory rmem;
	VkRenderPass rp;
	VkFramebuffer fb;
	VkShaderModule vsm;
	VkShaderModule fsm;
	VkPipelineLayout pl;
	VkPipeline pipe;
	VkCommandPool pool;
	VkCommandBuffer cmd;
	VkFence fence;
} RvsCtx;

// rvs_find_mem returns UINT32_MAX when no memory type matches. It never
// terminates the process; the caller converts that into RVS_ERR_NO_MEMORY_TYPE.
static uint32_t rvs_find_mem(VkPhysicalDevice pd, uint32_t bits, VkMemoryPropertyFlags props) {
	VkPhysicalDeviceMemoryProperties mp;
	vkGetPhysicalDeviceMemoryProperties(pd, &mp);
	for (uint32_t i = 0; i < mp.memoryTypeCount; i++) {
		if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & props) == props) {
			return i;
		}
	}
	return UINT32_MAX;
}

// rvs_create_buffer allocates host-visible, host-coherent memory so the V
// caller's bytes can be memcpy'd in without a staging buffer or extra barrier.
static int rvs_create_buffer(RvsCtx *c, VkDeviceSize size, VkBufferUsageFlags usage, VkBuffer *buf, VkDeviceMemory *mem) {
	VkBufferCreateInfo bci = {0};
	bci.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO;
	bci.size = size;
	bci.usage = usage;
	bci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
	if (vkCreateBuffer(c->dev, &bci, NULL, buf) != VK_SUCCESS) {
		return RVS_ERR_VULKAN;
	}
	VkMemoryRequirements mr;
	vkGetBufferMemoryRequirements(c->dev, *buf, &mr);
	uint32_t mt = rvs_find_mem(c->pd, mr.memoryTypeBits, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
	if (mt == UINT32_MAX) {
		return RVS_ERR_NO_MEMORY_TYPE;
	}
	VkMemoryAllocateInfo mai = {0};
	mai.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO;
	mai.allocationSize = mr.size;
	mai.memoryTypeIndex = mt;
	if (vkAllocateMemory(c->dev, &mai, NULL, mem) != VK_SUCCESS) {
		return RVS_ERR_VULKAN;
	}
	if (vkBindBufferMemory(c->dev, *buf, *mem, 0) != VK_SUCCESS) {
		return RVS_ERR_VULKAN;
	}
	return RVS_OK;
}

// rvs_cleanup releases every non-null handle in reverse creation order and is
// safe to call on a partially initialised context.
static void rvs_cleanup(RvsCtx *c) {
	if (c->fence != VK_NULL_HANDLE) vkDestroyFence(c->dev, c->fence, NULL);
	if (c->cmd != VK_NULL_HANDLE) vkFreeCommandBuffers(c->dev, c->pool, 1, &c->cmd);
	if (c->pool != VK_NULL_HANDLE) vkDestroyCommandPool(c->dev, c->pool, NULL);
	if (c->pipe != VK_NULL_HANDLE) vkDestroyPipeline(c->dev, c->pipe, NULL);
	if (c->pl != VK_NULL_HANDLE) vkDestroyPipelineLayout(c->dev, c->pl, NULL);
	if (c->vsm != VK_NULL_HANDLE) vkDestroyShaderModule(c->dev, c->vsm, NULL);
	if (c->fsm != VK_NULL_HANDLE) vkDestroyShaderModule(c->dev, c->fsm, NULL);
	if (c->fb != VK_NULL_HANDLE) vkDestroyFramebuffer(c->dev, c->fb, NULL);
	if (c->rp != VK_NULL_HANDLE) vkDestroyRenderPass(c->dev, c->rp, NULL);
	if (c->view != VK_NULL_HANDLE) vkDestroyImageView(c->dev, c->view, NULL);
	if (c->img != VK_NULL_HANDLE) vkDestroyImage(c->dev, c->img, NULL);
	if (c->imgmem != VK_NULL_HANDLE) vkFreeMemory(c->dev, c->imgmem, NULL);
	if (c->vbuf != VK_NULL_HANDLE) vkDestroyBuffer(c->dev, c->vbuf, NULL);
	if (c->vmem != VK_NULL_HANDLE) vkFreeMemory(c->dev, c->vmem, NULL);
	if (c->ibuf != VK_NULL_HANDLE) vkDestroyBuffer(c->dev, c->ibuf, NULL);
	if (c->ibmem != VK_NULL_HANDLE) vkFreeMemory(c->dev, c->ibmem, NULL);
	if (c->rbuf != VK_NULL_HANDLE) vkDestroyBuffer(c->dev, c->rbuf, NULL);
	if (c->rmem != VK_NULL_HANDLE) vkFreeMemory(c->dev, c->rmem, NULL);
	if (c->dev != VK_NULL_HANDLE) vkDestroyDevice(c->dev, NULL);
	if (c->inst != VK_NULL_HANDLE) vkDestroyInstance(c->inst, NULL);
}

#define RVS_TRY(call, code) do { \
	VkResult rvs_r_ = (call); \
	if (rvs_r_ != VK_SUCCESS) { status = (code); goto done; } \
} while (0)

// rasmara_vk_render_scene draws every supplied model into an offscreen RGBA8
// image and copies it into out_pixels (length out_size, at least width*height*4).
// vertices holds 3 floats (x,y,z) per vertex; indices is one u32 per index;
// mvps holds 16 column-major floats per draw; draw_ranges has two u32 per draw
// (first_index, index_count). No process-wide state, main() or exit() exists.
static int rasmara_vk_render_scene(
	const uint32_t *vert_spv, uint64_t vert_words,
	const uint32_t *frag_spv, uint64_t frag_words,
	const float *vertices, uint64_t vertex_count,
	const uint32_t *indices, uint64_t index_count,
	const float *mvps, uint64_t draw_count,
	const uint32_t *draw_ranges,
	uint32_t width, uint32_t height,
	unsigned char *out_pixels, uint64_t out_size) {
	RvsCtx c;
	memset(&c, 0, sizeof(c));
	int status = RVS_OK;

	if (vert_spv == NULL || frag_spv == NULL || out_pixels == NULL) return RVS_ERR_ARGS;
	if (vert_words == 0 || frag_words == 0 || width == 0 || height == 0) return RVS_ERR_ARGS;
	uint64_t needed = (uint64_t)width * (uint64_t)height * 4u;
	if (out_size < needed) return RVS_ERR_ARGS;
	if (vertex_count > UINT64_MAX / 3u || index_count > UINT64_MAX / 4u) return RVS_ERR_ARGS;
	uint64_t vbytes = vertex_count * 3u * (uint64_t)sizeof(float);
	uint64_t ibytes = index_count * (uint64_t)sizeof(uint32_t);
	if (draw_count > 0 && (vertices == NULL || indices == NULL || mvps == NULL || draw_ranges == NULL)) {
		return RVS_ERR_ARGS;
	}
	for (uint64_t i = 0; i < draw_count; i++) {
		uint64_t first = draw_ranges[2u * i];
		uint64_t cnt = draw_ranges[2u * i + 1u];
		if (cnt == 0 || first + cnt > index_count) return RVS_ERR_ARGS;
	}

	// instance, physical device, logical device, graphics queue
	VkApplicationInfo app = {0};
	app.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO;
	app.pApplicationName = "rasmara_vk_scene";
	app.apiVersion = VK_API_VERSION_1_0;
	VkInstanceCreateInfo ici = {0};
	ici.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
	ici.pApplicationInfo = &app;
	RVS_TRY(vkCreateInstance(&ici, NULL, &c.inst), RVS_ERR_VULKAN);

	uint32_t pd_count = 0;
	RVS_TRY(vkEnumeratePhysicalDevices(c.inst, &pd_count, NULL), RVS_ERR_VULKAN);
	if (pd_count == 0) {
		status = RVS_ERR_NO_DEVICE;
		goto done;
	}
	VkPhysicalDevice *pds = (VkPhysicalDevice *)malloc(sizeof(VkPhysicalDevice) * pd_count);
	if (pds == NULL) {
		status = RVS_ERR_NO_MEMORY_TYPE;
		goto done;
	}
	RVS_TRY(vkEnumeratePhysicalDevices(c.inst, &pd_count, pds), RVS_ERR_VULKAN);
	c.pd = pds[0];
	free(pds);

	uint32_t qf_count = 0;
	vkGetPhysicalDeviceQueueFamilyProperties(c.pd, &qf_count, NULL);
	VkQueueFamilyProperties *qfp = (VkQueueFamilyProperties *)malloc(sizeof(VkQueueFamilyProperties) * qf_count);
	if (qfp == NULL) {
		status = RVS_ERR_NO_MEMORY_TYPE;
		goto done;
	}
	vkGetPhysicalDeviceQueueFamilyProperties(c.pd, &qf_count, qfp);
	c.qfi = UINT32_MAX;
	for (uint32_t i = 0; i < qf_count; i++) {
		if (qfp[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) {
			c.qfi = i;
			break;
		}
	}
	free(qfp);
	if (c.qfi == UINT32_MAX) {
		status = RVS_ERR_NO_QUEUE;
		goto done;
	}

	float prio = 1.0f;
	VkDeviceQueueCreateInfo dqci = {0};
	dqci.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO;
	dqci.queueFamilyIndex = c.qfi;
	dqci.queueCount = 1;
	dqci.pQueuePriorities = &prio;
	VkDeviceCreateInfo dci = {0};
	dci.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO;
	dci.queueCreateInfoCount = 1;
	dci.pQueueCreateInfos = &dqci;
	RVS_TRY(vkCreateDevice(c.pd, &dci, NULL, &c.dev), RVS_ERR_VULKAN);
	vkGetDeviceQueue(c.dev, c.qfi, 0, &c.queue);

	// geometry buffers: host visible + coherent, so a plain memcpy is enough
	VkDeviceSize zero_off = 0;
	if (vbytes > 0) {
		status = rvs_create_buffer(&c, (VkDeviceSize)vbytes, VK_BUFFER_USAGE_VERTEX_BUFFER_BIT, &c.vbuf, &c.vmem);
		if (status != RVS_OK) goto done;
		void *dst = NULL;
		RVS_TRY(vkMapMemory(c.dev, c.vmem, 0, (VkDeviceSize)vbytes, 0, &dst), RVS_ERR_VULKAN);
		memcpy(dst, vertices, (size_t)vbytes);
		vkUnmapMemory(c.dev, c.vmem);
	}
	if (ibytes > 0) {
		status = rvs_create_buffer(&c, (VkDeviceSize)ibytes, VK_BUFFER_USAGE_INDEX_BUFFER_BIT, &c.ibuf, &c.ibmem);
		if (status != RVS_OK) goto done;
		void *dst = NULL;
		RVS_TRY(vkMapMemory(c.dev, c.ibmem, 0, (VkDeviceSize)ibytes, 0, &dst), RVS_ERR_VULKAN);
		memcpy(dst, indices, (size_t)ibytes);
		vkUnmapMemory(c.dev, c.ibmem);
	}

	// offscreen RGBA8 color image
	VkImageCreateInfo imgci = {0};
	imgci.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO;
	imgci.imageType = VK_IMAGE_TYPE_2D;
	imgci.format = VK_FORMAT_R8G8B8A8_UNORM;
	imgci.extent.width = width;
	imgci.extent.height = height;
	imgci.extent.depth = 1;
	imgci.mipLevels = 1;
	imgci.arrayLayers = 1;
	imgci.samples = VK_SAMPLE_COUNT_1_BIT;
	imgci.tiling = VK_IMAGE_TILING_OPTIMAL;
	imgci.usage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
	imgci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
	imgci.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
	RVS_TRY(vkCreateImage(c.dev, &imgci, NULL, &c.img), RVS_ERR_VULKAN);
	VkMemoryRequirements mr;
	vkGetImageMemoryRequirements(c.dev, c.img, &mr);
	uint32_t imgmt = rvs_find_mem(c.pd, mr.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
	if (imgmt == UINT32_MAX) {
		status = RVS_ERR_NO_MEMORY_TYPE;
		goto done;
	}
	VkMemoryAllocateInfo imai = {0};
	imai.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO;
	imai.allocationSize = mr.size;
	imai.memoryTypeIndex = imgmt;
	RVS_TRY(vkAllocateMemory(c.dev, &imai, NULL, &c.imgmem), RVS_ERR_VULKAN);
	RVS_TRY(vkBindImageMemory(c.dev, c.img, c.imgmem, 0), RVS_ERR_VULKAN);
	VkImageViewCreateInfo ivci = {0};
	ivci.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO;
	ivci.image = c.img;
	ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
	ivci.format = VK_FORMAT_R8G8B8A8_UNORM;
	ivci.subresourceRange.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
	ivci.subresourceRange.levelCount = 1;
	ivci.subresourceRange.layerCount = 1;
	RVS_TRY(vkCreateImageView(c.dev, &ivci, NULL, &c.view), RVS_ERR_VULKAN);

	// readback buffer in host-visible coherent memory
	status = rvs_create_buffer(&c, (VkDeviceSize)needed, VK_BUFFER_USAGE_TRANSFER_DST_BIT, &c.rbuf, &c.rmem);
	if (status != RVS_OK) goto done;

	// render pass: clear -> draw -> TRANSFER_SRC_OPTIMAL for readback
	VkAttachmentDescription att = {0};
	att.format = VK_FORMAT_R8G8B8A8_UNORM;
	att.samples = VK_SAMPLE_COUNT_1_BIT;
	att.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
	att.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
	att.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
	att.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
	att.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
	att.finalLayout = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
	VkAttachmentReference attref = {0};
	attref.attachment = 0;
	attref.layout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
	VkSubpassDescription sub = {0};
	sub.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
	sub.colorAttachmentCount = 1;
	sub.pColorAttachments = &attref;
	VkSubpassDependency dep = {0};
	dep.srcSubpass = VK_SUBPASS_EXTERNAL;
	dep.dstSubpass = 0;
	dep.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
	dep.dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
	dep.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
	VkRenderPassCreateInfo rpci = {0};
	rpci.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO;
	rpci.attachmentCount = 1;
	rpci.pAttachments = &att;
	rpci.subpassCount = 1;
	rpci.pSubpasses = &sub;
	rpci.dependencyCount = 1;
	rpci.pDependencies = &dep;
	RVS_TRY(vkCreateRenderPass(c.dev, &rpci, NULL, &c.rp), RVS_ERR_VULKAN);
	VkFramebufferCreateInfo fbci = {0};
	fbci.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO;
	fbci.renderPass = c.rp;
	fbci.attachmentCount = 1;
	fbci.pAttachments = &c.view;
	fbci.width = width;
	fbci.height = height;
	fbci.layers = 1;
	RVS_TRY(vkCreateFramebuffer(c.dev, &fbci, NULL, &c.fb), RVS_ERR_VULKAN);

	// shaders are supplied as SPIR-V words, never read from disk here
	VkShaderModuleCreateInfo smci = {0};
	smci.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
	smci.codeSize = (size_t)vert_words * sizeof(uint32_t);
	smci.pCode = vert_spv;
	RVS_TRY(vkCreateShaderModule(c.dev, &smci, NULL, &c.vsm), RVS_ERR_SHADER);
	smci.codeSize = (size_t)frag_words * sizeof(uint32_t);
	smci.pCode = frag_spv;
	RVS_TRY(vkCreateShaderModule(c.dev, &smci, NULL, &c.fsm), RVS_ERR_SHADER);
	VkPipelineShaderStageCreateInfo stages[2] = {0};
	stages[0].sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
	stages[0].stage = VK_SHADER_STAGE_VERTEX_BIT;
	stages[0].module = c.vsm;
	stages[0].pName = "main";
	stages[1].sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
	stages[1].stage = VK_SHADER_STAGE_FRAGMENT_BIT;
	stages[1].module = c.fsm;
	stages[1].pName = "main";

	// location 0 = vec3 position; one push constant holds the 4x4 MVP matrix
	VkVertexInputBindingDescription bind = {0, 3u * (uint32_t)sizeof(float), VK_VERTEX_INPUT_RATE_VERTEX};
	VkVertexInputAttributeDescription attr = {0, 0, VK_FORMAT_R32G32B32_SFLOAT, 0};
	VkPipelineVertexInputStateCreateInfo vi = {0};
	vi.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO;
	vi.vertexBindingDescriptionCount = 1;
	vi.pVertexBindingDescriptions = &bind;
	vi.vertexAttributeDescriptionCount = 1;
	vi.pVertexAttributeDescriptions = &attr;
	VkPipelineInputAssemblyStateCreateInfo ia = {0};
	ia.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO;
	ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
	VkViewport vp = {0};
	vp.width = (float)width;
	vp.height = (float)height;
	vp.maxDepth = 1.0f;
	VkRect2D sc = {0};
	sc.extent.width = width;
	sc.extent.height = height;
	VkPipelineViewportStateCreateInfo vps = {0};
	vps.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO;
	vps.viewportCount = 1;
	vps.pViewports = &vp;
	vps.scissorCount = 1;
	vps.pScissors = &sc;
	VkPipelineRasterizationStateCreateInfo rs = {0};
	rs.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO;
	rs.polygonMode = VK_POLYGON_MODE_FILL;
	rs.cullMode = VK_CULL_MODE_NONE;
	rs.frontFace = VK_FRONT_FACE_CLOCKWISE;
	rs.lineWidth = 1.0f;
	VkPipelineMultisampleStateCreateInfo ms = {0};
	ms.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO;
	ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
	VkPipelineColorBlendAttachmentState cba = {0};
	cba.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;
	VkPipelineColorBlendStateCreateInfo cb = {0};
	cb.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO;
	cb.attachmentCount = 1;
	cb.pAttachments = &cba;
	VkPushConstantRange pcr = {0};
	pcr.stageFlags = VK_SHADER_STAGE_VERTEX_BIT;
	pcr.offset = 0;
	pcr.size = 16u * (uint32_t)sizeof(float);
	VkPipelineLayoutCreateInfo plci = {0};
	plci.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO;
	plci.pushConstantRangeCount = 1;
	plci.pPushConstantRanges = &pcr;
	RVS_TRY(vkCreatePipelineLayout(c.dev, &plci, NULL, &c.pl), RVS_ERR_VULKAN);
	VkGraphicsPipelineCreateInfo gpci = {0};
	gpci.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO;
	gpci.stageCount = 2;
	gpci.pStages = stages;
	gpci.pVertexInputState = &vi;
	gpci.pInputAssemblyState = &ia;
	gpci.pViewportState = &vps;
	gpci.pRasterizationState = &rs;
	gpci.pMultisampleState = &ms;
	gpci.pColorBlendState = &cb;
	gpci.layout = c.pl;
	gpci.renderPass = c.rp;
	gpci.subpass = 0;
	RVS_TRY(vkCreateGraphicsPipelines(c.dev, VK_NULL_HANDLE, 1, &gpci, NULL, &c.pipe), RVS_ERR_VULKAN);

	// one command buffer: draw every model, then copy the image to host memory
	VkCommandPoolCreateInfo cpci = {0};
	cpci.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO;
	cpci.queueFamilyIndex = c.qfi;
	RVS_TRY(vkCreateCommandPool(c.dev, &cpci, NULL, &c.pool), RVS_ERR_VULKAN);
	VkCommandBufferAllocateInfo cbai = {0};
	cbai.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
	cbai.commandPool = c.pool;
	cbai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
	cbai.commandBufferCount = 1;
	RVS_TRY(vkAllocateCommandBuffers(c.dev, &cbai, &c.cmd), RVS_ERR_VULKAN);
	VkCommandBufferBeginInfo bi = {0};
	bi.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
	RVS_TRY(vkBeginCommandBuffer(c.cmd, &bi), RVS_ERR_VULKAN);

	VkClearValue clear = {0};
	clear.color.float32[0] = 0.0f;
	clear.color.float32[1] = 0.0f;
	clear.color.float32[2] = 0.0f;
	clear.color.float32[3] = 1.0f;
	VkRenderPassBeginInfo rpbi = {0};
	rpbi.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO;
	rpbi.renderPass = c.rp;
	rpbi.framebuffer = c.fb;
	rpbi.renderArea.extent.width = width;
	rpbi.renderArea.extent.height = height;
	rpbi.clearValueCount = 1;
	rpbi.pClearValues = &clear;
	vkCmdBeginRenderPass(c.cmd, &rpbi, VK_SUBPASS_CONTENTS_INLINE);
	vkCmdBindPipeline(c.cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, c.pipe);
	if (c.vbuf != VK_NULL_HANDLE) vkCmdBindVertexBuffers(c.cmd, 0, 1, &c.vbuf, &zero_off);
	if (c.ibuf != VK_NULL_HANDLE) vkCmdBindIndexBuffer(c.cmd, c.ibuf, 0, VK_INDEX_TYPE_UINT32);
	for (uint64_t i = 0; i < draw_count; i++) {
		vkCmdPushConstants(c.cmd, c.pl, VK_SHADER_STAGE_VERTEX_BIT, 0,
			(uint32_t)(16u * sizeof(float)), &mvps[16u * i]);
		vkCmdDrawIndexed(c.cmd, draw_ranges[2u * i + 1u], 1, draw_ranges[2u * i], 0, 0);
	}
	vkCmdEndRenderPass(c.cmd);

	VkBufferImageCopy region = {0};
	region.imageSubresource.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
	region.imageSubresource.layerCount = 1;
	region.imageExtent.width = width;
	region.imageExtent.height = height;
	region.imageExtent.depth = 1;
	vkCmdCopyImageToBuffer(c.cmd, c.img, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, c.rbuf, 1, &region);
	VkBufferMemoryBarrier bmb = {0};
	bmb.sType = VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER;
	bmb.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
	bmb.dstAccessMask = VK_ACCESS_HOST_READ_BIT;
	bmb.buffer = c.rbuf;
	bmb.offset = 0;
	bmb.size = (VkDeviceSize)needed;
	vkCmdPipelineBarrier(c.cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT,
		0, 0, NULL, 1, &bmb, 0, NULL);
	RVS_TRY(vkEndCommandBuffer(c.cmd), RVS_ERR_VULKAN);

	VkFenceCreateInfo fci = {0};
	fci.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO;
	RVS_TRY(vkCreateFence(c.dev, &fci, NULL, &c.fence), RVS_ERR_VULKAN);
	VkSubmitInfo si = {0};
	si.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO;
	si.commandBufferCount = 1;
	si.pCommandBuffers = &c.cmd;
	RVS_TRY(vkQueueSubmit(c.queue, 1, &si, c.fence), RVS_ERR_VULKAN);
	RVS_TRY(vkWaitForFences(c.dev, 1, &c.fence, VK_TRUE, UINT64_MAX), RVS_ERR_VULKAN);

	void *mapped = NULL;
	RVS_TRY(vkMapMemory(c.dev, c.rmem, 0, (VkDeviceSize)needed, 0, &mapped), RVS_ERR_VULKAN);
	memcpy(out_pixels, mapped, (size_t)needed);
	vkUnmapMemory(c.dev, c.rmem);

done:
	rvs_cleanup(&c);
	return status;
}

#undef RVS_TRY

#endif // RASMARA_VK_NATIVE
#endif // RASMARA_VK_SCENE_SHIM_H
