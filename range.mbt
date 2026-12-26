///|
/// Read a logical block. Validate the entire layout, then decode only
/// the requested payload. Limits still apply to the declared chunk.
pub fn read_block(
  src : BytesView,
  index : Int32,
  limits : Limits,
) -> Result[Bytes, BloscError] {
  let h = match validate(src, limits) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  guard index >= 0 && index < block_count(h) else {
    return Err(InvalidIndex(index))
  }
  let size = logical_size(h, index)
  if h.stored {
    let offset = 16 + index * h.blocksize
    return Ok(src[offset:offset + size].to_owned())
  }
  let dst : FixedArray[Byte] = FixedArray::make(size, 0)
  if decode_into(src, h, index, dst, 0) is Err(e) {
    return Err(e)
  }
  Ok(Bytes::from_array(dst))
}
