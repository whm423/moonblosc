///|
/// Numeric samples are bit strings. Converting to a floating point value here
/// would lose the distinction between some NaN payloads on some targets.
fn exact_records(pattern : Bytes, width : Int32) -> Unit raise {
  let block = width * 128
  let raw = Bytes::makei(2 * block + width * 9, i => {
    pattern[i % pattern.length()]
  })
  let lim = Limits::new()
  for filter in [Filter::None, Shuffle, BitShuffle] {
    let src = compress(
      raw,
      Options::new(typesize=width, block_size=block, filter~, split_mode=Split),
    ).unwrap()
    let h = inspect(src).unwrap()
    assert_eq((h.flags & 16) == 0, width <= 16)
    assert_true(!h.stored && h.blocksize == block)
    assert_eq(decompress(src, lim).unwrap(), raw)
    select_slice(src, raw, width, 125, 8, 2)
    select_slice(src, raw, width, 255, 10, 2)
    assert_eq(read_block(src, 2, lim).unwrap(), raw[2 * block:].to_owned())
  }
}

///|
test "float32 signed zero and distinct quiet NaN payloads" {
  exact_records(
    b"\x00\x00\x00\x00\x00\x00\x00\x80\x01\x00\xc0\x7f\x23\x01\xc0\xff", 4,
  )
}

///|
test "float64 infinities and signed subnormal limits" {
  exact_records(
    b"\x00\x00\x00\x00\x00\x00\xf0\x7f\x00\x00\x00\x00\x00\x00\xf0\xff\x01\x00\x00\x00\x00\x00\x00\x00\xff\xff\xff\xff\xff\xff\x0f\x80",
    8,
  )
}

///|
test "big-endian float64 signaling NaNs retain their exact mantissas" {
  exact_records(
    b"\x7f\xf0\x00\x00\x00\x00\x00\x01\xff\xf0\x00\x00\x00\xab\xcd\xef\x80\x00\x00\x00\x00\x00\x00\x00\x3f\xf0\x00\x00\x00\x00\x00\x00",
    8,
  )
}

///|
test "half precision exponent transitions preserve normal and subnormal neighbors" {
  exact_records(b"\xff\x03\x00\x04\xff\x7b\x00\x7c\x01\x7c\x00\x80", 2)
}

///|
test "packed signed 24-bit ADC samples keep the sign byte at wraparound" {
  exact_records(
    b"\xff\xff\x7f\x00\x00\x80\xff\xff\xff\x00\x00\x00\x01\x00\x00", 3,
  )
}

///|
test "five-byte channel and timestamp records keep field boundaries" {
  exact_records(
    b"\xff\xfe\xfe\xff\xff\x00\xff\xff\xff\xff\x01\x00\x00\x00\x00\x02\x01\x00\x00\x00",
    5,
  )
}

///|
test "unsigned 64-bit counters preserve bits beyond JavaScript exact integers" {
  exact_records(
    b"\x01\x00\x00\x00\x00\x00\x20\x00\xff\xff\xff\xff\xff\xff\xff\xff\x00\x00\x00\x00\x00\x00\x00\x80\xff\xff\xff\xff\xff\xff\xff\x7f",
    8,
  )
}

///|
test "complex64 interleaved real and imaginary signs stay in their lanes" {
  exact_records(
    b"\x00\x00\x80\x3f\x00\x00\x00\x80\x00\x00\x00\x80\x00\x00\x80\x3f\x00\x00\xc0\x7f\x00\x00\x80\xbf",
    8,
  )
}

///|
test "sixteen-byte complex samples preserve both ends of a maximal split" {
  exact_records(
    b"\x01\x00\x00\x00\x00\x00\xf0\x7f\x00\x00\x00\x00\x00\x00\x00\x80\x00\x00\x00\x00\x00\x00\xf0\x3f\x01\x00\x00\x00\x00\x00\x00\x80",
    16,
  )
}

///|
test "seventeen-byte tagged records remain intact beyond the split limit" {
  exact_records(
    b"\x01\xff\xff\xff\xff\xff\xff\xff\xff\x00\x00\x00\x00\x00\x00\x00\x00\xfe\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10",
    17,
  )
}
