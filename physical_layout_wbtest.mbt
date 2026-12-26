///|
test "a split block must divide evenly even with a valid stream count" {
  let src = framed([[repeated_a, repeated_b]], 257, width=2, flags=0x20)
  reject_reads(src, InvalidSplit(0, 0))
}

///|
test "an absent final split fails at its logical lane" {
  let src = framed(
    [[repeated_a, repeated_b], [repeated_a]],
    256,
    width=2,
    flags=0x21,
    order=[1, 0],
  )
  reject_reads(src, InvalidSplit(1, 1))
}

///|
test "a split prefix cannot straddle the end of the chunk" {
  let src = framed([[repeated_a, repeated_b]], 256, width=2, flags=0x21)
  for left in 1..<=3 {
    let end = 24 + repeated_a.length() + left
    let cut = overwrite32(src[:end].to_owned(), 12, end)
    reject_reads(cut, InvalidSplit(0, 1))
  }
}

///|
test "a raw split cannot fit more than its decoded span" {
  let src = framed(
    [[Bytes::make(129, 0), repeated_b]],
    256,
    width=2,
    flags=0x20,
  )
  reject_reads(src, InvalidSplit(0, 0))
}

///|
test "a zero length split in an unselected tail invalidates every read" {
  let src = framed([[repeated_a], [b""]], 128, tail=1)
  reject_reads(src, InvalidSplit(1, 0))
}

///|
test "extra streams in a no-split block leave unclaimed bytes" {
  let src = framed([[repeated_a, repeated_b]], 256, width=2)
  reject_reads(src, InvalidIndex(0))
}

///|
test "a short final block cannot opt into splitting even with enough rows" {
  let src = framed(
    [[repeated_a, repeated_b], [repeated_a, repeated_b]],
    512,
    width=2,
    flags=0x20,
    tail=256,
  )
  reject_reads(src, InvalidIndex(1))
}

///|
test "a physically final block cannot leave trailing padding inside cbytes" {
  let src = framed([[repeated_a], [repeated_b]], 128, order=[1, 0])
  let padded = Bytes::makei(src.length() + 1, i => {
    if i < src.length() {
      src[i]
    } else {
      0
    }
  })
  reject_reads(overwrite32(padded, 12, padded.length()), InvalidIndex(0))
}

///|
test "negative offsets sort before legitimate logical block zero" {
  let src = framed([[repeated_a], [repeated_b]], 128)
  reject_reads(overwrite32(src, 20, -2147483648), InvalidIndex(1))
}

///|
test "offsets relative to the payload are not absolute chunk positions" {
  let src = framed([[repeated_a], [repeated_b]], 128, order=[1, 0])
  reject_reads(overwrite32(src, 20, 0), InvalidIndex(1))
}

///|
test "a physical gap before the first payload is invalid after sorting" {
  let src = framed([[repeated_a], [repeated_b], [repeated_a]], 128, order=[
    2, 0, 1,
  ])
  reject_reads(overwrite32(src, 24, 29), InvalidIndex(2))
}

///|
test "a start beyond cbytes invalidates the preceding physical interval" {
  let src = framed([[repeated_a], [repeated_b], [repeated_a]], 128, order=[
    2, 0, 1,
  ])
  reject_reads(overwrite32(src, 20, 2147483647), InvalidIndex(0))
}

///|
test "a start equal to cbytes cannot describe a nonempty last block" {
  let src = framed([[repeated_a], [repeated_b]], 128, order=[1, 0])
  let pos = @layout.le32(src, 16)
  reject_reads(overwrite32(src[:pos].to_owned(), 12, pos), InvalidIndex(0))
}

///|
test "a split cannot extend one byte into the next physical neighbor" {
  let src = framed([[repeated_a], [repeated_b]], 128, order=[1, 0])
  reject_reads(
    overwrite32(src, 24, repeated_b.length() + 1),
    InvalidSplit(1, 0),
  )
}

///|
test "a length prefix cannot consume the next physical block header" {
  let src = framed([[repeated_a], [repeated_b]], 128, order=[1, 0])
  for end in 25..<=27 {
    reject_reads(overwrite32(src, 16, end), InvalidSplit(1, 0))
  }
}

///|
test "an oversized logical block count fails before sorting a partial table" {
  let src = framed([[repeated_a]], 128)
  reject_reads(overwrite32(src, 4, 128 * 5), InvalidIndex(0))
}

///|
test "a final partial index word cannot masquerade as a complete entry" {
  let src = framed([[repeated_a], [repeated_b]], 128)
  for n in 21..<=23 {
    reject_reads(overwrite32(src[:n].to_owned(), 12, n), InvalidIndex(0))
  }
}

///|
test "a short raw tail can appear first in physical order" {
  let src = framed([[repeated_a], [repeated_b], [b"!"]], 128, tail=1, order=[
    2, 0, 1,
  ])
  let lim = Limits::new()
  assert_eq(read_block(src, 2, lim).unwrap(), b"!")
  assert_eq(get_items(src, 254, 3, lim).unwrap(), b"bb!")
  assert_eq(
    decompress(src, lim).unwrap(),
    Bytes::makei(257, i => if i < 128 { 97 } else if i < 256 { 98 } else { 33 }),
  )
}

///|
test "logical codec errors keep both coordinates when blocks are permuted" {
  let src = framed(
    [[repeated_a, repeated_b], [repeated_b, b"\x00"], [repeated_b, repeated_a]],
    256,
    width=2,
    flags=0x21,
    order=[1, 2, 0],
  )
  let lim = Limits::new()
  assert_true(decompress(src, lim) is Err(CodecFailure(1, 1)))
  assert_true(read_block(src, 1, lim) is Err(CodecFailure(1, 1)))
  assert_true(get_items(src, 127, 2, lim) is Err(CodecFailure(1, 1)))
  assert_eq(get_items(src, 256, 1, lim).unwrap(), b"ba")
  assert_eq(get_items(src, 127, 1, lim).unwrap(), b"ab")
}

///|
test "full decode reports the first logical fault regardless of physical order" {
  let src = framed([[b"\x00"], [repeated_b], [b"\x50short"]], 128, order=[
    2, 1, 0,
  ])
  let lim = Limits::new()
  assert_true(decompress(src, lim) is Err(CodecFailure(0, 0)))
  assert_true(read_block(src, 2, lim) is Err(CodecFailure(2, 0)))
  assert_eq(get_items(src, 128, 128, lim).unwrap(), Bytes::make(128, 98))
}

///|
test "a later layout defect takes precedence over the first bad stream" {
  let src = framed([[b"\x00"], [b""]], 128)
  reject_reads(src, InvalidSplit(1, 0))
}

///|
test "invalid selection is rejected before touching a broken stream" {
  let src = framed([[b"\x00"]], 128)
  let lim = Limits::new()
  assert_true(get_items(src, 127, 2, lim) is Err(InvalidRange(127, 2)))
  assert_true(read_block(src, 1, lim) is Err(InvalidIndex(1)))
  assert_eq(get_items(src, 128, 0, lim).unwrap(), b"")
}

///|
test "even a single element read validates every lane in its block" {
  let src = framed(
    [[repeated_a, repeated_b, repeated_a, b"\x00"]],
    512,
    width=4,
    flags=0x20,
  )
  assert_true(get_items(src, 0, 1, Limits::new()) is Err(CodecFailure(0, 3)))
}
