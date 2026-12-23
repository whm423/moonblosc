///|
fn header(
  dst : FixedArray[Byte],
  opt : Options,
  n : Int32,
  size : Int32,
  length : Int32,
  stored : Bool,
) -> Unit {
  dst[0] = 2
  dst[1] = 1
  // LZ4, never split. A stored chunk can retain its filter flag.
  dst[2] = (0x30 |
  (if opt.filter == Shuffle { 1 } else { 0 }) |
  (if stored { 2 } else { 0 })).to_byte()
  dst[3] = opt.typesize.to_byte()
  @layout.put32(dst, 4, n)
  @layout.put32(dst, 8, size)
  @layout.put32(dst, 12, length)
}

///|
/// Produce a single independently decodable chunk.
pub fn compress(
  src : BytesView,
  options : Options,
) -> Result[Bytes, BloscError] {
  let w = options.typesize
  let n = src.length()
  guard (w == 1 || w == 2 || w == 4 || w == 8) &&
    options.block_size >= w &&
    options.block_size <= 715827542 else {
    return Err(InvalidOptions)
  }
  guard n <= 2147483631 else { return Err(LimitExceeded) }
  let size = if n == 0 {
    1
  } else if n < options.block_size / w * w {
    n
  } else {
    options.block_size / w * w
  }
  let dst : FixedArray[Byte] = FixedArray::make(n + 16, 0)
  if n >= 128 {
    let used = encode_blocks(
      src,
      dst,
      size,
      if options.filter == Shuffle {
        w
      } else {
        1
      },
    )
    if used > 0 {
      header(dst, options, n, size, used, false)
      return Ok(Bytes::from_array(dst[:used]))
    }
  }
  header(dst, options, n, size, n + 16, true)
  dst.blit_from_bytesview(16, src)
  Ok(Bytes::from_array(dst))
}
