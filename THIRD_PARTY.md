# Sources and licensing

MoonBlosc is an independent implementation of [C-Blosc 1.21.7](https://github.com/Blosc/c-blosc/tree/v1.21.7)'s
[chunk layout](https://github.com/Blosc/c-blosc/blob/v1.21.7/README_CHUNK_FORMAT.rst)
(BSD-3-Clause). We consult blosc.c for offset and split semantics and run
the upstream library separately during tests. Fixtures use our own inputs.

The bit plane layout follows the [Bitshuffle filter](https://github.com/Blosc/c-blosc/blob/v1.21.7/LICENSES/BITSHUFFLE.txt)
(MIT, Kiyoshi Masui). See LICENSE-bitshuffle for the notice.

The runtime uses [gaato/lz4 0.1.1](https://github.com/gaato/codecs.mbt/tree/main/lz4)
(Apache-2.0), gaato/codec 0.1.2 and gaato/codec_bytes 0.1.3.
LZ4 library algorithms carry the [BSD-2-Clause notice](https://github.com/gaato/codecs.mbt/blob/main/lz4/LICENSE-lz4).
Keep these notices with redistributions.
