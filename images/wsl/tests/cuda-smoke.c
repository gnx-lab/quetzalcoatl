#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>

// CUDA Driver API types needed for this smoke test; no toolkit required.
typedef void *handle;
typedef uint64_t device_ptr;

static const char ptx[] =
    ".version 6.0\n.target sm_52\n.address_size 64\n"
    ".visible .entry check(.param .u64 output) {\n"
    "  .reg .b64 %dst; .reg .b32 %result;\n"
    "  ld.param.u64 %dst, [output];\n"
    "  mov.u32 %result, 40; add.u32 %result, %result, 2;\n"
    "  st.global.u32 [%dst], %result; ret;\n"
    "}\n";

#define LOAD(api, signature)                                   \
    int (*api) signature = dlsym(cuda, #api);                    \
    if (!api) {                                                \
        fprintf(stderr, "Missing CUDA symbol: %s\n", #api);     \
        return 1;                                              \
    }
#define CHECK(call)                                            \
    do {                                                       \
        int error = (call);                                    \
        if (error) {                                           \
            fprintf(stderr, "%s: CUDA error %d\n", #call, error); \
            return 1;                                          \
        }                                                      \
    } while (0)

int main(void) {
    void *cuda = dlopen("/usr/lib/wsl/lib/libcuda.so.1", RTLD_NOW);
    if (!cuda) {
        fprintf(stderr, "%s\n", dlerror());
        return 1;
    }
    LOAD(cuInit, (unsigned));
    LOAD(cuDeviceGet, (int *, int));
    LOAD(cuCtxCreate_v2, (handle *, unsigned, int));
    LOAD(cuModuleLoadData, (handle *, const void *));
    LOAD(cuModuleGetFunction, (handle *, handle, const char *));
    LOAD(cuMemAlloc_v2, (device_ptr *, size_t));
    LOAD(cuLaunchKernel, (handle, unsigned, unsigned, unsigned, unsigned,
                         unsigned, unsigned, unsigned, handle, void **, void **));
    LOAD(cuMemcpyDtoH_v2, (void *, device_ptr, size_t));
    LOAD(cuMemFree_v2, (device_ptr));
    LOAD(cuCtxDestroy_v2, (handle));

    int device;
    handle context, module, function;
    device_ptr data;
    uint32_t result = 0;
    CHECK(cuInit(0));
    CHECK(cuDeviceGet(&device, 0));
    CHECK(cuCtxCreate_v2(&context, 0, device));
    CHECK(cuModuleLoadData(&module, ptx));
    CHECK(cuModuleGetFunction(&function, module, "check"));
    CHECK(cuMemAlloc_v2(&data, sizeof(result)));
    void *args[] = {&data};
    CHECK(cuLaunchKernel(function, 1, 1, 1, 1, 1, 1, 0, NULL, args, NULL));
    CHECK(cuMemcpyDtoH_v2(&result, data, sizeof(result)));
    CHECK(cuMemFree_v2(data));
    CHECK(cuCtxDestroy_v2(context));
    if (result != 42) {
        fprintf(stderr, "Unexpected GPU result: %u\n", result);
        return 1;
    }
    puts("CUDA_KERNEL_OK (GPU result: 42)");
    return 0;
}
