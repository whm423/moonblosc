///|
/// Read six little-endian uint16 values across a 1 KiB block boundary.
fn main {
  let raw = Bytes::makei(4096, i => ((i / 2) >> (8 * (i % 2))).to_byte())
  let options = @moonblosc.Options::new(
    typesize=2,
    block_size=1024,
    filter=BitShuffle,
    split_mode=Split,
  )
  let chunk = @moonblosc.compress(raw, options).unwrap()
  let limits = @moonblosc.Limits::new()
  let second = @moonblosc.read_block(chunk, 1, limits).unwrap()
  let slice = @moonblosc.get_items(chunk, 509, 6, limits).unwrap()
  guard second == raw[1024:2048].to_owned() &&
    slice == raw[1018:1030].to_owned() else {
    abort("range mismatch")
  }
  let values = Array::makei(6, i => {
    slice[2 * i].to_int() + 256 * slice[2 * i + 1].to_int()
  })
  println("Logical block 1: \{second.length()} bytes")
  println(
    "Elements [509,515): [\{values[0]}, \{values[1]}, \{values[2]}, \{values[3]}, \{values[4]}, \{values[5]}]",
  )
}
