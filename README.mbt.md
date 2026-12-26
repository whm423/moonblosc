# MoonBlosc · Numerical array chunks in MoonBit

Read and write one Blosc 1.x LZ4 chunk without linking C-Blosc.
Import `whm423/moonblosc` in your package. Run these seven tests from a
checkout with `moon test README.mbt.md --deny-warn` or run the whole suite
with `moon test --deny-warn`. The examples unwrap known good data only.

## 1. Round-trip a byte buffer

```mbt check
///|
test "guide round trip" {
  let raw = b"sensor data"
  let opts = @moonblosc.Options::new(typesize=1, filter=None)
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  let output = @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap()
  assert_eq(output, raw)
}
```

## 2. Inspect a header without allocating its declared output

A header alone cannot verify the payload. Tiny inputs can be stored verbatim.

```mbt check
///|
test "guide header" {
  let opts = @moonblosc.Options::new(typesize=2)
  let chunk = @moonblosc.compress(b"abcdef", opts).unwrap()
  let h = @moonblosc.inspect(chunk[:16]).unwrap()
  assert_eq(h.nbytes, 6)
  assert_eq(h.cbytes, 22)
  assert_true(h.stored && h.typesize == 2)
}
```

## 3. Shuffle interleaved bytes

A four-byte element width groups corresponding bytes together before LZ4.
The application retains dtype and byte order.

```mbt check
///|
test "guide byte shuffle" {
  let raw = Bytes::makei(4096, i => ((i / 4) >> (8 * (i % 4))).to_byte())
  let opts = @moonblosc.Options::new(typesize=4, filter=Shuffle)
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  assert_true(chunk.length() < raw.length())
  assert_eq(
    @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
    raw,
  )
}
```

## 4. Combine BitShuffle and split streams

With 512 complete elements, the bit transpose applies. This chunk uses
three lanes. Each lane can independently fall back to uncompressed bytes.

```mbt check
///|
test "guide bitshuffle" {
  let raw = Bytes::makei(1536, i => (i / 24).to_byte())
  let opts = @moonblosc.Options::new(
    typesize=3,
    filter=BitShuffle,
    split_mode=Split,
  )
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  let h = @moonblosc.inspect(chunk).unwrap()
  assert_true(!h.stored && (h.flags & 0x14) == 4)
  assert_eq(
    @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
    raw,
  )
}
```

## 5. Read a short final block

Logical block numbers start at zero. A partial element at the end remains
accessible through the block API.

```mbt check
///|
test "guide read block" {
  let raw = Bytes::makei(2051, i => (i / 128).to_byte())
  let opts = @moonblosc.Options::new(typesize=4, block_size=1024)
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  let tail = @moonblosc.read_block(chunk, 2, @moonblosc.Limits::new()).unwrap()
  assert_eq(tail, raw[2048:].to_owned())
}
```

## 6. Read complete elements across a block boundary

The arguments are an element index and a count. This request touches only
the first two of four blocks. The entire index is validated before reading.

```mbt check
///|
test "guide cross block selection" {
  let raw = Bytes::makei(4096, i => ((i / 2) >> (8 * (i % 2))).to_byte())
  let opts = @moonblosc.Options::new(typesize=2, block_size=1024)
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  let selected = @moonblosc.get_items(chunk, 509, 6, @moonblosc.Limits::new()).unwrap()
  assert_eq(selected, raw[1018:1030].to_owned())
}
```

## 7. Reject malformed input and enforce limits

All reads cap the declared uncompressed chunk size, even for tiny ranges.
Check for errors on external data. Structural checks do not provide a checksum.

```mbt check
///|
test "guide limits and errors" {
  let limits = @moonblosc.Limits::new(max_output=256)
  assert_true(@moonblosc.decompress(b"short", limits) is Err(InvalidHeader))
  let opts = @moonblosc.Options::new(typesize=2)
  let chunk = @moonblosc.compress(Bytes::make(1024, 0), opts).unwrap()
  assert_true(@moonblosc.read_block(chunk, 0, limits) is Err(LimitExceeded))
  let normal = @moonblosc.Limits::new()
  assert_true(
    @moonblosc.get_items(chunk, 511, 2, normal) is Err(InvalidRange(_, _)),
  )
}
```

See the [compatibility matrix](https://github.com/whm423/moonblosc#api-and-limits),
[algorithm notes](https://github.com/whm423/moonblosc/blob/main/docs/design.md),
[benchmark data](https://github.com/whm423/moonblosc/blob/main/bench/README.md)
and [third-party notices](https://github.com/whm423/moonblosc/blob/main/THIRD_PARTY.md).
Original work is licensed under Apache-2.0.
