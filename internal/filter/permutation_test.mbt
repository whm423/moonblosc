///|
/// Reference permutation by individual bits, independent of the word transpose.
fn planes(input : Bytes, w : Int32) -> Bytes {
  let rows = input.length() / w
  let groups = rows / 8
  let out = input.to_fixedarray()
  for row in 0..<rows {
    for lane in 0..<w {
      let value = input[row * w + lane].to_int()
      for bit in 0..<8 {
        let index = (lane * 8 + bit) * groups + row / 8
        let mask = 1 << (row % 8)
        let old = out[index].to_int()
        out[index] = (if ((value >> bit) & 1) == 0 {
          old & (255 - mask)
        } else {
          old | mask
        }).to_byte()
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn check_planes(input : Bytes, w : Int32, inverse~ : Bool) -> Unit raise {
  let encoded = planes(input, w)
  let src = if inverse { encoded } else { input }
  let want = if inverse { input } else { encoded }
  let arena = Bytes::makei(input.length() + 12, i => {
    if i < 5 || i >= 5 + input.length() {
      0xa5
    } else {
      src[i - 5]
    }
  }).to_fixedarray()
  @filter.bits(arena, 5, input.length(), w, inverse~)
  let got = Bytes::from_array(arena)
  assert_eq(got[5:5 + input.length()].to_owned(), want)
  assert_eq(got[:5].to_owned(), Bytes::make(5, 0xa5))
  assert_eq(got[5 + input.length():].to_owned(), Bytes::make(7, 0xa5))
}

///|
test "every single input bit lands in its specified plane" {
  for pos in 0..<64 {
    let src = Bytes::makei(8, i => {
      if i == pos / 8 {
        (1 << (pos % 8)).to_byte()
      } else {
        0
      }
    })
    let out = src.to_fixedarray()
    @filter.bits(out, 0, 8, 1, inverse=false)
    assert_eq(
      Bytes::from_array(out),
      Bytes::makei(8, i => {
        if i == pos % 8 {
          (1 << (pos / 8)).to_byte()
        } else {
          0
        }
      }),
    )
  }
}

///|
test "decoding one set bit distinguishes lane, group and sample position" {
  for pos in 0..<384 {
    let out = Bytes::makei(48, i => {
      if i == pos / 8 {
        (1 << (pos % 8)).to_byte()
      } else {
        0
      }
    }).to_fixedarray()
    @filter.bits(out, 0, 48, 3, inverse=true)
    let row = pos / 8 % 2 * 8 + pos % 8
    let lane = pos / 128
    let bit = pos / 16 % 8
    assert_eq(
      Bytes::from_array(out),
      Bytes::makei(48, i => {
        if i == row * 3 + lane {
          (1 << bit).to_byte()
        } else {
          0
        }
      }),
    )
  }
}

///|
test "the second group follows the first within each plane" {
  let src = b"\x00\x01\x02\x03\x04\x05\x06\x07\x80\x80\x80\x80\x80\x80\x80\x80".to_fixedarray()
  @filter.bits(src, 0, 16, 1, inverse=false)
  assert_eq(
    Bytes::from_array(src),
    b"\xaa\x00\xcc\x00\xf0\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff",
  )
}

///|
test "forward transpose of packed RGB samples agrees with bit-by-bit packing" {
  check_planes(
    Bytes::makei(3 * 24 + 2, i => (i * 137 + 23).to_byte()),
    3,
    inverse=false,
  )
}

///|
test "inverse transpose restores independent odd-stride planes and partial bytes" {
  check_planes(
    Bytes::makei(5 * 40 + 4, i => ((i * 157) ^ (i >> 2)).to_byte()),
    5,
    inverse=true,
  )
}

///|
test "all legal lane strides preserve the final plane and nonzero view base" {
  for w in 1..<=255 {
    let src = Bytes::makei(8 * w + w - 1, i => (i * 73 + i / w).to_byte())
    check_planes(src, w, inverse=false)
    check_planes(src, w, inverse=true)
  }
}

///|
test "bit filtering is skipped for the entire block on incomplete groups" {
  for rows in [0, 1, 7, 9, 15, 17, 127, 129] {
    let raw = Bytes::makei(7 * rows + 6, i => (i * 43 + 7).to_byte())
    for inverse in [false, true] {
      let dst = raw.to_fixedarray()
      @filter.bits(dst, 0, raw.length(), 7, inverse~)
      assert_eq(Bytes::from_array(dst), raw)
    }
  }
}

///|
test "an empty filter region at the end leaves the backing array alone" {
  let arena = b"guard".to_fixedarray()
  @filter.bits(arena, 5, 0, 255, inverse=false)
  @filter.bits(arena, 5, 0, 255, inverse=true)
  @filter.restore(arena, 5, 0, 255)
  assert_eq(Bytes::from_array(arena), b"guard")
  assert_eq(@filter.shuffle(b"", 255), b"")
}

///|
test "transpose restarts at each adjacent block boundary" {
  let input = Bytes::makei(48, i => (i * 79).to_byte())
  let dst = input.to_fixedarray()
  @filter.bits(dst, 0, 16, 2, inverse=false)
  @filter.bits(dst, 16, 32, 2, inverse=false)
  let out = Bytes::from_array(dst)
  assert_eq(out[:16].to_owned(), planes(input[:16].to_owned(), 2))
  assert_eq(out[16:].to_owned(), planes(input[16:].to_owned(), 2))
}

///|
test "byte shuffle reads a subview as packed triples" {
  let raw = b"<rG1sH2tI3xy>"
  assert_eq(@filter.shuffle(raw[1:12], 3), b"rstGHI123xy")
}

///|
test "byte restoration cannot consume an adjacent partial record" {
  let dst = b"HEADacebdf!TAIL".to_fixedarray()
  @filter.restore(dst, 4, 7, 2)
  assert_eq(Bytes::from_array(dst), b"HEADabcdef!TAIL")
}

///|
test "byte shuffle transposes a full 255-lane pair with a 254-byte suffix" {
  let raw = Bytes::makei(764, i => {
    if i < 255 {
      i.to_byte()
    } else if i < 510 {
      (509 - i).to_byte()
    } else {
      0x5a
    }
  })
  let encoded = Bytes::makei(764, i => {
    if i >= 510 {
      0x5a
    } else if i % 2 == 0 {
      (i / 2).to_byte()
    } else {
      (254 - i / 2).to_byte()
    }
  })
  assert_eq(@filter.shuffle(raw, 255), encoded)
  let dst = encoded.to_fixedarray()
  @filter.restore(dst, 0, 764, 255)
  assert_eq(Bytes::from_array(dst), raw)
}

///|
test "byte restoration without any complete element is an identity" {
  let dst = b"abcdef".to_fixedarray()
  @filter.restore(dst, 1, 4, 5)
  assert_eq(Bytes::from_array(dst), b"abcdef")
}
