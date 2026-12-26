///|
test "absolute offsets and physically reversed blocks" {
  let raw = Bytes::makei(2048, i => (i / 1024).to_byte())
  let original = @hex.decode(
    "0201300400080000000400003c000000180000002a0000000e0000001f000100ffffffea5000000000000e0000001f010100ffffffea500101010101",
  )
  assert_eq(original[16].to_int(), 24)
  let second = original[20].to_int()
  let reversed = Bytes::makei(original.length(), i => {
    if i == 16 {
      (24 + original.length() - second).to_byte()
    } else if i == 20 {
      (24).to_byte()
    } else if i < 24 {
      original[i]
    } else if i - 24 < original.length() - second {
      original[second + i - 24]
    } else {
      original[i - (original.length() - second)]
    }
  })
  for input in [original, reversed] {
    for i in 0..<2 {
      assert_eq(
        @moonblosc.read_block(input, i, @moonblosc.Limits::new()).unwrap(),
        Bytes::make(1024, i.to_byte()),
      )
    }
    assert_eq(
      @moonblosc.decompress(input, @moonblosc.Limits::new()).unwrap(),
      raw,
    )
  }
  for bad_start in [0, 23, 24, 25, second - 1, second + 1, 255] {
    let bad = Bytes::makei(original.length(), i => {
      if i == 20 {
        bad_start.to_byte()
      } else {
        original[i]
      }
    })
    assert_true(@moonblosc.decompress(bad, @moonblosc.Limits::new()) is Err(_))
  }
  assert_true(
    @moonblosc.decompress(original, @moonblosc.Limits::new(max_blocks=1))
    is Err(LimitExceeded),
  )
  assert_true(
    @moonblosc.decompress(original, @moonblosc.Limits::new(max_block=1023))
    is Err(LimitExceeded),
  )
  let truncated = Bytes::makei(20, i => {
    if i == 12 {
      (20).to_byte()
    } else {
      original[i]
    }
  })
  assert_true(
    @moonblosc.decompress(truncated, @moonblosc.Limits::new())
    is Err(InvalidIndex(_)),
  )
}
