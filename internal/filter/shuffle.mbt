///|
/// Transpose complete elements into byte lanes. Partial elements stay put.
pub fn shuffle(src : BytesView, width : Int32) -> Bytes {
  let rows = src.length() / width
  let complete = rows * width
  Bytes::makei(src.length(), i => {
    if i < complete {
      src[i % rows * width + i / rows]
    } else {
      src[i]
    }
  })
}

///|
/// Restore one block after all its splits have been assembled.
pub fn restore(
  dst : FixedArray[Byte],
  base : Int32,
  size : Int32,
  width : Int32,
) -> Unit {
  let rows = size / width
  let scratch = FixedArray::makei(rows * width, i => dst[base + i])
  for lane in 0..<width {
    for row in 0..<rows {
      dst[base + row * width + lane] = scratch[lane * rows + row]
    }
  }
}
