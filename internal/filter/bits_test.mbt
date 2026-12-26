///|
test "eight alternating low bits and untouched tail" {
  let raw = b"\x00a\x01a\x02a\x03a\x04a\x05a\x06a\x07a!"
  let data = raw.to_fixedarray()
  @filter.bits(data, 0, 17, 2, inverse=false)
  assert_eq(
    Bytes::from_array(data),
    b"\xaa\xcc\xf0\x00\x00\x00\x00\x00\xff\x00\x00\x00\x00\xff\xff\x00!",
  )
  @filter.bits(data, 0, 17, 2, inverse=true)
  assert_eq(Bytes::from_array(data), raw)
}

///|
test "incomplete octets bypass the filter" {
  let raw = b"abcdefghijklmnopqr"
  let data = raw.to_fixedarray()
  @filter.bits(data, 0, 18, 2, inverse=false)
  assert_eq(Bytes::from_array(data), raw)
}
