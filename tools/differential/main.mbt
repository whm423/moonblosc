///|
/// Each base64 argument contains six test bytes, a reference chunk,
/// then the independent original input. No per-case source generation.
fn main {
  let args = @env.args()
  let limits = @moonblosc.Limits::new()
  for i in 1..<args.length() {
    let packet = @base64.decode(args[i]) catch {
      _ => abort("invalid test input")
    }
    let start = packet[0].to_int() + 256 * packet[1].to_int()
    let count = packet[2].to_int() + 256 * packet[3].to_int()
    let filter : @moonblosc.Filter = match packet[4] {
      0 => None
      1 => Shuffle
      _ => BitShuffle
    }
    let h = @moonblosc.inspect(packet[6:]).unwrap()
    let ref_chunk = packet[6:6 + h.cbytes]
    let original = packet[6 + h.cbytes:]
    let opts = @moonblosc.Options::new(
      typesize=h.typesize,
      filter~,
      block_size=1024,
      split_mode=if packet[5] == 1 { Split } else { NoSplit },
    )
    let decoded = @moonblosc.decompress(ref_chunk, limits).unwrap()
    let range = @moonblosc.get_items(ref_chunk, start, count, limits).unwrap()
    let encoded = @moonblosc.compress(original, opts).unwrap()
    println(
      "\{@base64.encode(decoded)}:\{@base64.encode(range)}:\{@base64.encode(encoded)}",
    )
  }
}
