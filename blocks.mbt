///|
/// Keep one output arena bounded by the cost of a stored chunk.
/// Return zero as soon as the candidate cannot beat that cost.
fn encode_blocks(
  src : BytesView,
  dst : FixedArray[Byte],
  size : Int32,
  options : Options,
) -> Int32 {
  let n = src.length()
  let count = 1 + (n - 1) / size
  if count > n / 8 {
    return 0
  }
  let mut cursor = 16 + 4 * count
  for i in 0..<count {
    let start = i * size
    let end = if n - start < size { n } else { start + size }
    let width = options.typesize
    let input = src[start:end]
    let block : BytesView = match options.filter {
      BitShuffle => {
        let temp = input.to_fixedarray()
        @filter.bits(temp, 0, input.length(), width, inverse=false)
        Bytes::from_array(temp)[:]
      }
      Shuffle if width > 1 => @filter.shuffle(input, width)[:]
      _ => input
    }
    let packed = @codec.encode(block)
    let payload : BytesView = if packed.length() < block.length() {
      packed[:]
    } else {
      block
    }
    if dst.length() - cursor <= 4 ||
      payload.length() >= dst.length() - cursor - 4 {
      return 0
    }
    @layout.put32(dst, 16 + 4 * i, cursor)
    @layout.put32(dst, cursor, payload.length())
    dst.blit_from_bytesview(cursor + 4, payload)
    cursor += 4 + payload.length()
  }
  cursor
}
