# MoonBlosc

Read and write a single Blosc 1.x LZ4 chunk for a numerical array in pure
MoonBit. The caller supplies a byte buffer and the width of an element.
Array shape, dtype, byte order and container metadata stay with the caller.

## Run locally

Use a current MoonBit toolchain with a native C compiler. From this checkout
run the following commands. The first run resolves gaato/lz4 0.1.1 and its
dependencies. The normal test suite uses checked-in data and needs no C-Blosc.

```sh
moon update
moon check --deny-warn
moon test --deny-warn
moon fmt --check
moon info
moon build
moon run examples/array
```

The [example](examples/array/main.mbt) packs 4,096 little-endian uint32
samples in four blocks. It checks every restored byte before reporting success.
A local run with the pinned dependency printed the following.

```text
MoonBlosc | 4096 uint32 samples | ByteShuffle + LZ4
Raw: 16384 bytes | Chunk: 1253 bytes
Block size: 4096 bytes | Blocks: 4
Byte-for-byte round trip: OK
```

Run `moon run examples/range` for a cross-block selection and
`moon run examples/zarr` to decode a checked-in Zarr v2 chunk.
The [external round trip](tools/oracle/zarr_check.py) uses zarr 2.18.7,
numcodecs 0.15.1 and numpy 2.2.6. It passes a fresh chunk to MoonBit and
opens the re-encoded array in Python. The standalone examples need no Python.

## API and limits

Import `whm423/moonblosc` in a local package. See the
[generated interface](pkg.generated.mbti) for exact types.
All three operations return a Result. Handle errors before trusting data.
The example uses unwrap only for its own fixed inputs.

| Operation | Contract |
| --- | --- |
| `inspect(src)` | Check the 16-byte little-endian header without reading the payload. Flags 0x01, 0x02 and 0x10 indicate byte shuffle, stored bytes and no splitting. |
| `compress(src, options)` | Use `Options::new(typesize=4)` for four-byte elements. Defaults to Shuffle and a 64 KiB target rounded down to whole elements. Choose `filter=None` for plain LZ4. |
| `decompress(src, limits)` | Require exactly one complete chunk. `Limits::new()` caps output at 256 MiB, internal blocks at 8 MiB each and the block count at 65,536. Adjust these independently for trusted larger inputs. |

Use `read_block(src, index, limits)` for one logical block or
`get_items(src, start, count, limits)` for complete elements. Both validate
the whole index but only decompress the requested blocks. Invalid element
ranges return InvalidRange. Empty ranges at the end are valid.

The limits constrain decoded bytes, block size and count. Total memory also
includes the input, index, LZ4 workspace, filter scratch space and output copies.
Encoding very large inputs or using tiny block sizes may require higher decode
limits. The format has no end-to-end checksum. Validate data integrity externally.

| Feature | Read | Write |
| --- | --- | --- |
| Format 2, LZ4 format code 1 and version 1, widths 1–255 | Yes | Yes |
| LZ4HC payloads and parallel C-Blosc layouts | Yes | No |
| Plain, ByteShuffle, BitShuffle, partial final element, short last block | Yes | Yes |
| Stored chunk or uncompressed split | Yes | Yes |
| Split blocks | Yes | Opt in with `split_mode=Split` for eligible blocks |
| Physically reordered blocks | Yes | Sequential only |
| Other codecs, Blosc2, streaming | No | No |

The decoder checks the index against the physical chunk boundaries before
allocating the output. Each compressed split must decode to its expected
length. A stored chunk bypasses filters even when filter flags remain set.
An unsupported header returns Unsupported. Structural errors report
InvalidHeader, InvalidIndex or InvalidSplit. Excessive sizes return
LimitExceeded. A failing LZ4 stream reports CodecFailure with block and split
indices. InvalidOptions indicates a bad width or target block size.

## Verification and licensing

[Benchmarks](bench/README.md) include the two workers, raw samples, limits and reproduction steps.

See [the independent oracle](tools/oracle/README.md) for reproducing both
directions with upstream C-Blosc 1.21.7. Tests compare original bytes,
allowing different block choices and valid LZ4 encodings. Additional local
checks are `moon build --target wasm` and `moon test --target wasm-gc --deny-warn`.

Original work is [Apache-2.0](LICENSE). See [third-party sources](THIRD_PARTY.md)
and the [LZ4 notice](LICENSE-lz4).
