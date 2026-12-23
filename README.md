# MoonBlosc

A pure MoonBit implementation of the Blosc 1.x LZ4 chunk layout.
The first public entry point, `inspect`, reads a fixed header without allocating its declared output.

Reference: [C-Blosc v1.21.7](https://github.com/Blosc/c-blosc/tree/v1.21.7) (BSD-3-Clause).
The C library is a development oracle only. Original MoonBlosc work is Apache-2.0.
