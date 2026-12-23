///|
/// Decode exactly one complete chunk. Check lengths before allocation.
pub fn decompress(
  src : BytesView,
  limits : Limits,
) -> Result[Bytes, BloscError] {
  let h = match inspect(src) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  guard src.length() == h.cbytes else { return Err(InvalidHeader) }
  let count = if h.nbytes == 0 { 0 } else { 1 + (h.nbytes - 1) / h.blocksize }
  guard h.nbytes <= limits.max_output &&
    h.blocksize <= limits.max_block &&
    count <= limits.max_blocks else {
    return Err(LimitExceeded)
  }
  if h.stored {
    return Ok(src[16:].to_owned())
  }
  Err(Unsupported(h.version, h.versionlz, h.flags))
}
