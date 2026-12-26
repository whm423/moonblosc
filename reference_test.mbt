///|
/// Shared by checked-in fixtures and temporary C-Blosc samples in CI.
/// The expected selection comes from the independent blosc_getitem call.
fn verify_reference(
  chunk : Bytes,
  raw : Bytes,
  width : Int32,
  start : Int32,
  count : Int32,
  selected : Bytes,
) -> Unit raise {
  let limits = @moonblosc.Limits::new()
  let h = @moonblosc.inspect(chunk).unwrap()
  assert_eq(h.typesize, width)
  assert_eq(h.nbytes, raw.length())
  assert_eq(h.cbytes, chunk.length())
  assert_eq(
    @moonblosc.get_items(chunk, start, count, limits).unwrap(),
    selected,
  )
  let step = h.blocksize
  for offset = 0; offset < raw.length(); offset = offset + step {
    let end = if raw.length() - offset < step {
      raw.length()
    } else {
      offset + step
    }
    assert_eq(
      @moonblosc.read_block(chunk, offset / step, limits).unwrap(),
      raw[offset:end].to_owned(),
    )
  }
  assert_eq(@moonblosc.decompress(chunk, limits).unwrap(), raw)
}
