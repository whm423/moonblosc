///|
fn emit(raw : Bytes, opts : @moonblosc.Options) -> Unit {
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  println("\{@hex.encode(raw)}:\{@hex.encode(chunk)}")
}

///|
fn main {
  let opts = @moonblosc.Options::new(typesize=4)
  for n in [0, 1, 7, 127] {
    emit(Bytes::makei(n, i => i.to_byte()), opts)
  }
}
