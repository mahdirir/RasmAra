// Native Direct3D 12 offscreen shim. Guarded by RASMARA_DX12_NATIVE so default
// builds never reference D3D12 symbols.
#ifndef RASMARA_DX12_SHIM_H
#define RASMARA_DX12_SHIM_H

#ifdef RASMARA_DX12_NATIVE

#include <windows.h>
#include <d3d12.h>
#include <dxgi1_4.h>
#include <d3dcompiler.h>

static int rasmara_dx12_offscreen(const char *spv_dir) {
	(void)spv_dir;
	ID3D12Device *device = NULL;
	HRESULT hr = D3D12CreateDevice(NULL, D3D_FEATURE_LEVEL_11_0,
		&IID_ID3D12Device, (void **)&device);
	if (FAILED(hr) || device == NULL) {
		return 1;
	}
	D3D12_COMMAND_QUEUE_DESC qdesc = {0};
	qdesc.Type = D3D12_COMMAND_LIST_TYPE_DIRECT;
	ID3D12CommandQueue *queue = NULL;
	hr = device->lpVtbl->CreateCommandQueue(device, &qdesc, &IID_ID3D12CommandQueue, (void **)&queue);
	if (FAILED(hr) || queue == NULL) {
		device->lpVtbl->Release(device);
		return 2;
	}
	ID3D12CommandAllocator *alloc = NULL;
	hr = device->lpVtbl->CreateCommandAllocator(device, D3D12_COMMAND_LIST_TYPE_DIRECT,
		&IID_ID3D12CommandAllocator, (void **)&alloc);
	ID3D12GraphicsCommandList *cmd = NULL;
	if (SUCCEEDED(hr) && alloc) {
		hr = device->lpVtbl->CreateCommandList(device, 0, D3D12_COMMAND_LIST_TYPE_DIRECT,
			alloc, NULL, &IID_ID3D12GraphicsCommandList, (void **)&cmd);
	}
	D3D12_DESCRIPTOR_HEAP_DESC hd = {0};
	hd.Type = D3D12_DESCRIPTOR_HEAP_TYPE_RTV;
	hd.NumDescriptors = 1;
	ID3D12DescriptorHeap *heap = NULL;
	if (device) {
		device->lpVtbl->CreateDescriptorHeap(device, &hd, &IID_ID3D12DescriptorHeap, (void **)&heap);
	}
	// upload + readback buffers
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
	if (device) {
		device->lpVtbl->CreateCommittedResource(device, &hp, D3D12_HEAP_FLAG_NONE, &rd,
			D3D12_RESOURCE_STATE_GENERIC_READ, NULL, &IID_ID3D12Resource, (void **)&upload);
	}
	hp.Type = D3D12_HEAP_TYPE_READBACK;
	ID3D12Resource *readback = NULL;
	if (device) {
		device->lpVtbl->CreateCommittedResource(device, &hp, D3D12_HEAP_FLAG_NONE, &rd,
			D3D12_RESOURCE_STATE_COPY_DEST, NULL, &IID_ID3D12Resource, (void **)&readback);
	}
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
#endif // RASMARA_DX12_SHIM_H