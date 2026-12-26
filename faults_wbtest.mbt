///|
fn overwrite32(raw : Bytes, pos : Int32, n : Int32) -> Bytes {
  let copy = raw.to_fixedarray()
  @layout.put32(copy, pos, n)
  Bytes::from_array(copy)
}

///|
test "validate every split including unrequested blocks before decoding" {
  let lim = Limits::new()
  let opts = Options::new(
    typesize=4,
    block_size=1024,
    filter=BitShuffle,
    split_mode=Split,
  )
  let chunk = compress(Bytes::make(2048, 1), opts).unwrap()
  for i in 0..<2 {
    let mut pos = @layout.le32(chunk, 16 + i * 4)
    for j in 0..<4 {
      for length in [-1, 0, 257, 2147483647] {
        let bad = overwrite32(chunk, pos, length)
        let expected = BloscError::InvalidSplit(i, j)
        assert_true(decompress(bad, lim).unwrap_err() == expected)
        assert_true(read_block(bad, 0, lim).unwrap_err() == expected)
        assert_true(get_items(bad, 0, 0, lim).unwrap_err() == expected)
      }
      pos += 4 + @layout.le32(chunk, pos)
    }
  }
}

///|
test "payload errors are local, unlike malformed indexes" {
  let lim = Limits::new()
  let chunk = compress(
    Bytes::make(2048, 7),
    Options::new(typesize=4, block_size=1024, filter=None),
  ).unwrap()
  let second = @layout.le32(chunk, 20)
  let bad = Bytes::makei(chunk.length(), i => {
    if i >= second + 4 {
      0
    } else {
      chunk[i]
    }
  })
  assert_eq(get_items(bad, 0, 256, lim).unwrap(), Bytes::make(1024, 7))
  assert_true(get_items(bad, 255, 2, lim) is Err(CodecFailure(1, 0)))
  assert_true(decompress(bad, lim) is Err(CodecFailure(1, 0)))
  let broken = overwrite32(chunk, 20, 24)
  assert_true(get_items(broken, 0, 1, lim) is Err(InvalidIndex(_)))
}

///|
test "range requests honor chunk limits and reject oversized scratch claims" {
  let data = compress(Bytes::make(1024, 2), Options::new(typesize=1)).unwrap()
  for
    lim in [
      Limits::new(max_output=1023),
      Limits::new(max_block=1023),
      Limits::new(max_blocks=0),
    ] {
    assert_true(get_items(data, 0, 1, lim) is Err(LimitExceeded))
    assert_true(read_block(data, 0, lim) is Err(LimitExceeded))
  }
  let bad = overwrite32(data, 8, 715827542)
  assert_true(
    get_items(bad, 0, 1, Limits::new(max_block=715827542)) is Err(InvalidHeader),
  )
}

///|
test "replay 128 and 129 byte chunks smaller than one wide element" {
  for n in [128, 129] {
    for filter in [Filter::None, Shuffle, BitShuffle] {
      let input = Bytes::make(n, 77)
      let chunk = compress(input, Options::new(typesize=255, filter~)).unwrap()
      let lim = Limits::new()
      assert_eq(decompress(chunk, lim).unwrap(), input)
      assert_eq(get_items(chunk, 0, 0, lim).unwrap(), b"")
      assert_true(get_items(chunk, 0, 1, lim) is Err(InvalidRange(_, _)))
    }
  }
}
