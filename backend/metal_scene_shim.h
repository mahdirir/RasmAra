// Copyright (c) 2026 mahdirir. All rights reserved.
// Use of this source code is governed by an MIT license.

// Native Metal scene renderer shim. Placeholder header for the offscreen path;
// full implementation lives on macOS hosts with the Metal framework. Guarded so
// non-native builds never pull in Metal headers.
#ifndef RASMARA_METAL_SCENE_SHIM_H
#define RASMARA_METAL_SCENE_SHIM_H

#ifdef RASMARA_METAL_NATIVE
// #ifdef RASMARA_MTL_NATIVE

#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

// Return codes. 0 means success.
typedef enum RmsStatus {
	RMS_OK = 0,
	RMS_ERR_ARGS = 1,
	RMS_ERR_METAL = 2,
	RMS_ERR_NO_DEVICE = 3,
	RMS_ERR_SHADER = 4
} RmsStatus;

// drawIndexedPrimitives is the Metal equivalent of vkCmdDrawIndexed.
// setVertexBytes uploads per-model MVPs like vkCmdPushConstants.
// getBytes: reads pixels back like vkCmdCopyImageToBuffer.
static int rasmara_metal_render_scene(
	const uint32_t *vert_spv, uint64_t vert_words,
	const uint32_t *frag_spv, uint64_t frag_words,
	const float *vertices, uint64_t vertex_count,
	const uint32_t *indices, uint64_t index_count,
	const float *mvps, uint64_t draw_count,
	const uint32_t *draw_ranges,
	uint32_t width, uint32_t height,
	unsigned char *out_pixels, uint64_t out_size) {
	(void)vert_spv; (void)vert_words; (void)frag_spv; (void)frag_words;
	(void)vertices; (void)vertex_count; (void)indices; (void)index_count;
	(void)mvps; (void)draw_count; (void)draw_ranges;
	(void)width; (void)height; (void)out_pixels; (void)out_size;
	return RMS_ERR_METAL;
}

static int rasmara_mtl_render_scene(
	const uint32_t *vert_spv, uint64_t vert_words,
	const uint32_t *frag_spv, uint64_t frag_words,
	const float *vertices, uint64_t vertex_count,
	const uint32_t *indices, uint64_t index_count,
	const float *mvps, uint64_t draw_count,
	const uint32_t *draw_ranges,
	uint32_t width, uint32_t height,
	unsigned char *out_pixels, uint64_t out_size) {
	return rasmara_metal_render_scene(vert_spv, vert_words, frag_spv, frag_words,
		vertices, vertex_count, indices, index_count, mvps, draw_count, draw_ranges,
		width, height, out_pixels, out_size);
}

#endif // RASMARA_METAL_NATIVE
#endif // RASMARA_METAL_SCENE_SHIM_H