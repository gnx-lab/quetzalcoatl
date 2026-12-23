#!/usr/bin/env python3
"""Exercise the Linux x86-64 KVM ABI through a vCPU that executes HLT."""

from contextlib import ExitStack
from ctypes import addressof, c_char
from fcntl import ioctl
from mmap import MAP_ANONYMOUS, MAP_PRIVATE, PAGESIZE, mmap
from os import O_RDWR, close, open
from platform import machine
from struct import pack, pack_into, unpack_from
from sys import exit


def request(number, *, size=0, direction=0):
    return (direction << 30) | (size << 16) | (0xAE << 8) | number


def smoke():
    if machine() != "x86_64":
        raise RuntimeError("KVM smoke requires x86-64")

    with ExitStack() as cleanup:
        def fd(descriptor):
            cleanup.callback(close, descriptor)
            return descriptor

        kvm = fd(open("/dev/kvm", O_RDWR))
        if ioctl(kvm, request(0x00)) != 12:  # KVM_GET_API_VERSION
            raise RuntimeError("Unexpected KVM API version")
        vm = fd(ioctl(kvm, request(0x01)))  # KVM_CREATE_VM
        ram = cleanup.enter_context(mmap(-1, PAGESIZE, flags=MAP_PRIVATE | MAP_ANONYMOUS))
        ram[0] = 0xF4  # HLT
        region = pack("=IIQQQ", 0, 0, 0, PAGESIZE, addressof(c_char.from_buffer(ram)))
        ioctl(vm, request(0x46, size=len(region), direction=1), region)  # KVM_SET_USER_MEMORY_REGION
        vcpu = fd(ioctl(vm, request(0x41)))  # KVM_CREATE_VCPU
        size = ioctl(kvm, request(0x04))  # KVM_GET_VCPU_MMAP_SIZE
        run = cleanup.enter_context(mmap(vcpu, size))

        sregs = bytearray(312)  # struct kvm_sregs on x86-64
        ioctl(vcpu, request(0x83, size=len(sregs), direction=2), sregs)  # KVM_GET_SREGS
        pack_into("=Q", sregs, 0, 0)  # cs.base
        pack_into("=H", sregs, 12, 0)  # cs.selector
        ioctl(vcpu, request(0x84, size=len(sregs), direction=1), sregs)  # KVM_SET_SREGS
        regs = pack("=18Q", *([0] * 17), 2)  # rflags, with RIP zero
        ioctl(vcpu, request(0x82, size=len(regs), direction=1), regs)  # KVM_SET_REGS
        ioctl(vcpu, request(0x80))  # KVM_RUN
        reason, = unpack_from("=I", run, 8)  # struct kvm_run.exit_reason
        if reason != 5:  # KVM_EXIT_HLT
            raise RuntimeError(f"Unexpected guest exit: {reason}")

    print("KVM_RUN_OK (guest executed HLT)")


if __name__ == "__main__":
    try:
        smoke()
    except (OSError, RuntimeError) as error:
        exit(str(error))
