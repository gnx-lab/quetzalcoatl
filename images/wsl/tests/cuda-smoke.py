#!/usr/bin/env python3
"""Execute a small CUDA kernel through the WSL driver, without a toolkit."""

import ctypes as c
import sys

PTX = b""".version 6.0
.target sm_52
.address_size 64
.visible .entry check(.param .u64 output) {
  .reg .b64 %dst; .reg .b32 %result;
  ld.param.u64 %dst, [output];
  mov.u32 %result, 40; add.u32 %result, %result, 2;
  st.global.u32 [%dst], %result; ret;
}
"""


def smoke():
    cuda = c.CDLL("/usr/lib/wsl/lib/libcuda.so.1")
    ptr, uint = c.c_void_p, c.c_uint
    pointer = c.POINTER
    device_ptr = c.c_uint64

    def call(name, signature, *args):
        function = getattr(cuda, name)
        function.argtypes = signature
        result = function(*args)
        if result:
            raise RuntimeError(f"{name}: CUDA error {result}")

    device, context, module, function = c.c_int(), ptr(), ptr(), ptr()
    data, result = device_ptr(), c.c_uint32()
    call("cuInit", (uint,), 0)
    call("cuDeviceGet", (pointer(c.c_int), c.c_int), c.byref(device), 0)
    call("cuCtxCreate_v2", (pointer(ptr), uint, c.c_int), c.byref(context), 0, device)
    try:
        call("cuModuleLoadData", (pointer(ptr), c.c_char_p), c.byref(module), PTX)
        call("cuModuleGetFunction", (pointer(ptr), ptr, c.c_char_p), c.byref(function), module, b"check")
        call("cuMemAlloc_v2", (pointer(device_ptr), c.c_size_t), c.byref(data), c.sizeof(result))
        try:
            args = (ptr * 1)(c.addressof(data))
            call("cuLaunchKernel", (ptr, *(uint,) * 7, ptr, pointer(ptr), pointer(ptr)),
                 function, 1, 1, 1, 1, 1, 1, 0, None, args, None)
            call("cuMemcpyDtoH_v2", (ptr, device_ptr, c.c_size_t), c.byref(result), data, c.sizeof(result))
        finally:
            call("cuMemFree_v2", (device_ptr,), data)
    finally:
        call("cuCtxDestroy_v2", (ptr,), context)

    if result.value != 42:
        raise RuntimeError(f"Unexpected GPU result: {result.value}")
    print("CUDA_KERNEL_OK (GPU result: 42)")


if __name__ == "__main__":
    try:
        smoke()
    except (OSError, AttributeError, RuntimeError) as error:
        sys.exit(str(error))
