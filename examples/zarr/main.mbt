///|
/// The caller knows the Zarr metadata: C order, shape (32,64), dtype <u4.
fn main {
  let args = @env.args()
  let hex = if args.length() > 1 { args[1] } else { chunk_hex }
  let chunk = @hex.decode(hex) catch { _ => abort("bad chunk hex") }
  let limits = @moonblosc.Limits::new(max_output=8192)
  let raw = @moonblosc.decompress(chunk, limits).unwrap()
  let expected = Bytes::makei(8192, i => ((i / 4) >> (8 * (i % 4))).to_byte())
  guard raw == expected else { abort("Zarr array mismatch") }
  let cell = @moonblosc.get_items(chunk, 17 * 64 + 9, 1, limits).unwrap()
  guard cell == b"\x49\x04\x00\x00" else { abort("wrong cell") }
  if args.length() > 1 {
    let output = @moonblosc.compress(raw, @moonblosc.Options::new(typesize=4)).unwrap()
    println(@hex.encode(output))
  } else {
    println(
      "Zarr v2 | shape=32x64 | <u4 | \{chunk.length()} -> \{raw.length()} bytes",
    )
    println("grid[17,9] = 1097 | 2048 values verified")
  }
}
