///|
/// Build an indexed chunk with independently controlled physical placement.
/// Each raw stream stays below the split threshold.
fn records(block : Int32, width : Int32, tail : Int32) -> (Bytes, Bytes) {
  let n = block * 3 + tail
  let raw = Bytes::makei(n, i => (i * 73 + i / 7 + 31).to_byte())
  let parts = Array::makei(4, i => {
    let end = if i == 3 { n } else { (i + 1) * block }
    [raw[i * block:end].to_owned()]
  })
  (framed(parts, block, width~, tail~, order=[3, 1, 0, 2]), raw)
}

///|
fn select_slice(
  src : BytesView,
  raw : Bytes,
  w : Int32,
  first : Int32,
  count : Int32,
  expected_blocks : Int32,
) -> Unit raise {
  let (output, visited) = items_counted(src, first, count, Limits::new()).unwrap()
  assert_eq(visited, expected_blocks)
  assert_eq(output, raw[first * w:(first + count) * w].to_owned())
}

///|
test "a single element can span more than two physical blocks" {
  let (src, raw) = records(2, 7, 1)
  select_slice(src, raw, 7, 0, 1, 4)
}

///|
test "unaligned elements can straddle either side of a short block" {
  let (src, raw) = records(5, 3, 4)
  select_slice(src, raw, 3, 1, 1, 2)
  select_slice(src, raw, 3, 3, 1, 2)
  select_slice(src, raw, 3, 2, 1, 1)
}

///|
test "selection ending exactly at a boundary never decodes the next block" {
  let (src, raw) = records(15, 3, 7)
  select_slice(src, raw, 3, 1, 9, 2)
  select_slice(src, raw, 3, 5, 5, 1)
}

///|
test "selection beginning on a boundary ignores the preceding physical neighbor" {
  let (src, raw) = records(12, 4, 8)
  select_slice(src, raw, 4, 3, 4, 2)
  select_slice(src, raw, 4, 9, 2, 1)
}

///|
test "a view over the middle of a container uses chunk relative offsets" {
  let (src, raw) = records(17, 4, 14)
  let container = Bytes::makei(src.length() + 41, i => {
    if i < 13 || i >= src.length() + 13 {
      0xff
    } else {
      src[i - 13]
    }
  })
  let view = container[13:13 + src.length()]
  select_slice(view, raw, 4, 4, 10, 4)
  assert_eq(read_block(view, 3, Limits::new()).unwrap(), raw[51:].to_owned())
  assert_eq(decompress(view, Limits::new()).unwrap(), raw)
}

///|
test "every interval in a small permuted chunk matches the original slice" {
  let (src, raw) = records(11, 2, 10)
  for start in 0..<=21 {
    for end in start..<=21 {
      let (out, visits) = items_counted(src, start, end - start, Limits::new()).unwrap()
      let mut seen = 0
      for i in 0..<4 {
        if start < end && i * 11 < 2 * end && (i + 1) * 11 > 2 * start {
          seen += 1
        }
      }
      assert_eq(visits, seen)
      assert_eq(out, raw[2 * start:2 * end].to_owned())
    }
  }
}

///|
test "the final partial element is visible only through byte-oriented reads" {
  let (src, raw) = records(13, 5, 8)
  select_slice(src, raw, 5, 8, 1, 1)
  select_slice(src, raw, 5, 9, 0, 0)
  let lim = Limits::new()
  assert_true(get_items(src, 9, 1, lim) is Err(InvalidRange(9, 1)))
  assert_eq(read_block(src, 3, lim).unwrap(), raw[39:].to_owned())
  assert_eq(decompress(src, lim).unwrap(), raw)
}

///|
test "a nonempty chunk made entirely of a partial record has no elements" {
  let (src, raw) = records(5, 255, 3)
  select_slice(src, raw, 255, 0, 0, 0)
  assert_true(get_items(src, 0, 1, Limits::new()) is Err(InvalidRange(0, 1)))
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
}

///|
test "integer extremes report the original range without scaling or wrapping" {
  let (src, _) = records(255, 255, 1)
  for
    r in [
      (-2147483648, 0),
      (0, -2147483648),
      (1, 2147483647),
      (2147483647, 2147483647),
      (4, 0),
      (3, 1),
    ] {
    let err = get_items(src, r.0, r.1, Limits::new()).unwrap_err()
    assert_true(err == InvalidRange(r.0, r.1))
  }
}

///|
test "negative and oversized block coordinates are preserved on reordered data" {
  let (src, _) = records(128, 3, 1)
  for i in [-2147483648, -1, 4, 2147483647] {
    assert_true(
      read_block(src, i, Limits::new()).unwrap_err() == InvalidIndex(i),
    )
  }
}

