///|
/// A column of eight elements becomes eight bit planes. In each plane
/// the lowest bit belongs to the first element. The transpose is its own inverse.
fn transpose(x : UInt64) -> UInt64 {
  let a = (x ^ (x >> 7)) & 0x00aa00aa00aa00aaUL
  let y = x ^ a ^ (a << 7)
  let b = (y ^ (y >> 14)) & 0x0000cccc0000ccccUL
  let z = y ^ b ^ (b << 14)
  let c = (z ^ (z >> 28)) & 0x00000000f0f0f0f0UL
  z ^ c ^ (c << 28)
}

///|
/// Run in place on a block. Blosc 1.x bypasses the entire filter when
/// the number of complete elements is not divisible by eight.
pub fn bits(
  dst : FixedArray[Byte],
  base : Int32,
  size : Int32,
  width : Int32,
  inverse~ : Bool,
) -> Unit {
  let rows = size / width
  if rows == 0 || rows % 8 != 0 {
    return
  }
  let groups = rows / 8
  let src = FixedArray::makei(rows * width, i => dst[base + i])
  for lane in 0..<width {
    for group in 0..<groups {
      let raw = group * 8 * width + lane
      let planes = lane * rows + group
      let mut word = 0UL
      for b in 0..<8 {
        let index = if inverse { planes + b * groups } else { raw + b * width }
        word = word | (src[index].to_uint64() << (8 * b))
      }
      let result = transpose(word)
      for b in 0..<8 {
        let index = if inverse { raw + b * width } else { planes + b * groups }
        dst[base + index] = (result >> (8 * b)).to_byte()
      }
    }
  }
}
