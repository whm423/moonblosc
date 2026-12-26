///|
test "all byte widths preserve complete elements and trailing bytes" {
  for w in 1..<=255 {
    let n = 32 * w + 7
    let data = Bytes::makei(n, i => (i % w * 7 + i / (w * 8)).to_byte())
    let options = @moonblosc.Options::new(typesize=w, block_size=16 * w)
    let chunk = @moonblosc.compress(data, options).unwrap()
    assert_eq(@moonblosc.inspect(chunk).unwrap().typesize, w)
    assert_eq(
      @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
      data,
    )
  }
  for w in [-1, 0, 256] {
    assert_true(
      @moonblosc.compress(b"", @moonblosc.Options::new(typesize=w))
      is Err(InvalidOptions),
    )
  }
}
