"""Feed actual MoonBit output to C-Blosc and compare all bytes."""
import ctypes as c
import subprocess
from reference import ROOT, VERSION, lib

lib.blosc_cbuffer_validate.argtypes = [c.c_void_p, c.c_size_t, c.POINTER(c.c_size_t)]
lib.blosc_decompress_ctx.argtypes = [c.c_void_p, c.c_void_p, c.c_size_t, c.c_int]


def verify(raw, chunk):
    size = c.c_size_t()
    assert lib.blosc_cbuffer_validate(chunk, len(chunk), c.byref(size)) == 0
    assert size.value == len(raw) and len(raw) <= 1024 * 1024
    dst = c.create_string_buffer(max(len(raw), 1))
    n = lib.blosc_decompress_ctx(chunk, dst, len(dst), 1)
    assert n == len(raw), (n, len(raw), chunk[:16].hex())
    if dst.raw[:n] != raw:
        i = next(i for i in range(n) if dst.raw[i] != raw[i])
        raise AssertionError(f"first byte difference at {i}, header={chunk[:16].hex()}")


def reverse():
    lines = subprocess.check_output(["moon", "run", "tools/emit"], cwd=ROOT, text=True).splitlines()
    assert len(lines) >= 37
    modes = set()
    split = False
    for i, line in enumerate(lines):
        raw, chunk = map(bytes.fromhex, line.split(":"))
        try:
            verify(raw, chunk)
        except AssertionError as exc:
            raise AssertionError(f"emitter sample {i}, {len(raw)} bytes") from exc
        split |= not (chunk[2] & 18) and chunk[3] > 1
        if chunk[2] & 2:
            modes.add("stored")
        elif chunk[2] & 4:
            modes.add("bits")
        elif chunk[2] & 1:
            modes.add(f"shuffle{chunk[3]}")
        else:
            modes.add("plain")
    assert split
    assert {"stored", "bits", "plain", "shuffle1", "shuffle2", "shuffle4", "shuffle8"} <= modes
    print(f"MoonBlosc -> C-Blosc {VERSION}: {len(lines)} passed")


if __name__ == "__main__":
    reverse()