///|
test "zero length selections never decode even at a broken payload boundary" {
  let src = framed([[b"\x00"], [b"\x00"]], 128, width=4)
  for start in [0, 1, 31, 32, 33, 64] {
    assert_eq(items_counted(src, start, 0, Limits::new()).unwrap(), (b"", 0))
  }
}

///|
test "reading the last block first does not leak state into later selections" {
  let src = framed([[repeated_a], [repeated_b], [b"tail"]], 128, tail=4, order=[
    1, 2, 0,
  ])
  let lim = Limits::new()
  let saved = get_items(src, 254, 6, lim).unwrap()
  assert_eq(read_block(src, 0, lim).unwrap(), Bytes::make(128, 97))
  assert_eq(get_items(src, 127, 2, lim).unwrap(), b"ab")
  assert_eq(saved, b"bbtail")
  assert_eq(get_items(src, 254, 6, lim).unwrap(), saved)
}

///|
test "a stored bitshuffle chunk ignores both filter and splitting on item reads" {
  let raw = Bytes::makei(1025, i => (i * 73).to_byte())
  let header = wire(flags=0x26, width=4, n=1025, block=512, cbytes=1041)
  let src = Bytes::makei(1041, i => if i < 16 { header[i] } else { raw[i - 16] })
  select_slice(src, raw, 4, 127, 129, 0)
  assert_eq(read_block(src, 2, Limits::new()).unwrap(), raw[1024:].to_owned())
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
}

///|
test "stored chunk slices can cross an element boundary inside a logical block" {
  let raw = b"abcdefghijklmnop"
  let h = wire(flags=0x33, width=3, n=16, block=5, cbytes=32)
  let src = Bytes::makei(32, i => if i < 16 { h[i] } else { raw[i - 16] })
  select_slice(src, raw, 3, 1, 4, 0)
  assert_eq(read_block(src, 2, Limits::new()).unwrap(), b"klmno")
}

///|
test "a raw shuffled block with a partial record must restart lanes locally" {
  let src = framed([[b"adbecf!"], [b"gjhkil?"]], 7, width=3, flags=0x31, order=[
    1, 0,
  ])
  let raw = b"abcdef!ghijkl?"
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
  select_slice(src, raw, 3, 2, 2, 2)
}

///|
test "a bitshuffled full block may precede an unfiltered nine-row tail" {
  let src = framed(
    [
      [b"\xaa\xff\xcc\xff\xf0\xff\x00\xff\x00\xff\x00\xff\x00\xff\x00\xff"],
      [b"abcdefghi"],
    ],
    16,
    flags=0x34,
    tail=9,
  )
  let raw = b"\x00\x01\x02\x03\x04\x05\x06\x07\xff\xff\xff\xff\xff\xff\xff\xffabcdefghi"
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
  select_slice(src, raw, 1, 14, 5, 2)
}

///|
test "an unfiltered nine-row block may precede a bitshuffled eight-row tail" {
  let src = framed(
    [[b"abcdefghi"], [b"\xaa\xcc\xf0\x00\x00\x00\x00\x00"]],
    9,
    flags=0x34,
    tail=8,
  )
  let raw = b"abcdefghi\x00\x01\x02\x03\x04\x05\x06\x07"
  assert_eq(decompress(src, Limits::new()).unwrap(), raw)
  select_slice(src, raw, 1, 7, 4, 2)
}

///|
test "three-lane reads across mixed compressed and raw split blocks retain order" {
  let ramp = Bytes::makei(128, i => i.to_byte())
  let src = framed(
    [[repeated_a, ramp, repeated_b], [ramp, repeated_b, repeated_a]],
    384,
    width=3,
    flags=0x21,
    order=[1, 0],
  )
  let lim = Limits::new()
  assert_eq(get_items(src, 127, 2, lim).unwrap(), b"a\x7fb\x00ba")
  assert_eq(items_counted(src, 128, 1, lim).unwrap(), (b"\x00ba", 1))
}

///|
test "a maximum-width selection crosses a compressed block and a partial tail" {
  let raw = Bytes::makei(255 * 17 + 254, i => (i / 255).to_byte())
  let src = compress(
    raw,
    Options::new(
      typesize=255,
      block_size=2040,
      filter=BitShuffle,
      split_mode=Split,
    ),
  ).unwrap()
  assert_true(inspect(src).unwrap().flags == 0x34)
  select_slice(src, raw, 255, 7, 10, 3)
  assert_eq(read_block(src, 2, Limits::new()).unwrap(), raw[4080:].to_owned())
}

///|
test "a single wide range decodes every intersecting compressed block once" {
  let raw = Bytes::makei(1024 * 40, i => (i / 1024).to_byte())
  let src = compress(
    raw,
    Options::new(
      typesize=4,
      block_size=1024,
      filter=BitShuffle,
      split_mode=Split,
    ),
  ).unwrap()
  select_slice(src, raw, 4, 255, 38 * 256 + 2, 40)
  select_slice(src, raw, 4, 256, 38 * 256, 38)
}
