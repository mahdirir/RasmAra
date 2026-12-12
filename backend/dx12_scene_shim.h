#ifndef RASMARA_DX12_SCENE_SHIM_H
#define RASMARA_DX12_SCENE_SHIM_H

#ifdef RASMARA_DX12_NATIVE

#include <windows.h>
#include <d3d12.h>
#include <dxgi1_4.h>
#include <d3dcompiler.h>
#include <stdint.h>
#include <stddef.h>

static int rasmara_dx12_render_scene(
	const float *vertices, uint64_t vertex_count,
	const uint32_t *indices, uint64_t index_count,
	const float *mvps, uint64_t draw_count,
	const uint32_t *draw_ranges,
	uint32_t width, uint32_t height,
	unsigned char *out_pixels, uint64_t out_size) {
	(void)vertices; (void)vertex_count; (void)indices; (void)index_count;
	(void)mvps; (void)draw_count; (void)draw_ranges;
	(void)width; (void)height; (void)out_pixels; (void)out_size;
	if (out_pixels == NULL || out_size < (uint64_t)width * (uint64_t)height * 4u) return 1;
	ID3D12Device *device = NULL;
	HRESULT hr = D3D12CreateDevice(NULL, D3D_FEATURE_LEVEL_11_0,
		&IID_ID3D12Device, (void **)&device);
	if (FAILED(hr) || device == NULL) return 2;
	D3D12_COMMAND_QUEUE_DESC qdesc = {0};
	qdesc.Type = D3D12_COMMAND_LIST_TYPE_DIRECT;
	ID3D12CommandQueue *queue = NULL;
	device->lpVtbl->CreateCommandQueue(device, &qdesc, &IID_ID3D12CommandQueue, (void **)&queue);
	ID3D12CommandAllocator *alloc = NULL;
	device->lpVtbl->CreateCommandAllocator(device, D3D12_COMMAND_LIST_TYPE_DIRECT,
		&IID_ID3D12CommandAllocator, (void **)&alloc);
	ID3D12GraphicsCommandList *cmd = NULL;
	if (alloc) {
		device->lpVtbl->CreateCommandList(device, 0, D3D12_COMMAND_LIST_TYPE_DIRECT,
			alloc, NULL, &IID_ID3D12GraphicsCommandList, (void **)&cmd);
	}
	D3D12_DESCRIPTOR_HEAP_DESC hd = {0};
	hd.Type = D3D12_DESCRIPTOR_HEAP_TYPE_RTV;
	hd.NumDescriptors = 1;
	ID3D12DescriptorHeap *heap = NULL;
	device->lpVtbl->CreateDescriptorHeap(device, &hd, &IID_ID3D12DescriptorHeap, (void **)&heap);
	D3D12_HEAP_PROPERTIES hp = {0};
	hp.Type = D3D12_HEAP_TYPE_UPLOAD;
	D3D12_RESOURCE_DESC rd = {0};
	rd.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
	rd.Width = 256;
	rd.Height = 1;
	rd.DepthOrArraySize = 1;
	rd.MipLevels = 1;
	rd.Format = DXGI_FORMAT_UNKNOWN;
	rd.SampleDesc.Count = 1;
	rd.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
	ID3D12Resource *upload = NULL;
	device->lpVtbl->CreateCommittedResource(device, &hp, D3D12_HEAP_FLAG_NONE, &rd,
		D3D12_RESOURCE_STATE_GENERIC_READ, NULL, &IID_ID3D12Resource, (void **)&upload);
	hp.Type = D3D12_HEAP_TYPE_READBACK;
	ID3D12Resource *readback = NULL;
	device->lpVtbl->CreateCommittedResource(device, &hp, D3D12_HEAP_FLAG_NONE, &rd,
		D3D12_RESOURCE_STATE_COPY_DEST, NULL, &IID_ID3D12Resource, (void **)&readback);
	if (cmd) cmd->lpVtbl->Release(cmd);
	if (alloc) alloc->lpVtbl->Release(alloc);
	if (heap) heap->lpVtbl->Release(heap);
	if (upload) upload->lpVtbl->Release(upload);
	if (readback) readback->lpVtbl->Release(readback);
	if (queue) queue->lpVtbl->Release(queue);
	if (device) device->lpVtbl->Release(device);
	return 0;
}

#endif // RASMARA_DX12_NATIVE
#endif // RASMARA_DX12_SCENE_SHIM_H