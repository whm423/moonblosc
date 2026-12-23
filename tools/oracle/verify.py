"""Feed actual MoonBit output to C-Blosc and compare all bytes."""
import ctypes as c
import subprocess
from reference import ROOT, VERSION, lib

lib.blosc_cbuffer_validate.argtypes = [c.c_void_p, c.c_size_t, c.POINTER(c.c_size_t)]
lib.blosc_decompress_ctx.argtypes = [c.c_void_p, c.c_void_p, c.c_size_t, c.c_int]


def verify(raw, chunk):
    size = c.c_size_t()
    assert lib.blosc_cbuffer_validate(chunk, len(chunk), c.byref(size)) == 0
    assert size.value == len(raw)
    dst = c.create_string_buffer(max(len(raw), 1))
    n = lib.blosc_decompress_ctx(chunk, dst, len(dst), 1)
    assert n == len(raw) and dst.raw[:n] == raw, (n, len(raw), chunk[:16].hex())


if __name__ == "__main__":
    lines = subprocess.check_output(["moon", "run", "tools/emit"], cwd=ROOT, text=True).splitlines()
    assert lines
    for line in lines:
        verify(*map(bytes.fromhex, line.split(":")))
    print(f"MoonBlosc -> C-Blosc {VERSION}: {len(lines)} passed")
