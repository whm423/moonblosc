///|
/// LZ4 block only, without a frame header or size prefix.
pub fn encode(src : BytesView) -> Bytes {
  @lz4.compress_block(src)
}
