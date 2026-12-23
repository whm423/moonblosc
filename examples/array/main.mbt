///|
/// Represent consecutive unsigned 32-bit samples in little-endian order.
fn main {
  let raw = Bytes::makei(4096 * 4, i => ((i / 4) >> (8 * (i % 4))).to_byte())
  let opts = @moonblosc.Options::new(typesize=4, block_size=4096)
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  let h = @moonblosc.inspect(chunk).unwrap()
  let restored = @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap()
  guard restored == raw && !h.stored else {
    abort("expected a lossless compressed chunk")
  }
  println("MoonBlosc | 4096 uint32 samples | ByteShuffle + LZ4")
  println("Raw: \{h.nbytes} bytes | Chunk: \{h.cbytes} bytes")
  println("Block size: \{h.blocksize} bytes | Blocks: \{h.nbytes/h.blocksize}")
  println("Byte-for-byte round trip: OK")
}
