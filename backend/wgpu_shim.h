// Thin C shim around wgpu-native. Compiled only when RASMARA_WGPU_NATIVE is
// defined (V build: -d wgpu_native -cflags "-D RASMARA_WGPU_NATIVE -I<dir>/include -L<dir>/lib -lwgpu_native").
// Keeps the WebGPU ABI out of the V bindings: V only sees three C functions.
#ifndef RASMARA_WGPU_SHIM_H
#define RASMARA_WGPU_SHIM_H

#ifdef RASMARA_WGPU_NATIVE
#include <stdio.h>
#include <string.h>
#include <webgpu/webgpu.h>

static WGPUInstance rasmara_wgpu_inst = 0;
static WGPUAdapter rasmara_wgpu_adapter = 0;
static WGPUDevice rasmara_wgpu_dev = 0;

static void rasmara_wgpu_on_adapter(WGPURequestAdapterStatus status, WGPUAdapter adapter,
                                    WGPUStringView message, void *u1, void *u2) {
    (void)u1; (void)u2;
    if (status == WGPURequestAdapterStatus_Success) {
        rasmara_wgpu_adapter = adapter;
    } else {
        fprintf(stderr, "rasmara wgpu: requestAdapter failed: %.*s\n",
                (int)message.length, message.data);
    }
}

static void rasmara_wgpu_on_device(WGPURequestDeviceStatus status, WGPUDevice device,
                                   WGPUStringView message, void *u1, void *u2) {
    (void)u1; (void)u2;
    if (status == WGPURequestDeviceStatus_Success) {
        rasmara_wgpu_dev = device;
    } else {
        fprintf(stderr, "rasmara wgpu: requestDevice failed: %.*s\n",
                (int)message.length, message.data);
    }
}

// returns 1 and writes the adapter name into out on success, 0 otherwise
static int rasmara_wgpu_create(char *out, int cap) {
    if (!out || cap <= 0) return 0;
    out[0] = '\0';
    if (!rasmara_wgpu_inst) {
        WGPUInstanceDescriptor desc = {0};
        rasmara_wgpu_inst = wgpuCreateInstance(&desc);
    }
    if (!rasmara_wgpu_inst) return 0;

    if (!rasmara_wgpu_adapter) {
        WGPURequestAdapterOptions opts = {0};
        opts.powerPreference = WGPUPowerPreference_HighPerformance;
        WGPURequestAdapterCallbackInfo cb = {0};
        cb.mode = WGPUCallbackMode_AllowProcessEvents;
        cb.callback = rasmara_wgpu_on_adapter;
        wgpuInstanceRequestAdapter(rasmara_wgpu_inst, &opts, cb);
        for (int i = 0; i < 500 && !rasmara_wgpu_adapter; i++) {
            wgpuInstanceProcessEvents(rasmara_wgpu_inst);
        }
    }
    if (!rasmara_wgpu_adapter) return 0;

    if (!rasmara_wgpu_dev) {
        WGPUDeviceDescriptor desc = {0};
        WGPURequestDeviceCallbackInfo cb = {0};
        cb.mode = WGPUCallbackMode_AllowProcessEvents;
        cb.callback = rasmara_wgpu_on_device;
        wgpuAdapterRequestDevice(rasmara_wgpu_adapter, &desc, cb);
        for (int i = 0; i < 500 && !rasmara_wgpu_dev; i++) {
            wgpuInstanceProcessEvents(rasmara_wgpu_inst);
        }
    }
    if (!rasmara_wgpu_dev) return 0;

    WGPUAdapterInfo info = {0};
    if (wgpuAdapterGetInfo(rasmara_wgpu_adapter, &info) != WGPUStatus_Success) return 0;
    size_t n = (size_t)info.device.length;
    if (n > (size_t)(cap - 1)) n = (size_t)(cap - 1);
    memcpy(out, info.device.data, n);
    out[n] = '\0';
    wgpuAdapterInfoFreeMembers(info);
    return 1;
}

static void rasmara_wgpu_destroy(void) {
    if (rasmara_wgpu_dev) { wgpuDeviceDestroy(rasmara_wgpu_dev); rasmara_wgpu_dev = 0; }
    if (rasmara_wgpu_adapter) { wgpuAdapterRelease(rasmara_wgpu_adapter); rasmara_wgpu_adapter = 0; }
    if (rasmara_wgpu_inst) { wgpuInstanceRelease(rasmara_wgpu_inst); rasmara_wgpu_inst = 0; }
}

#endif // RASMARA_WGPU_NATIVE
#endif // RASMARA_WGPU_SHIM_H
