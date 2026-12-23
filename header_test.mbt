///|
/// Header bytes from testdata/manifest.json, with no payload.
test "inspect C-Blosc stored and compressed headers" {
  guard @moonblosc.inspect(
      b"\x02\x01\x32\x01\x07\x00\x00\x00\x07\x00\x00\x00\x17\x00\x00\x00",
    )
    is Ok(a) else {
    fail("tiny")
  }
  assert_true(a.stored && a.nbytes == 7 && a.cbytes == 23)
  guard @moonblosc.inspect(
      b"\x02\x01\x30\x04\x00\x04\x00\x00\x00\x04\x00\x00\x26\x00\x00\x00",
    )
    is Ok(b) else {
    fail("zeros")
  }
  assert_true(
    !b.stored && b.blocksize == 1024 && b.cbytes == 38 && b.typesize == 4,
  )
}

///|
test "inspect refuses short, unknown and reserved headers" {
  assert_true(@moonblosc.inspect(b"short") is Err(InvalidHeader))
  let h = b"\x02\x01\x30\x04\x00\x04\x00\x00\x00\x04\x00\x00\x26\x00\x00\x00"
  for
    change in [
      (0, 1),
      (1, 2),
      (2, 0x38),
      (2, 0x40),
      (2, 0x34),
      (3, 3),
      (3, 0),
      (7, 255),
    ] {
    let input = Bytes::makei(16, i => {
      if i == change.0 {
        change.1.to_byte()
      } else {
        h[i]
      }
    })
    assert_true(@moonblosc.inspect(input) is Err(_))
  }
}
