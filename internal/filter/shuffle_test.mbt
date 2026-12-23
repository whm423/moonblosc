///|
test "byte planes preserve partial elements and neighboring blocks" {
  assert_eq(@filter.shuffle(b"aAbBcC!", 2), b"abcABC!")
  assert_eq(@filter.shuffle(b"abcdABCDxy", 4), b"aAbBcCdDxy")
  assert_eq(@filter.shuffle(b"abc", 8), b"abc")
  let arena = b".abcABC!.".to_fixedarray()
  @filter.restore(arena, 1, 7, 2)
  assert_eq(Bytes::from_array(arena), b".aAbBcC!.")
}
