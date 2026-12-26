///|
fn emit(raw : Bytes, opts : @moonblosc.Options) -> Unit {
  let chunk = @moonblosc.compress(raw, opts).unwrap()
  println("\{@hex.encode(raw)}:\{@hex.encode(chunk)}")
}

///|
fn main {
  for w in [1, 2, 3, 4, 8, 17] {
    for rows in [256, 257] {
      emit(
        Bytes::makei(w * rows + w - 1, i => (i / 64).to_byte()),
        @moonblosc.Options::new(typesize=w, filter=BitShuffle),
      )
    }
  }
  for w in [3, 4, 16, 17] {
    for filter in [@moonblosc.Filter::None, Shuffle, BitShuffle] {
      emit(
        Bytes::makei(w * 512 + 1, i => (i / 128).to_byte()),
        @moonblosc.Options::new(
          typesize=w,
          filter~,
          split_mode=Split,
          block_size=w * 256,
        ),
      )
    }
  }
  let plain = @moonblosc.Options::new(typesize=4, filter=None, block_size=1024)
  for n in [128, 129, 1023, 1024, 1025, 2048, 2051] {
    emit(Bytes::make(n, 9), plain)
  }
  for n in [1024, 2048] {
    emit(
      Bytes::makei(n, i => {
        let x = i.reinterpret_as_uint() * 2654435761U
        if i < 1024 {
          (((x ^ (x >> 16)) * 2246822519U) >> 24).to_byte()
        } else {
          0
        }
      }),
      plain,
    )
  }
  for w in [1, 2, 4, 8] {
    for n in [1023, 1024, 1025, 1039, 2048, 2055] {
      let raw = Bytes::makei(n, i => {
        if i % w == 0 {
          (i / w).to_byte()
        } else {
          0
        }
      })
      emit(raw, @moonblosc.Options::new(typesize=w, block_size=1024))
    }
  }
  for w in [3, 5, 7, 16, 17, 255] {
    emit(
      Bytes::make(32 * w + 1, 42),
      @moonblosc.Options::new(typesize=w, filter=None),
    )
  }
  let opts = @moonblosc.Options::new(typesize=4)
  for n in [0, 1, 7, 127] {
    emit(Bytes::makei(n, i => i.to_byte()), opts)
  }
}
