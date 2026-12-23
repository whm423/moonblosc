///|
/// Caller verifies that four bytes are present. Negative results denote
/// lengths outside the signed range supported by C-Blosc.
pub fn le32(src : BytesView, p : Int32) -> Int32 {
  src[p].to_int() |
  (src[p + 1].to_int() << 8) |
  (src[p + 2].to_int() << 16) |
  (src[p + 3].to_int() << 24)
}
