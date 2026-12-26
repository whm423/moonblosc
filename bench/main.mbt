///|
/// The float sequences advance the low mantissa bits of 1.0.
fn dataset(kind : String, n : Int32) -> Bytes {
  let mut state = 423U
  Bytes::makei(n, i => {
    let lane = i % 4
    let word = match kind {
      "constant" => 0U
      "noise" => {
        if lane == 0 {
          state = state ^ (state << 13)
          state = state ^ (state >> 17)
          state = state ^ (state << 5)
        }
        state
      }
      "f32" => 0x3f800000U + (i / 4).reinterpret_as_uint()
      "f64" =>
        if i % 8 < 4 {
          (i / 8).reinterpret_as_uint()
        } else {
          0x3ff00000U
        }
      _ => (i / 4).reinterpret_as_uint()
    }
    (word >> (lane * 8)).to_byte()
  })
}

///|
fn sample(op : () -> Bytes, repeats : Int32) -> Unit {
  let mut checksum = 0
  let timer = @clock.monotonic_clock_start()
  for i in 0..<repeats {
    let data = op()
    checksum += data[i % data.length()].to_int()
  }
  let us = @clock.monotonic_clock_end(timer) / repeats.to_double()
  println("\{us} \{checksum}")
}

///|
fn main {
  let args = @env.args()
  guard args.length() == 3 else { abort("supply dataset and filter") }
  let name = args[1]
  let filter : @moonblosc.Filter = match args[2] {
    "none" => None
    "bits" => BitShuffle
    "shuffle" => Shuffle
    _ => abort("unknown filter")
  }
  let width = if name == "f64" { 8 } else { 4 }
  let raw = dataset(name, 2097152)
  let options = @moonblosc.Options::new(
    typesize=width,
    filter~,
    block_size=65536,
  )
  let limits = @moonblosc.Limits::new()
  let encode = () => @moonblosc.compress(raw, options).unwrap()
  let chunk = encode()
  let decode = () => @moonblosc.decompress(chunk, limits).unwrap()
  let part = () => {
    @moonblosc.get_items(chunk, 8192 / width, 4096 / width, limits).unwrap()
  }
  guard raw == decode() && part() == raw[8192:12288].to_owned() else {
    abort("wrong bytes")
  }
  let mut hash = 2166136261U
  for b in raw {
    hash = (hash ^ b.to_int().reinterpret_as_uint()) * 16777619U
  }
  println("\{hash} \{chunk.length()}")
  for _ in 0..<5 {
    sample(encode, 3)
    sample(decode, 3)
    sample(part, 40)
  }
}
