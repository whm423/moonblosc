///|
test "logical block reads span split blocks, stored and short tails" {
  let limits = @moonblosc.Limits::new()
  for n in [0, 1, 77, 1024, 2048, 2051] {
    let raw = Bytes::makei(n, i => (i / 128).to_byte())
    for filter in [@moonblosc.Filter::None, Shuffle, BitShuffle] {
      let opts = @moonblosc.Options::new(
        typesize=4,
        block_size=1024,
        filter~,
        split_mode=Split,
      )
      let src = @moonblosc.compress(raw, opts).unwrap()
      let count = (n + 1023) / 1024
      for i in 0..<count {
        let expected = raw[i * 1024:if (i + 1) * 1024 > n {
            n
          } else {
            (i + 1) * 1024
          }]
        assert_eq(
          @moonblosc.read_block(src, i, limits).unwrap(),
          expected.to_owned(),
        )
      }
      for i in [-1, count, 2147483647] {
        assert_true(
          @moonblosc.read_block(src, i, limits) is Err(InvalidIndex(_)),
        )
      }
    }
  }
}
