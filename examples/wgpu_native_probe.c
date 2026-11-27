#include <stdio.h>
#include <webgpu/webgpu.h>

static WGPUAdapter g_adapter = NULL;
static WGPUDevice g_device = NULL;

static void on_adapter(WGPURequestAdapterStatus status, WGPUAdapter adapter,
                       WGPUStringView message, void *u1, void *u2) {
    (void)u1; (void)u2;
    if (status != WGPURequestAdapterStatus_Success) {
        fprintf(stderr, "requestAdapter failed: %.*s\n", (int)message.length, message.data);
        return;
    }
    g_adapter = adapter;
}

static void on_device(WGPURequestDeviceStatus status, WGPUDevice device,
                      WGPUStringView message, void *u1, void *u2) {
    (void)u1; (void)u2;
    if (status != WGPURequestDeviceStatus_Success) {
        fprintf(stderr, "requestDevice failed: %.*s\n", (int)message.length, message.data);
        return;
    }
    g_device = device;
}

int main(void) {
    WGPUInstanceDescriptor inst_desc = {0};
    WGPUInstance inst = wgpuCreateInstance(&inst_desc);
    if (!inst) { fprintf(stderr, "wgpuCreateInstance returned null\n"); return 1; }

    WGPURequestAdapterOptions opts = {0};
    opts.powerPreference = WGPUPowerPreference_HighPerformance;

    WGPURequestAdapterCallbackInfo cb = {0};
    cb.mode = WGPUCallbackMode_AllowProcessEvents;
    cb.callback = on_adapter;
    wgpuInstanceRequestAdapter(inst, &opts, cb);
    for (int i = 0; i < 200 && !g_adapter; i++) {
        wgpuInstanceProcessEvents(inst);
    }
    if (!g_adapter) { fprintf(stderr, "no adapter\n"); return 2; }

    WGPUAdapterInfo info = {0};
    if (wgpuAdapterGetInfo(g_adapter, &info) != WGPUStatus_Success) {
        fprintf(stderr, "getInfo failed\n");
        return 3;
    }
    printf("adapter: %.*s | %.*s\n",
           (int)info.device.length, info.device.data,
           (int)info.description.length, info.description.data);
    wgpuAdapterInfoFreeMembers(info);

    WGPUDeviceDescriptor dev_desc = {0};
    WGPURequestDeviceCallbackInfo dev_cb = {0};
    dev_cb.mode = WGPUCallbackMode_AllowProcessEvents;
    dev_cb.callback = on_device;
    wgpuAdapterRequestDevice(g_adapter, &dev_desc, dev_cb);
    for (int i = 0; i < 200 && !g_device; i++) {
        wgpuInstanceProcessEvents(inst);
    }
    if (!g_device) { fprintf(stderr, "no device\n"); return 4; }
    printf("device: ok\n");

    wgpuDeviceDestroy(g_device);
    wgpuAdapterRelease(g_adapter);
    wgpuInstanceRelease(inst);
    return 0;
}
