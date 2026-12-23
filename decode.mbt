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
  guard count == 1 && (h.flags & 0x11) == 0x10 else {
    return Err(Unsupported(h.version, h.versionlz, h.flags))
  }
  guard h.cbytes >= 24 && @layout.le32(src, 16) == 20 else {
    return Err(InvalidIndex(0))
  }
  let length = @layout.le32(src, 20)
  guard length > 0 && length == h.cbytes - 24 else {
    return Err(InvalidSplit(0, 0))
  }
  if length == h.nbytes {
    return Ok(src[24:].to_owned())
  }
  match @codec.decode(src[24:], h.nbytes) {
    Some(data) => Ok(data)
    None => Err(CodecFailure(0, 0))
  }
}
