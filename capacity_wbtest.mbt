///|
test "stored capacity at the signed limit is representable for every width" {
  for w in 1..<=255 {
    let size = encoding_block_size(
      2147483631,
      Options::new(typesize=w, block_size=715827542),
    ).unwrap()
    assert_eq(size % w, 0)
    assert_true(size <= 715827542 && size > 715827542 - w)
  }
}

///|
test "a stored allocation that would overflow is rejected before allocation" {
  for n in [-1, 2147483632, 2147483647] {
    assert_true(
      encoding_block_size(n, Options::new(typesize=1)) is Err(LimitExceeded),
    )
  }
}

///|
test "an invalid width takes priority over an excessive encoding request" {
  assert_true(
    encoding_block_size(2147483647, Options::new(typesize=0))
    is Err(InvalidOptions),
  )
}
