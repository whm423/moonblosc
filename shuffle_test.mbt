///|
test "shuffled complete elements, short tails and width one" {
  for w in [1, 2, 4, 8] {
    let opt = @moonblosc.Options::new(typesize=w, block_size=1024)
    for n in [1023, 1024, 1025, 1039, 2048, 2055] {
      let raw = Bytes::makei(n, i => {
        if i % w == 0 {
          (i / w).to_byte()
        } else {
          0
        }
      })
      let chunk = @moonblosc.compress(raw, opt).unwrap()
      let h = @moonblosc.inspect(chunk).unwrap()
      assert_true(!h.stored && (h.flags & 1) == 1)
      assert_eq(
        @moonblosc.decompress(chunk, @moonblosc.Limits::new()).unwrap(),
        raw,
      )
    }
  }
}
