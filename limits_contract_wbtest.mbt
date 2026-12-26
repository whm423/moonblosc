///|
test "defaults protect readers from excessive output before walking the index" {
  reject_reads(wire(n=268435457, block=65536, cbytes=16), LimitExceeded)
  reject_reads(wire(n=268435456, block=65536, cbytes=16), InvalidIndex(0))
}

///|
test "default scratch limit applies to the declared block independently" {
  reject_reads(wire(n=8388609, block=8388609, cbytes=16), LimitExceeded)
  reject_reads(wire(n=8388609, block=8388608, cbytes=16), InvalidIndex(0))
}

///|
test "default block count rounds up for a one-byte tail" {
  reject_reads(wire(n=131073, block=2, cbytes=16), LimitExceeded)
  reject_reads(wire(n=131072, block=2, cbytes=16), InvalidIndex(0))
}

///|
test "near maximum output uses overflow safe ceiling division" {
  let input = wire(n=2147483631, block=715827542, cbytes=16)
  for k in [3, 4] {
    let limits = Limits::new(
      max_output=2147483631,
      max_block=715827542,
      max_blocks=k,
    )
    reject_reads(
      input,
      if k == 3 {
        LimitExceeded
      } else {
        InvalidIndex(0)
      },
      limits~,
    )
  }
}

///|
test "an empty stored buffer needs no output or index quota" {
  let src = compress(b"", Options::new(typesize=255)).unwrap()
  let zero = Limits::new(max_output=0, max_block=1, max_blocks=0)
  assert_eq(decompress(src, zero).unwrap(), b"")
  assert_eq(get_items(src, 0, 0, zero).unwrap(), b"")
  assert_true(read_block(src, 0, zero) is Err(InvalidIndex(0)))
  reject_reads(src, LimitExceeded, limits=Limits::new(max_block=0))
}

///|
test "negative budgets never disable a limit" {
  let src = compress(b"", Options::new(typesize=1)).unwrap()
  for
    limits in [
      Limits::new(max_blocks=-1),
      Limits::new(max_block=-1),
      Limits::new(max_output=-1),
    ] {
    reject_reads(src, LimitExceeded, limits~)
  }
}

///|
test "stored chunks charge logical blocks even without a physical index" {
  let src = compress(b"abcdefghij", Options::new(typesize=2, block_size=4)).unwrap()
  reject_reads(src, LimitExceeded, limits=Limits::new(max_blocks=2))
  assert_eq(
    read_block(src, 2, Limits::new(max_output=10, max_block=4, max_blocks=3)).unwrap(),
    b"ij",
  )
}

///|
test "compressed short tail is readable exactly at all three limits" {
  let src = compress(
    Bytes::make(2049, 33),
    Options::new(typesize=4, block_size=1024),
  ).unwrap()
  let limits = Limits::new(max_output=2049, max_block=1024, max_blocks=3)
  assert_true(!inspect(src).unwrap().stored)
  assert_eq(decompress(src, limits).unwrap().length(), 2049)
  assert_eq(read_block(src, 2, limits).unwrap(), b"!")
  assert_eq(get_items(src, 511, 1, limits).unwrap(), b"!!!!")
  reject_reads(src, LimitExceeded, limits=Limits::new(max_blocks=2))
}

///|
test "resource checks precede index traversal and range arithmetic" {
  let src = wire(cbytes=16)
  let lim = Limits::new(max_block=1)
  assert_true(read_block(src, -1, lim) is Err(LimitExceeded))
  assert_true(get_items(src, 2147483647, 2147483647, lim) is Err(LimitExceeded))
}

///|
test "invalid block targets are rejected before tiny input fallback" {
  for block_size in [-2147483648, -1, 0, 2, 715827543, 2147483647] {
    for raw in [b"", b"ab", Bytes::make(1024, 0)] {
      assert_true(
        compress(raw, Options::new(typesize=3, block_size~))
        is Err(InvalidOptions),
      )
    }
  }
}

///|
test "maximum legal target clips to the actual input instead of reserving scratch" {
  let raw = Bytes::make(513, 42)
  let src = compress(raw, Options::new(typesize=3, block_size=715827542)).unwrap()
  assert_eq(inspect(src).unwrap().blocksize, 513)
  assert_eq(decompress(src, Limits::new(max_block=513)).unwrap(), raw)
}

///|
test "tiny logical blocks bypass an index larger than the stored payload" {
  let raw = Bytes::makei(256, i => i.to_byte())
  let src = compress(
    raw,
    Options::new(typesize=1, block_size=1, filter=BitShuffle, split_mode=Split),
  ).unwrap()
  let h = inspect(src).unwrap()
  assert_true(h.stored && h.flags == 0x36)
  assert_eq(src[16:].to_owned(), raw)
  assert_eq(read_block(src, 255, Limits::new()).unwrap(), b"\xff")
}

///|
test "an index that fits but leaves no savings falls back without stale bytes" {
  let raw = Bytes::make(128, 0)
  let src = compress(raw, Options::new(typesize=2, block_size=8)).unwrap()
  assert_true(inspect(src).unwrap().stored)
  assert_eq(src[16:].to_owned(), raw)
}

///|
test "default target aligns three-byte channels across the 64 KiB boundary" {
  let raw = Bytes::make(65538, 9)
  let src = compress(raw, Options::new(typesize=3)).unwrap()
  let h = inspect(src).unwrap()
  assert_eq(h.flags, 0x31)
  assert_eq(h.blocksize, 65535)
  assert_eq(read_block(src, 1, Limits::new()).unwrap(), Bytes::make(3, 9))
}

///|
test "split encoding rounds down a short input with a partial element" {
  let raw = Bytes::make(386, 7)
  let src = compress(raw, Options::new(typesize=3, split_mode=Split)).unwrap()
  let h = inspect(src).unwrap()
  assert_eq(h.flags, 0x21)
  assert_eq(h.blocksize, 384)
  assert_eq(read_block(src, 1, Limits::new()).unwrap(), Bytes::make(2, 7))
}

///|
test "unsplit short input keeps the partial element in its only block" {
  let raw = Bytes::make(386, 7)
  let src = compress(raw, Options::new(typesize=3)).unwrap()
  assert_eq(inspect(src).unwrap().blocksize, 386)
  assert_eq(read_block(src, 0, Limits::new()).unwrap(), raw)
  assert_true(read_block(src, 1, Limits::new()) is Err(InvalidIndex(1)))
}

///|
test "compression threshold switches representation at 128 bytes" {
  for n in [127, 128] {
    let src = compress(Bytes::make(n, 0), Options::new(typesize=1, filter=None)).unwrap()
    let h = inspect(src).unwrap()
    assert_eq(h.stored, n == 127)
    assert_eq(h.cbytes, src.length())
    assert_eq(h.cbytes < n, n == 128)
  }
}
