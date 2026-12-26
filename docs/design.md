# How a chunk is read

MoonBlosc implements a subset of [C-Blosc 1.21.7](https://github.com/Blosc/c-blosc/tree/v1.21.7).
The application owns the array shape, dtype and byte order. The library treats
each element as a fixed number of bytes, preserving floating-point bit patterns.

## Where blocks begin

The [chunk format](https://github.com/Blosc/c-blosc/blob/v1.21.7/README_CHUNK_FORMAT.rst)
has a 16-byte header. Bytes 0–3 are format version (2), compressor format
version (1), flags and element width. The high three flag bits encode the
LZ4 format (1). The next three little-endian 32-bit fields give uncompressed
length, block size and total encoded length. A stored chunk has exactly the
original bytes after the header. It bypasses every filter.

For a compressed chunk, one little-endian offset per logical block follows
the header. The wording about the offset origin in the format notes can
be misleading. The [upstream code](https://github.com/Blosc/c-blosc/blob/v1.21.7/blosc/blosc.c#L813-L857)
counts from byte zero of the chunk. With two blocks the first physical payload
begins at 16 + 2 × 4 = 24. The following example has block 1 first.

```text
byte     0          16       20       24            40         cbytes
         | header   | 40     | 24     | block 1     | block 0    |
                       +--------------------------------^
                                +--------^
```

[Validation](../decode.mbt) sorts pairs of offset and logical index to find
physical ends. The first start must equal the end of the table. Each interval
must be nonempty and its length-prefixed splits must consume it exactly.
The decoder looks up each logical block in the original table. This accepts
parallel writers even when adjacent offsets decrease.

## Filters and splits

Byte shuffle gathers byte 0 of every complete element, then byte 1, and so
on. BitShuffle transposes groups of eight bytes from each byte lane. Output
order is lane, bit plane (low bit first), then group. Bit 0 of each output
byte comes from the first element of the group.

```text
one lane, eight elements (hex)    00 01 02 03 04 05 06 07
bit 0, in input order              0  1  0  1  0  1  0  1  -> AA
bit 1                              0  0  1  1  0  0  1  1  -> CC
bit 2                              0  0  0  0  1  1  1  1  -> F0
output planes (hex)               AA CC F0 00 00 00 00 00
```

The [scalar transpose](../internal/filter/bitshuffle.mbt) is its own inverse.
If the count of complete elements in a block is not divisible by eight,
BitShuffle skips that block. Both filters leave trailing partial elements intact.

With splitting enabled, a full block at width 2–16 divides evenly into
one stream per byte of element width when each stream has at least 128
bytes. Short final blocks use one stream. A full final block is eligible.
A stream whose length equals the expected decoded size contains raw filtered
bytes. A shorter stream must expand to that exact size. Inverse filtering
happens after joining all streams. The writer stores the original chunk if
compression including the index and length fields would save no space.

## Cost and failure boundaries

For nonempty output of N bytes and block size B, the block count K is
`1 + (N - 1) / B` using integer division. This avoids rounding up by addition.
The header caps N at 2,147,483,631 to leave room for a stored header and B
at 715,827,542. Defaults further limit N to 256 MiB, B to 8 MiB and K to
65,536. These checks apply before index allocation, even for a one-item read.
The index must fit in the input. Each split is bounded by the bytes left
in its physical interval and by its decoded size.

For K indexed blocks and S streams, each read takes O(K log K + S) layout work
and O(K) index space before decoding. The caller supplies the entire chunk.
[Range reads](../items.mbt) check `count <= N / width - start` after checking
start, before scaling to bytes. A nonempty byte interval [lo, hi) needs blocks
`lo / B` through `(hi - 1) / B`. The decoder reuses a B-byte buffer in addition
to result storage, filter and codec workspace and copies. Limits do not cap
total process memory.

The [counting test](../items_wbtest.mbt) covers a 16 MiB input in 256 blocks.
A 4 KiB request inside a block decodes one block. The same size straddling a
boundary decodes two. Empty ranges and stored chunks decode zero. An invalid
index anywhere fails the read. A malformed LZ4 stream in an untouched block
can go undetected. Full decoding also cannot guarantee integrity without
an application checksum.

## Related MoonBit work

[gaato/lz4](https://github.com/gaato/codecs.mbt/tree/main/lz4) handles the raw
LZ4 block. MoonBlosc handles the chunk, filters, splitting, resource limits
and partial reads. The [Zarr v2 example](../examples/zarr/main.mbt) decodes
one grid chunk. Python Zarr independently verifies the reverse direction.
Container metadata, streaming, Blosc2, other codec formats, LZ4HC encoding,
SIMD and parallel scheduling are outside this implementation.

Search snapshot on 2026-12-26, including this repository:

| Source | Query | Matches |
| --- | --- | ---: |
| [Mooncakes modules](https://mooncakes.io/api/v0/modules) | Case-insensitive blosc or bitshuffle in name, keywords or description | 0 of 4,812 |
| GitHub repositories | `language:MoonBit blosc` | 1 |
| GitHub repositories | `language:MoonBit bitshuffle` | 0 |
| GitHub repositories | `language:MoonBit blosc in:readme` | 2 |
| GitHub repositories | `language:MoonBit bitshuffle in:readme` | 1 |

The other README hit, [moonbit-cf-ocean](https://github.com/hrwqe/moonbit-cf-ocean),
explicitly excludes Blosc codecs. These searches cover indexed metadata and
READMEs only.
