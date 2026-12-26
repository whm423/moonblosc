///|
test "16 MiB with 256 blocks reads only intersecting payloads" {
  let raw = Bytes::make(16 * 1024 * 1024, 42)
  let chunk = compress(raw, Options::new(typesize=4, filter=None)).unwrap()
  let limits = Limits::new()
  let h = inspect(chunk).unwrap()
  assert_true(!h.stored && block_count(h) == 256)
  for
    item in [
      (0, 0, 0),
      (1024, 1024, 1),
      (16384 - 512, 1024, 2),
      (16384, 16384, 1),
      (4194303, 1, 1),
    ] {
    let (start, n, want) = item
    let (data, blocks) = items_counted(chunk, start, n, limits).unwrap()
    assert_eq(blocks, want)
    assert_eq(data, raw[start * 4:(start + n) * 4].to_owned())
  }
  let tiny = compress(b"abcdef", Options::new(typesize=2)).unwrap()
  assert_eq(items_counted(tiny, 1, 2, limits).unwrap(), (b"cdef", 0))
}

///|
test "partial last element and overflow-safe range checks" {
  let src = compress(b"abcdefg", Options::new(typesize=3)).unwrap()
  let lim = Limits::new()
  assert_eq(get_items(src, 2, 0, lim).unwrap(), b"")
  for
    pair in [(-1, 0), (0, -1), (3, 0), (1, 2), (1, 2147483647), (2147483647, 1)] {
    assert_true(get_items(src, pair.0, pair.1, lim) is Err(InvalidRange(_, _)))
  }
  let empty = compress(b"", Options::new(typesize=255)).unwrap()
  assert_eq(get_items(empty, 0, 0, lim).unwrap(), b"")
}
