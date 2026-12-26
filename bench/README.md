# Comparing single-thread chunk operations

Both workers generate the same 2 MiB array, verify a full round trip and a
4 KiB slice at byte offset 8192, then time only the operations. The runner
checks the two input FNV-1a values. Each row below gives the median of five
batches after warm-up. A batch averages 3 encodes, 3 full decodes or 40
range reads. Throughput uses uncompressed bytes. Ratio is 2097152/cbytes.

Windows 11 build 26300, AMD Ryzen 9 8945HX, x64, Clang 23.1.7,
moon 0.1.20261207 / moonc rc2 ca74ebe6d, Native release, gaato/lz4 0.1.1.
C-Blosc 1.21.7 built with clang-cl /O2, bundled LZ4 1.10.0 and generic
shuffle sources (no explicit SIMD shuffle units), level 5. Both use 64 KiB
blocks, no splitting. [Raw samples](windows.csv) include byte counts,
per-batch times and process peak working set.

| Data / filter | Ratio Moon / C | Encode MiB/s Moon / C | Decode MiB/s Moon / C | Range µs Moon / C | Peak MiB Moon / C |
|---|---:|---:|---:|---:|---:|
| Zero / none | 237.88 / 237.88 | 916.9 / 28288.5 | 404.9 / 28395.6 | 183.18 / 2.40 | 11.7 / 9.0 |
| UInt32 / none | 1.00 / 1.00 | 912.5 / 13752.0 | 4995.8 / 64794.8 | 0.59 / 0.19 | 13.6 / 10.6 |
| UInt32 / shuffle | 82.27 / 82.27 | 299.8 / 3877.0 | 285.0 / 2613.8 | 234.87 / 27.20 | 11.7 / 8.6 |
| UInt32 / bits | 19.00 / 18.95 | 283.0 / 1447.6 | 227.7 / 1651.2 | 296.21 / 34.66 | 11.9 / 8.7 |
| Float32 / shuffle | 82.20 / 82.20 | 280.2 / 3870.0 | 270.3 / 2698.6 | 247.21 / 22.39 | 11.7 / 8.6 |
| Float64 / bits | 34.72 / 34.58 | 288.5 / 1628.5 | 237.2 / 1843.9 | 287.21 / 32.79 | 11.8 / 8.6 |
| Noise / none | 1.00 / 1.00 | 983.2 / 14395.4 | 4976.8 / 63626.7 | 0.34 / 0.19 | 13.6 / 10.6 |

UInt32 starts at zero and increments by one. Float inputs increment the
mantissa bits starting at 1.0. Noise uses xorshift32 seeded with 423.
All values are little endian. The two 1.00 rows fell back to stored chunks
with 16 bytes of overhead. These are synthetic, warm-cache measurements.

For UInt32 with byte shuffle, MoonBlosc reads 4 KiB in 235 µs versus about
7 ms to decode 2 MiB. C-Blosc was faster for all measured operations.
The C worker reuses caller-owned destination buffers. The MoonBit public
API allocates results and validates the index on every read. Timings include
these differences. Peak memory covers the whole worker including the runtime,
input and verification, measured via GetProcessMemoryInfo on Windows or GNU
time on Linux when available. It does not isolate allocation by the codec.

## Reproduce

With the official source, build directory and shared library from
[the oracle setup](../tools/oracle/README.md), run on Linux from the repo root:

```sh
cc -O2 -I/tmp/c-blosc/blosc bench/reference.c "$BLOSC_LIB" \
  -Wl,-rpath,/tmp/cb/blosc -o /tmp/blosc-ref
python3 bench/measure.py /tmp/blosc-ref --output /tmp/results.csv
```

On Windows put the reference executable next to the DLL. With CBL_SRC set
to the extracted source directory and BLOSC_LIB pointing at blosc.dll:

```powershell
$lib = Split-Path $env:BLOSC_LIB
clang-cl /O2 /I"$env:CBL_SRC\blosc" bench/reference.c "$lib\blosc.lib" /Fe"$lib\ref.exe"
python bench/measure.py "$lib\ref.exe" --output "$lib\results.csv"
```

CI runs a separate Linux comparison. Its machine and SIMD configuration
may differ. CI checks byte equality and successful runs, with no speed gate.
