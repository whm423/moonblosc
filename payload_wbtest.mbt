///|
/// Construct independent wire examples. The outer array is in logical order.
/// Supplying an explicit physical order models a parallel producer.
fn framed(
  blocks : Array[Array[Bytes]],
  size : Int32,
  width~ : Int32 = 1,
  flags~ : Int32 = 0x30,
  tail~ : Int32 = size,
  order~ : Array[Int32] = Array::makei(blocks.length(), i => i),
) -> Bytes {
  let k = blocks.length()
  let mut total = 16 + 4 * k
  for group in blocks {
    for lane in group {
      total += 4 + lane.length()
    }
  }
  let src : FixedArray[Byte] = FixedArray::make(total, 0)
  src.blit_from_bytesview(
    0,
    wire(flags~, width~, n=(k - 1) * size + tail, block=size, cbytes=total),
  )
  let mut p = 16 + k * 4
  for i in order {
    @layout.put32(src, 16 + 4 * i, p)
    for lane in blocks[i] {
      @layout.put32(src, p, lane.length())
      src.blit_from_bytesview(p + 4, lane)
      p += 4 + lane.length()
    }
  }
  Bytes::from_array(src)
}

///|
/// One literal, a 122-byte copy at distance one, then five literals.
let repeated_a = b"\x1fa\x01\x00\x67\x50aaaaa"

///|
let repeated_b = b"\x1fb\x01\x00\x67\x50bbbbb"

///|
fn codec_error(payload : Bytes, size~ : Int32 = 128) -> Unit raise {
  let src = framed([[payload]], size)
  let lim = Limits::new()
  // Structure is valid, so empty reads must still succeed.
  assert_eq(get_items(src, 0, 0, lim).unwrap(), b"")
  assert_true(read_block(src, 0, lim) is Err(CodecFailure(0, 0)))
  assert_true(get_items(src, 0, 1, lim) is Err(CodecFailure(0, 0)))
  assert_true(decompress(src, lim) is Err(CodecFailure(0, 0)))
}

///|
fn full_vector(payload : Bytes, expected : Bytes) -> Unit raise {
  let src = framed([[payload]], expected.length())
  let lim = Limits::new()
  assert_true(payload.length() < expected.length())
  assert_eq(decompress(src, lim).unwrap(), expected)
  assert_eq(read_block(src, 0, lim).unwrap(), expected)
  assert_eq(
    get_items(src, expected.length() - 5, 5, lim).unwrap(),
    expected[expected.length() - 5:].to_owned(),
  )
}

///|
test "LZ4 literal run ends before its advertised length" {
  codec_error(b"\x50abcd")
}

///|
test "LZ4 extended literal length needs a terminating byte" {
  codec_error(b"\xf0\xff", size=512)
}

///|
test "LZ4 match offset needs two bytes" {
  codec_error(b"\x1fa\x01")
}

///|
test "LZ4 zero distance cannot reuse the current output byte" {
  codec_error(b"\x1fa\x00\x00\x67\x50aaaaa")
}

///|
test "LZ4 dictionary references cannot escape a split" {
  codec_error(b"\x1fa\x02\x00\x67\x50aaaaa")
}

///|
test "LZ4 match length extension cannot end on a continuation" {
  codec_error(b"\x1fa\x01\x00\xff", size=512)
}

///|
test "LZ4 final match without a literal sequence is rejected" {
  codec_error(b"\x1fa\x01\x00\x6c")
}

///|
test "a valid short literal stream cannot silently zero fill a block" {
  codec_error(b"\x50hello")
}

///|
test "a valid LZ4 match stream one byte short fails exact output validation" {
  codec_error(repeated_a, size=129)
}

///|
test "a match stream one byte too long fails the output cap" {
  codec_error(repeated_a, size=127)
}

///|
test "LZ4 repeated match extensions stop at the declared capacity" {
  codec_error(b"\x1fa\x01\x00\xff\xff\x67\x50aaaaa")
}

///|
test "equal sized streams are raw even when they resemble LZ4 tokens" {
  let src = framed([[repeated_a]], repeated_a.length())
  assert_eq(decompress(src, Limits::new()).unwrap(), repeated_a)
}

///|
test "LZ4 overlapping distance-one copy spans most of the block" {
  full_vector(repeated_a, Bytes::make(128, 97))
}

///|
test "LZ4 distance-three match wraps a non-power-of-two pattern" {
  full_vector(
    b"\x3fabc\x03\x00\x05\x50abcab",
    Bytes::makei(32, i => b"abc"[i % 3]),
  )
}

///|
test "LZ4 long match crosses multiple 255 extension boundaries" {
  full_vector(b"\x1fa\x01\x00\xff\xff\x67\x50aaaaa", Bytes::make(638, 97))
}

///|
test "LZ4 match nibble fifteen accepts a zero extension" {
  full_vector(b"\x1fa\x01\x00\x00\x50aaaaa", Bytes::make(25, 97))
}

///|
test "LZ4 literal nibble fifteen consumes its explicit zero extension" {
  full_vector(
    b"\xff\x000123456789abcde\x0f\x00\x0b\x5001234",
    Bytes::makei(50, i => b"0123456789abcde"[i % 15]),
  )
}

///|
test "separate LZ4 matches can refer back to earlier sequences" {
  full_vector(
    b"\x48abcd\x04\x00\x0c\x10\x00\x50abcda",
    Bytes::makei(37, i => b"abcd"[i % 4]),
  )
}

///|
test "a split cannot borrow the previous split as its LZ4 dictionary" {
  let src = framed(
    [[repeated_a, b"\x0f\x01\x00\x68\x50aaaaa"]],
    256,
    flags=0x20,
    width=2,
  )
  assert_true(decompress(src, Limits::new()) is Err(CodecFailure(0, 1)))
}

///|
test "a short split cannot borrow spare capacity from its neighbor" {
  let src = framed(
    [[b"\x1fa\x01\x00\x66\x50aaaaa", b"\x1fb\x01\x00\x68\x50bbbbb"]],
    256,
    flags=0x20,
    width=2,
  )
  assert_true(read_block(src, 0, Limits::new()) is Err(CodecFailure(0, 0)))
}
