///|
test "split mode follows size, width and short tail thresholds" {
  for w in [1, 2, 3, 4, 7, 8, 16, 17, 255] {
    for rows in [127, 128, 129, 256] {
      let size = w * rows
      let raw = Bytes::makei(size * 2 + 3, i => (i / size).to_byte())
      for mode in [@moonblosc.Filter::None, Shuffle, BitShuffle] {
        let opts = @moonblosc.Options::new(
          typesize=w,
          filter=mode,
          block_size=size,
          split_mode=Split,
        )
        let chunk = @moonblosc.compress(raw, opts).unwrap()
        let h = @moonblosc.inspect(chunk).unwrap()
        assert_true(!h.stored)
        assert_eq((h.flags & 16) == 0, w > 1 && w <= 16 && rows >= 128)
        assert_eq(
          @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
          raw,
        )
      }
    }
  }
}

///|
test "uncompressed first split next to compressed lanes" {
  let raw = Bytes::makei(1024, i => if i < 256 { i.to_byte() } else { 0 })
  let chunk = @moonblosc.compress(
    raw,
    @moonblosc.Options::new(typesize=4, filter=None, split_mode=Split),
  ).unwrap()
  assert_true(chunk.length() < 1024)
  assert_eq(chunk[20:24].to_owned(), b"\x00\x01\x00\x00")
  assert_eq(
    @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
    raw,
  )
}
