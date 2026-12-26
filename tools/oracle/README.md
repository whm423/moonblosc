# C-Blosc interoperability

Use Python 3.10+ with assertions enabled and an absolute BLOSC_LIB path to
a shared build of [C-Blosc v1.21.7](https://github.com/Blosc/c-blosc/tree/v1.21.7)
(commit 34c47e36ac3edcb1954d0eab9c38d7efd8816e7c).
The [CI recipe](../../.github/workflows/ci.yml) checks the source archive
hash and compiles the upstream library with bundled LZ4 1.10.0.
The C-Blosc check uses the Python standard library. The separate Zarr test below uses a virtual environment.

From the project root on Linux, with the upstream source in /tmp/c-blosc,
run the following commands.

```sh
cmake -S /tmp/c-blosc -B /tmp/cb -DBUILD_SHARED=ON -DPREFER_EXTERNAL_LZ4=OFF \
  -DBUILD_TESTS=OFF -DBUILD_BENCHMARKS=OFF -DDEACTIVATE_ZLIB=ON -DDEACTIVATE_ZSTD=ON
cmake --build /tmp/cb --target blosc_shared
export BLOSC_LIB=/tmp/cb/blosc/libblosc.so
python3 tools/oracle/check.py
```

On Windows use a matching 64-bit Python and DLL. For a Visual Studio CMake
build set `$env:BLOSC_LIB` to the absolute path of the built blosc.dll and
run `python tools/oracle/check.py`. Missing libraries, wrong versions or a
disabled LZ4 backend fail the check.

- **Official writer.** reference.py calls blosc_compress_ctx at level 5 with
  one thread, requests a 1,024-byte block and sets ALWAYS or NEVER split.
  The library can adjust block size. blosc_cbuffer_sizes checks actual lengths.
  fixtures.py covers plain and shuffled widths 1, 2, 4, 8 with both split
  settings, additional widths, BitShuffle, stored, short and mixed cases.
  threaded.py adds LZ4HC with one and four threads and LZ4 with two.
  Scheduling varies. testdata/threaded.json preserves observed physical
  permutations for replay. check.py runs temporary live MoonBit tests and
  removes its own file after testing.
- **Official reader.** tools/emit produces raw and encoded hex pairs.
  verify.py calls blosc_cbuffer_validate, checks the bounded output length
  and compares every byte from blosc_decompress_ctx. The suite requires
  real compression with all four shuffle widths, plain LZ4 and stored data.
- **Offline replay.** testdata/manifest.json contains input and chunk SHA-256
  digests, parameters and actual chunk bytes. Header order is version,
  versionlz, flags, typesize, nbytes, blocksize, cbytes. The mixed fixture
  uses Python random seed 423. The MoonBit stress test uses seed 0xdecafbad.
  Regenerate intentionally with `python tools/oracle/reference.py`,
  `python tools/oracle/fixtures.py`, then `moon fmt`. Review the resulting
  differences. Running the live test does not regenerate tracked files.

The live check also runs 1,024 deterministic input pairs (seed 0xB105C plus
case number). Each pair goes through both encoders independently. The native
driver receives the original input as well as the official chunk, never a
MoonBlosc round trip as its oracle. Nonempty ranges also go through
blosc_getitem on both encodings. Replay a reported failure with
`python tools/oracle/randomized.py --case 42` using the actual case number.
For 128 <= nbytes < typesize, C-Blosc 1.21.7 clamps capacity to nbytes+16
and cannot fit its one-byte-block index. Only those reference encodes use
level 0 (reported separately). The other direction still tests the normal
MoonBlosc writer against the official reader. No input is dropped.
A missing codec, skipped branch, process failure or byte mismatch fails CI.

Regression coverage includes the 128/129-byte wide-element cases (replay
cases 155 and 235), corrupted split lengths and huge block sizes on tiny
chunks. A malformed index fails even an empty range. A bad LZ4 stream
outside the selected range is unobserved until that block is decoded.

The [format notes](https://github.com/Blosc/c-blosc/blob/v1.21.7/README_CHUNK_FORMAT.rst)
describe bstarts ambiguously. We follow the actual
[encoder and decoder](https://github.com/Blosc/c-blosc/blob/v1.21.7/blosc/blosc.c#L813-L857)
and measure offsets from byte zero of the chunk. A two-block sequential chunk
starts its first payload at offset 24. Corrupted samples are tested only
against MoonBlosc.

## Offline suite

Run `moon test --deny-warn --target native` or substitute `wasm-gc`, `wasm`
or `js`. The suite has 223 tests per backend, including seven documentation
examples. No upstream binary or Python installation is needed for replay.

| Cases | Focus |
| ---: | --- |
| 63 | Original suite including 28 serial and 3 threaded reference cases |
| 34 | Header flags, signed lengths, limits, error precedence and storage fallback |
| 43 | Hand-built LZ4 streams, malformed split lengths, physical permutations and fault locality |
| 27 | Independent bit and byte permutations, emitted split bytes and encoder size arithmetic |
| 30 | Partial reads, exact block counts, integer and floating-point bit patterns |
| 26 | Additional offline reference cases including 18 previously live-only and 8 new split layouts |

The fixed serial corpus contains 54 cases. The generator checks that the
eight new split examples really use the requested filters and split mode.
The three threaded samples bring the official-input total to 57. Live
checks regenerate these inputs, verify 67 MoonBit outputs and run the
seeded differential pairs. These are reported separately from offline tests.

For a local coverage report run:

```sh
moon coverage clean
moon test --target wasm-gc --enable-coverage --deny-warn
moon coverage report -f full_summary
```

The library consists of the root package and `internal/`. The report also
lists separate executables under `bench/`, `examples/` and `tools/`.
CI runs those separately. A covered point only establishes execution.
The tests also check bytes, errors, block counts and independent decoders.
The largest encoder length is tested by passing the size to the same
pre-allocation check used by the writer, without allocating a 2 GiB buffer.

## Independent Zarr v2 round trip

From the repository root, use a fresh Python environment (Linux example):

```sh
python3 -m venv /tmp/zarr-env
. /tmp/zarr-env/bin/activate
python -m pip install 'zarr==2.18.7' 'numcodecs==0.15.1' 'numpy==2.2.6'
python tools/oracle/zarr_check.py
```

Python verifies the checked-in grid and produces a new 32 × 64 grid of
little-endian uint32 values. The MoonBit example decodes and writes its
single chunk. Python reopens the result and compares every element.

## Local package check

Run `python3 tools/oracle/package_check.py` to build a local archive,
inspect its file list and run its tests, guide and examples after extraction.
A second module imports the extracted package in a temporary workspace and
checks a range read on Wasm GC. This command does not upload the archive.
