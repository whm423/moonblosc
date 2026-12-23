# C-Blosc interoperability

Use Python 3.10+ with assertions enabled and an absolute BLOSC_LIB path to
a shared build of [C-Blosc v1.21.7](https://github.com/Blosc/c-blosc/tree/v1.21.7)
(commit 34c47e36ac3edcb1954d0eab9c38d7efd8816e7c).
The [CI recipe](../../.github/workflows/ci.yml) checks the source archive
hash and compiles the upstream library with bundled LZ4 1.10.0.
No Python packages or Python Blosc wrappers are required.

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
  fixtures.py covers all four widths, both filter modes and both split settings,
  plus stored, short, mixed and boundary cases. check.py runs a temporary set of
  live MoonBit tests and removes its own file after testing.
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

The [format notes](https://github.com/Blosc/c-blosc/blob/v1.21.7/README_CHUNK_FORMAT.rst)
describe bstarts ambiguously. We follow the actual
[encoder and decoder](https://github.com/Blosc/c-blosc/blob/v1.21.7/blosc/blosc.c#L813-L857)
and measure offsets from byte zero of the chunk. A two-block sequential chunk
starts its first payload at offset 24. Corrupted samples are tested only
against MoonBlosc.
