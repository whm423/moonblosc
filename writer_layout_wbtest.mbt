///|
fn lane_at(src : Bytes, index : Int32) -> Int32 {
  let mut offset = @layout.le32(src, 16)
  for _ in 0..<index {
    offset += 4 + @layout.le32(src, offset)
  }
  offset
}

///|
fn encoded_lanes(raw : Bytes, width : Int32, filter : Filter) -> Bytes raise {
  let src = compress(
    raw,
    Options::new(typesize=width, filter~, split_mode=Split),
  ).unwrap()
  let h = inspect(src).unwrap()
  assert_true(!h.stored && (h.flags & 16) == 0 && h.blocksize == raw.length())
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
  return src
}

///|
test "plain split streams keep contiguous spans of the original bytes" {
  let raw = Bytes::makei(512, i => if i >= 256 { i.to_byte() } else { 0 })
  let src = encoded_lanes(raw, 2, None)
  let off = lane_at(src, 1)
  assert_eq(@layout.le32(src, off), 256)
  assert_eq(src[off + 4:].to_owned(), raw[256:].to_owned())
}

///|
test "a raw middle shuffle lane is already deinterleaved on the wire" {
  let raw = Bytes::makei(768, i => {
    if i % 3 == 1 {
      (i / 3).to_byte()
    } else {
      (i % 3).to_byte()
    }
  })
  let src = encoded_lanes(raw, 3, Shuffle)
  let off = lane_at(src, 1)
  assert_eq(@layout.le32(src, off), 256)
  assert_eq(
    src[off + 4:off + 260].to_owned(),
    Bytes::makei(256, i => i.to_byte()),
  )
  assert_true(@layout.le32(src, lane_at(src, 2)) < 256)
}

///|
test "a raw bitshuffle lane contains packed bit planes before compression" {
  let planes = Bytes::makei(256, i => i.to_byte())
  let raw = Bytes::makei(512, i => {
    if i % 2 == 0 {
      0
    } else {
      let row = i / 2
      let mut v = 0
      for b in 0..<8 {
        v = v | (((planes[b * 32 + row / 8].to_int() >> (row % 8)) & 1) << b)
      }
      v.to_byte()
    }
  })
  let src = encoded_lanes(raw, 2, BitShuffle)
  let pos = lane_at(src, 1)
  assert_eq(@layout.le32(src, pos), 256)
  assert_eq(src[pos + 4:].to_owned(), planes)
}

///|
test "split bitshuffle with one leftover row uses contiguous spans" {
  let raw = Bytes::makei(258, i => if i < 129 { 0 } else { (i - 129).to_byte() })
  let src = encoded_lanes(raw, 2, BitShuffle)
  let off = lane_at(src, 1)
  assert_eq(@layout.le32(src, off), 129)
  assert_eq(src[off + 4:].to_owned(), raw[129:].to_owned())
}

///|
test "split writer reaches the sixteenth stream and consumes cbytes exactly" {
  let raw = Bytes::makei(2048, i => (i % 16).to_byte())
  let src = encoded_lanes(raw, 16, Shuffle)
  for i in 0..<16 {
    assert_true(@layout.le32(src, lane_at(src, i)) < 128)
  }
  assert_eq(lane_at(src, 16), src.length())
}

///|
test "every stream of an exactly full last block is present" {
  let raw = Bytes::makei(768, i => (i / 384 + i % 3).to_byte())
  let src = compress(
    raw,
    Options::new(typesize=3, block_size=384, split_mode=Split),
  ).unwrap()
  assert_eq(@layout.le32(src, 16), 24)
  assert_eq(lane_at(src, 3), @layout.le32(src, 20))
  assert_eq(lane_at(src, 6), src.length())
  assert_eq(read_block(src, 1, Limits::new()).unwrap(), raw[384:].to_owned())
}

///|
test "a short tail large enough to split independently still has a single prefix" {
  let raw = Bytes::makei(768, i => (i / 512 + i % 2).to_byte())
  let src = compress(
    raw,
    Options::new(typesize=2, block_size=512, split_mode=Split),
  ).unwrap()
  assert_eq(lane_at(src, 2), @layout.le32(src, 20))
  assert_eq(lane_at(src, 3), src.length())
  assert_eq(read_block(src, 1, Limits::new()).unwrap(), raw[512:].to_owned())
}

///|
test "incompressible shuffled lanes trigger whole-chunk fallback to original order" {
  let raw = Bytes::makei(1024, i => (i / 4 + i % 4).to_byte())
  let src = compress(
    raw,
    Options::new(typesize=4, filter=Shuffle, split_mode=Split),
  ).unwrap()
  let h = inspect(src).unwrap()
  assert_true(h.stored && h.flags == 0x33)
  assert_eq(src[16:].to_owned(), raw)
  assert_eq(
    get_items(src, 251, 5, Limits::new()).unwrap(),
    raw[1004:].to_owned(),
  )
}

///|
test "late fallback discards an already written block and restores raw order" {
  let raw = Bytes::makei(256, i => if i < 128 { 0 } else { i.to_byte() })
  let src = compress(raw, Options::new(typesize=1, filter=None, block_size=16)).unwrap()
  assert_true(inspect(src).unwrap().stored)
  assert_eq(src[16:].to_owned(), raw)
  assert_eq(read_block(src, 8, Limits::new()).unwrap(), raw[128:144].to_owned())
}

///|
test "the default writer never splits even an eligible block" {
  let raw = Bytes::makei(4096, i => (i % 8).to_byte())
  let src = compress(raw, Options::new(typesize=8)).unwrap()
  assert_eq(inspect(src).unwrap().flags, 0x31)
  assert_eq(lane_at(src, 1), src.length())
}

///|
test "compressed subviews ignore both guard regions in their backing storage" {
  let arena = Bytes::makei(4117, i => {
    if i < 7 || i >= 4103 {
      255
    } else {
      (i % 4).to_byte()
    }
  })
  let raw = arena[7:4103]
  for filter in [Filter::None, Shuffle, BitShuffle] {
    let opts = Options::new(
      typesize=4,
      block_size=1024,
      filter~,
      split_mode=Split,
    )
    let src = compress(raw, opts).unwrap()
    assert_eq(src, compress(raw.to_owned(), opts).unwrap())
    assert_eq(decompress(src, Limits::new()).unwrap(), raw.to_owned())
  }
}
