///|
/// A split is a bare block. Never trust the input to choose the output size.
pub fn decode(src : BytesView, expected : Int32) -> Bytes? {
  let decoded = @lz4.decompress_block(src, max_output=expected) catch {
    _ => return None
  }
  if decoded.length() == expected {
    Some(decoded)
  } else {
    None
  }
}
