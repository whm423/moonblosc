///|
test "stored reference with shuffle flag retains original byte order" {
  let src = b"\x02\x01\x33\x02\x07\x00\x00\x00\x07\x00\x00\x00\x17\x00\x00\x00MoonBit"
  let limits = @moonblosc.Limits::new()
  assert_eq(@moonblosc.decompress(src, limits).unwrap(), b"MoonBit")
  assert_true(
    @moonblosc.decompress(src, @moonblosc.Limits::new(max_output=6))
    is Err(LimitExceeded),
  )
  assert_true(@moonblosc.decompress(src[:22], limits) is Err(InvalidHeader))
}

///|
test "empty and tiny stored round trips" {
  for n in [0, 1, 127] {
    let raw = Bytes::makei(n, i => i.to_byte())
    let chunk = @moonblosc.compress(raw, @moonblosc.Options::new(typesize=4)).unwrap()
    assert_eq(chunk.length(), n + 16)
    assert_eq(
      @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
      raw,
    )
  }
  assert_true(
    @moonblosc.compress(b"abc", @moonblosc.Options::new(typesize=0))
    is Err(InvalidOptions),
  )
}
