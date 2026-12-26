///|
/// Build a wire header independently of the compressor.
fn wire(
  flags~ : Int32 = 0x30,
  width~ : Int32 = 4,
  n~ : Int32 = 1024,
  block~ : Int32 = 1024,
  cbytes~ : Int32 = 32,
) -> Bytes {
  let src : FixedArray[Byte] = FixedArray::make(16, 0)
  src[0] = 2
  src[1] = 1
  src[2] = flags.to_byte()
  src[3] = width.to_byte()
  @layout.put32(src, 4, n)
  @layout.put32(src, 8, block)
  @layout.put32(src, 12, cbytes)
  Bytes::from_array(src)
}

///|
fn reject_reads(
  src : BytesView,
  error : BloscError,
  limits~ : Limits = Limits::new(),
) -> Unit raise {
  assert_true(decompress(src, limits).unwrap_err() == error)
  assert_true(read_block(src, 0, limits).unwrap_err() == error)
  assert_true(get_items(src, 0, 0, limits).unwrap_err() == error)
}

///|
fn bad_header(src : Bytes) -> Unit raise {
  assert_true(inspect(src) is Err(InvalidHeader))
  reject_reads(src, InvalidHeader)
}

///|
test "all flag bytes match the twelve permitted wire combinations" {
  for f in 0..<256 {
    let input = wire(flags=f, cbytes=if (f & 2) != 0 { 1040 } else { 32 })
    match f {
      0x20
      | 0x21
      | 0x22
      | 0x23
      | 0x24
      | 0x26
      | 0x30
      | 0x31
      | 0x32
      | 0x33
      | 0x34
      | 0x36 => {
        let h = inspect(input).unwrap()
        assert_eq(h.flags, f)
        assert_eq(h.stored, (f & 2) != 0)
      }
      _ => assert_true(inspect(input).unwrap_err() == Unsupported(2, 1, f))
    }
  }
}

///|
test "unknown versions retain both version bytes and the original flags" {
  for pair in [(0, 1), (1, 1), (3, 1), (2, 0), (2, 255), (255, 254)] {
    let data = wire(flags=0x24).to_fixedarray()
    data[0] = pair.0.to_byte()
    data[1] = pair.1.to_byte()
    assert_true(
      inspect(Bytes::from_array(data)).unwrap_err() ==
      Unsupported(pair.0, pair.1, 0x24),
    )
  }
}

///|
test "zero width remains unsupported even for an empty stored chunk" {
  assert_true(
    inspect(wire(flags=0x32, width=0, n=0, block=1, cbytes=16))
    is Err(Unsupported(2, 1, 0x32)),
  )
}

///|
test "header fields are little endian at a nonzero view offset" {
  let src = wire(n=0x12345678, block=0x01020304, cbytes=0x11223344, width=255)
  let padded = Bytes::makei(24, i => {
    if i >= 3 && i < 19 {
      src[i - 3]
    } else {
      0xff
    }
  })
  let h = inspect(padded[3:19]).unwrap()
  assert_eq(h.nbytes, 0x12345678)
  assert_eq(h.blocksize, 0x01020304)
  assert_eq(h.cbytes, 0x11223344)
  assert_eq(h.typesize, 255)
}

///|
test "largest stored declaration fits a signed chunk without allocating it" {
  let input = wire(flags=0x32, n=2147483631, cbytes=2147483647, block=715827542)
  let h = inspect(input).unwrap()
  assert_eq(h.cbytes - h.nbytes, 16)
  reject_reads(input, InvalidHeader)
}

///|
test "size fields reserve room for the stored header" {
  for n in [2147483632, 2147483647, -2147483648] {
    bad_header(wire(n~))
  }
}

///|
test "block size obeys its independent scratch bound" {
  let n = 715827543
  assert_eq(inspect(wire(n~, block=n - 1)).unwrap().blocksize, n - 1)
  bad_header(wire(n~, block=n))
}

///|
test "zero and signed block sizes fail before block count division" {
  for block in [0, -1, -2147483648] {
    bad_header(wire(block~))
  }
}

///|
test "empty stored buffers require a sentinel block size of one" {
  for block in [0, 2, 1024] {
    bad_header(wire(flags=0x32, n=0, block~, cbytes=16))
  }
  let valid = wire(flags=0x32, n=0, block=1, cbytes=16)
  assert_eq(decompress(valid, Limits::new()).unwrap(), b"")
}

///|
test "an empty chunk cannot advertise a compressed layout" {
  bad_header(wire(n=0, block=1, cbytes=16))
}

///|
test "encoded length cannot end inside the fixed header" {
  for cbytes in [15, 0, -1, -2147483648] {
    bad_header(wire(cbytes~))
  }
}

///|
test "stored payload size must match even when its filter flag is retained" {
  for cbytes in [1039, 1041] {
    bad_header(wire(flags=0x36, cbytes~))
  }
}

///|
test "a complete nonempty header alone cannot be a block index" {
  let src = wire(cbytes=16)
  assert_eq(inspect(src).unwrap().nbytes, 1024)
  reject_reads(src, InvalidIndex(0))
}

///|
test "all truncated prefixes fail even with a full backing buffer" {
  let src = wire()
  for end in 0..<16 {
    assert_true(inspect(src[:end]) is Err(InvalidHeader))
    reject_reads(src[:end], InvalidHeader)
  }
}

///|
test "a concatenated pair is only valid after slicing at cbytes" {
  let a = compress(b"first", Options::new(typesize=1)).unwrap()
  let b = compress(b"second", Options::new(typesize=1)).unwrap()
  let both = Bytes::makei(a.length() + b.length(), i => {
    if i < a.length() {
      a[i]
    } else {
      b[i - a.length()]
    }
  })
  let end = inspect(both).unwrap().cbytes
  reject_reads(both, InvalidHeader)
  assert_eq(decompress(both[:end], Limits::new()).unwrap(), b"first")
  assert_eq(decompress(both[end:], Limits::new()).unwrap(), b"second")
}

///|
test "unsupported metadata wins over bad lengths and invalid ranges" {
  let src = wire(flags=0xff, n=0, block=0, cbytes=0)
  reject_reads(src, Unsupported(2, 1, 255))
  assert_true(
    get_items(src, -1, -1, Limits::new(max_output=0))
    is Err(Unsupported(2, 1, 255)),
  )
}

///|
test "truncated payload takes precedence over resource policy" {
  reject_reads(
    wire(cbytes=1000),
    InvalidHeader,
    limits=Limits::new(max_output=0),
  )
}
