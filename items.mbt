///|
/// Return complete elements in [start, start + count). The trailing
/// partial element is available through read_block or decompress.
pub fn get_items(
  src : BytesView,
  start : Int32,
  count : Int32,
  limits : Limits,
) -> Result[Bytes, BloscError] {
  match items_counted(src, start, count, limits) {
    Ok((data, _)) => Ok(data)
    Err(e) => Err(e)
  }
}

///|
/// The internal count tracks actual decode calls, independently of output size.
fn items_counted(
  src : BytesView,
  start : Int32,
  count : Int32,
  limits : Limits,
) -> Result[(Bytes, Int32), BloscError] {
  let h = match validate(src, limits) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let total = h.nbytes / h.typesize
  // Bound the factors before adding or multiplying, even on 32-bit targets.
  guard start >= 0 && start <= total && count >= 0 && count <= total - start else {
    return Err(InvalidRange(start, count))
  }
  if count == 0 {
    return Ok((b"", 0))
  }
  let lo = start * h.typesize
  let hi = lo + count * h.typesize
  if h.stored {
    return Ok((src[16 + lo:16 + hi].to_owned(), 0))
  }
  let dst : FixedArray[Byte] = FixedArray::make(hi - lo, 0)
  let block : FixedArray[Byte] = FixedArray::make(h.blocksize, 0)
  let mut decoded = 0
  for i in (lo / h.blocksize)..<=((hi - 1) / h.blocksize) {
    if decode_into(src, h, i, block, 0) is Err(e) {
      return Err(e)
    }
    decoded += 1
    let base = i * h.blocksize
    let left = if lo > base { lo - base } else { 0 }
    let right = if hi - base < h.blocksize { hi - base } else { h.blocksize }
    block.blit_to(
      dst,
      src_offset=left,
      dst_offset=base + left - lo,
      len=right - left,
    )
  }
  Ok((Bytes::from_array(dst), decoded))
}
