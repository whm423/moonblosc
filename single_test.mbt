///|
/// C-Blosc v1.21.7 "zeros" fixture from the manifest.
let zeros = b"\x02\x01\x30\x04\x00\x04\x00\x00\x00\x04\x00\x00\x26\x00\x00\x00\x14\x00\x00\x00\x0e\x00\x00\x00\x1f\x00\x01\x00\xff\xff\xff\xea\x50\x00\x00\x00\x00\x00"

///|
test "bounded LZ4 output and exact split length" {
  let lim = @moonblosc.Limits::new()
  assert_eq(@moonblosc.decompress(zeros, lim).unwrap(), Bytes::make(1024, 0))
  for pair in [(4, 1), (5, 3), (20, 13), (20, 15), (24, 0), (16, 18)] {
    let bad = Bytes::makei(38, i => {
      if i == pair.0 {
        pair.1.to_byte()
      } else {
        zeros[i]
      }
    })
    assert_true(@moonblosc.decompress(bad, lim) is Err(_))
  }
  assert_true(@moonblosc.decompress(zeros[:37], lim) is Err(InvalidHeader))
}
