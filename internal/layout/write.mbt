///|
/// Write a little-endian field into a pre-sized header or index.
pub fn put32(dst : FixedArray[Byte], offset : Int32, value : Int32) -> Unit {
  for i in 0..<4 {
    dst[offset + i] = (value >> (8 * i)).to_byte()
  }
}
