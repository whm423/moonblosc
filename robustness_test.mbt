///|
test "strict input bounds and adversarial size fields" {
  let limits = @moonblosc.Limits::new(
    max_output=4096,
    max_block=1024,
    max_blocks=4,
  )
  let opts = @moonblosc.Options::new(typesize=4, block_size=1024)
  let chunk = @moonblosc.compress(Bytes::make(4096, 1), opts).unwrap()
  for n in 0..<chunk.length() {
    assert_true(@moonblosc.decompress(chunk[:n], limits) is Err(_))
  }
  let padded = Bytes::makei(chunk.length() + 1, i => {
    if i < chunk.length() {
      chunk[i]
    } else {
      0
    }
  })
  assert_true(@moonblosc.decompress(padded, limits) is Err(InvalidHeader))
  for pos in [4, 8, 12, 16, 20, 24, 28, 32] {
    for value in [0, 0x7fffffff, -1] {
      let bad = Bytes::makei(chunk.length(), i => {
        if i >= pos && i < pos + 4 {
          (value >> (8 * (i - pos))).to_byte()
        } else {
          chunk[i]
        }
      })
      assert_true(@moonblosc.decompress(bad, limits) is Err(_))
    }
  }
}

///|
test "fixed seed mixed content with non-aligned target sizes" {
  let mut state = 0xdecafbadU
  let lim = @moonblosc.Limits::new()
  for k in 0..<96 {
    let w = 1 << (k % 4)
    let size = 127 + k * 13
    let opt = @moonblosc.Options::new(
      typesize=w,
      filter=if k % 8 < 4 { Shuffle } else { None },
      block_size=size,
    )
    let raw = Bytes::makei(size * 3 + k, i => {
      state = state * 1664525U + 1013904223U
      if i / size == 1 {
        (state >> 24).to_byte()
      } else {
        (i % w).to_byte()
      }
    })
    let encoded = @moonblosc.compress(raw, opt).unwrap()
    assert_eq(@moonblosc.decompress(encoded, lim).unwrap(), raw)
  }
}
