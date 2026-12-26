///|
test "bitshuffle roundtrip handles offsets and partial elements" {
  for w in [1, 2, 3, 4, 7, 8, 17, 255] {
    for n in [0, 1, 127, 128, 129, 256 * w + 1, 264 * w + w - 1, 265 * w] {
      let raw = Bytes::makei(n, i => (i / 16).to_byte())
      let chunk = @moonblosc.compress(
        raw,
        @moonblosc.Options::new(
          typesize=w,
          filter=BitShuffle,
          block_size=128 * w,
        ),
      ).unwrap()
      assert_true((chunk[2].to_int() & 4) != 0)
      assert_eq(
        @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
        raw,
      )
    }
  }
}
