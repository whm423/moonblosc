"""Use the pinned official shared library, never a fallback Python codec."""
import ctypes as c
import hashlib
import json
import os
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[2]
lib = c.CDLL(os.environ["BLOSC_LIB"])
lib.blosc_get_version_string.restype = c.c_char_p
lib.blosc_list_compressors.restype = c.c_char_p
VERSION = lib.blosc_get_version_string().decode()
if VERSION != "1.21.7" or b"lz4" not in lib.blosc_list_compressors().split(b","):
    raise RuntimeError("C-Blosc 1.21.7 with LZ4 required")
lib.blosc_compress_ctx.argtypes = [
    c.c_int, c.c_int, c.c_size_t, c.c_size_t, c.c_void_p, c.c_void_p,
    c.c_size_t, c.c_char_p, c.c_size_t, c.c_int]
lib.blosc_cbuffer_sizes.argtypes = [c.c_void_p] + [c.POINTER(c.c_size_t)] * 3
lib.blosc_cbuffer_sizes.restype = None
lib.blosc_set_splitmode.argtypes = [c.c_int]
lib.blosc_set_splitmode.restype = None


def encode(raw, width, shuffle=False, split=False, block=1024, level=5, *, codec='lz4', threads=1):
    lib.blosc_set_splitmode(1 if split else 2)
    dst = c.create_string_buffer(len(raw) + 16)
    n = lib.blosc_compress_ctx(level, int(shuffle), width, len(raw), raw,
                               dst, len(dst), codec.encode(), block, threads)
    if n <= 0:
        raise ValueError("reference compression failed")
    chunk = dst.raw[:n]
    sizes = [c.c_size_t() for _ in range(3)]
    lib.blosc_cbuffer_sizes(chunk, *map(c.byref, sizes))
    assert [s.value for s in sizes] == [len(raw), n, struct.unpack_from("<I", chunk, 8)[0]]
    return chunk


lib.blosc_getitem.argtypes = [c.c_void_p, c.c_int, c.c_int, c.c_void_p]


def get_items(chunk, start, count):
    dst = c.create_string_buffer(max(1, count * chunk[3]))
    size = lib.blosc_getitem(chunk, start, count, dst)
    assert size == count * chunk[3]
    return dst.raw[:size]


def cases():
    for width in (1, 2, 4, 8):
        for shuffle in (False, True):
            for split in (False, True):
                name = f"matrix_{width}_{int(shuffle)}_{int(split)}"
                n = 4096 + width + 3
                raw = bytes((i // 257 + i // 1024) % 251 for i in range(n))
                yield name, raw, width, shuffle, split
    for w in (3, 5, 7, 16, 17, 255):
        yield f"width_{w}", bytes(16*w + 1), w, True, False
    for w in (1, 2, 3, 4, 8, 17):
        for rows in (256, 257):
            raw = bytes(i // 64 % 256 for i in range(w * rows + w - 1))
            yield f"bits_{w}_{rows}", raw, w, 2, False
    # Exercise actual split streams with distinguishable byte lanes. The fixed
    # block request is a hint. Check the resulting layout in fixtures.py.
    for name, w, rows, tail, mode in [
        ("bits_minimum_split", 2, 128, 0, 2),
        ("bits_partial_rgb", 3, 128, 2, 2),
        ("bits_bypass_one_extra_row", 4, 129, 0, 2),
        ("bits_odd_stride_multiple_groups", 5, 192, 1, 2),
        ("bits_largest_split", 16, 128, 0, 2),
        ("bits_tail_after_1k", 8, 128, 1, 2),
        ("shuffle_packed_rgb", 3, 148, 1, 1),
        ("unfiltered_packed_records", 5, 200, 3, 0),
    ]:
        raw = bytes((i // w // 32 + i % w * 21) % 256 for i in range(w * rows + tail))
        yield "lanes_" + name, raw, w, mode, True
    yield "tiny", b"MoonBit", 1, False, False
    for n in (0, 1, 127, 128, 129):
        yield f"boundary_{n}", bytes(n), 4, True, False
    # One incompressible split next to three compressible splits.
    import random
    mixed = random.Random(423).randbytes(256) + bytes(768)
    yield "mixed", mixed, 4, False, True
    yield "zeros", bytes(1024), 4, False, False
    for n, split in [(2048, False), (2051, False), (4096, True), (4099, True)]:
        raw = bytes((i // 257 + i // 1024) % 251 for i in range(n))
        yield f"indexed_{n}", raw, 4, False, split


def record(name, raw, width, shuffle, split):
    chunk = encode(raw, width, shuffle, split)
    return dict(name=name, raw_sha256=hashlib.sha256(raw).hexdigest(),
                chunk_sha256=hashlib.sha256(chunk).hexdigest(),
                header=list(struct.unpack("<4B3I", chunk[:16])),
                width=width, shuffle=shuffle, split=split, chunk_hex=chunk.hex())


if __name__ == "__main__":
    records = [record(*case) for case in cases()]
    manifest = dict(version=VERSION, compressor="lz4", level=5, threads=1,
                    block=1024, cases=records)
    (ROOT / "testdata/manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf8", newline="\n")
    print([(r["name"], r["header"], r["chunk_hex"][:32]) for r in records])
