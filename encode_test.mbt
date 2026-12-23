///|
fn noise(i : Int32) -> Byte {
  let x = i.reinterpret_as_uint() * 2654435761U
  (((x ^ (x >> 16)) * 2246822519U) >> 24).to_byte()
}

///|
test "compressed blocks plus raw split and whole-chunk fallback" {
  let opt = @moonblosc.Options::new(typesize=4, filter=None, block_size=1024)
  let lim = @moonblosc.Limits::new()
  let raw = Bytes::makei(2048, i => if i < 1024 { noise(i) } else { 0 })
  let mixed = @moonblosc.compress(raw, opt).unwrap()
  let h = @moonblosc.inspect(mixed).unwrap()
  assert_true(!h.stored && h.cbytes < raw.length() && h.blocksize == 1024)
  assert_eq(mixed[24:28].to_owned(), b"\x00\x04\x00\x00")
  assert_eq(@moonblosc.decompress(mixed, lim).unwrap(), raw)
  let stored = @moonblosc.compress(raw[:1024], opt).unwrap()
  assert_true(@moonblosc.inspect(stored).unwrap().stored)
  assert_eq(@moonblosc.decompress(stored, lim).unwrap(), raw[:1024].to_owned())
}

///|
test "compressed lengths at block boundaries" {
  let opt = @moonblosc.Options::new(typesize=2, filter=None, block_size=1024)
  for n in [128, 129, 1023, 1024, 1025, 2048, 2051] {
    let raw = Bytes::make(n, 9)
    let chunk = @moonblosc.compress(raw, opt).unwrap()
    assert_true(!@moonblosc.inspect(chunk).unwrap().stored)
    assert_eq(
      @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
      raw,
    )
  }
}
