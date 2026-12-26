///|
/// Validate all offsets and split sizes, without decoding any payload.
fn validate(src : BytesView, limits : Limits) -> Result[Header, BloscError] {
  let h = match inspect(src) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  guard src.length() == h.cbytes else { return Err(InvalidHeader) }
  let count = block_count(h)
  guard h.nbytes <= limits.max_output &&
    h.blocksize <= limits.max_block &&
    count <= limits.max_blocks else {
    return Err(LimitExceeded)
  }
  if h.stored {
    return Ok(h)
  }
  // Stored chunks above bypass all filtering.
  guard count > 0 && count <= (h.cbytes - 16) / 4 else {
    return Err(InvalidIndex(0))
  }
  // The index is in logical order. Sort pairs to find physical boundaries
  // without assuming that producers wrote their blocks sequentially.
  let order = Array::makei(count, i => (@layout.le32(src, 16 + 4 * i), i))
  order.sort_by_key(pair => pair.0)
  guard order[0].0 == 16 + 4 * count else {
    return Err(InvalidIndex(order[0].1))
  }
  // Validate the entire layout before reserving the decoded output.
  for k in 0..<count {
    let (start, i) = order[k]
    let end = if k + 1 == count { h.cbytes } else { order[k + 1].0 }
    guard start < end && end <= h.cbytes else { return Err(InvalidIndex(i)) }
    let size = logical_size(h, i)
    let parts = split_count(h, size)
    guard size % parts == 0 else { return Err(InvalidSplit(i, 0)) }
    let mut pos = start
    for j in 0..<parts {
      guard end - pos >= 4 else { return Err(InvalidSplit(i, j)) }
      let length = @layout.le32(src, pos)
      pos += 4
      guard length > 0 && length <= end - pos && length <= size / parts else {
        return Err(InvalidSplit(i, j))
      }
      pos += length
    }
    guard pos == end else { return Err(InvalidIndex(i)) }
  }
  Ok(h)
}

///|
/// Called only after full structural validation. The physical start of
/// a logical block comes from its original (unsorted) index entry.
fn decode_into(
  src : BytesView,
  h : Header,
  i : Int32,
  dst : FixedArray[Byte],
  base : Int32,
) -> Result[Unit, BloscError] {
  let start = @layout.le32(src, 16 + 4 * i)
  let size = logical_size(h, i)
  let parts = split_count(h, size)
  let expected = size / parts
  let mut pos = start
  for j in 0..<parts {
    let length = @layout.le32(src, pos)
    pos += 4
    let payload = src[pos:pos + length]
    let offset = base + j * expected
    if length == expected {
      dst.blit_from_bytesview(offset, payload)
    } else {
      guard @codec.decode(payload, expected) is Some(bytes) else {
        return Err(CodecFailure(i, j))
      }
      dst.blit_from_bytesview(offset, bytes)
    }
    pos += length
  }
  if (h.flags & 4) != 0 {
    @filter.bits(dst, base, size, h.typesize, inverse=true)
  } else if (h.flags & 1) != 0 && h.typesize > 1 {
    @filter.restore(dst, base, size, h.typesize)
  }

  Ok(())
}

///|
/// Decode exactly one complete chunk.
pub fn decompress(
  src : BytesView,
  limits : Limits,
) -> Result[Bytes, BloscError] {
  let h = match validate(src, limits) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if h.stored {
    return Ok(src[16:].to_owned())
  }
  let dst : FixedArray[Byte] = FixedArray::make(h.nbytes, 0)
  for i in 0..<block_count(h) {
    if decode_into(src, h, i, dst, i * h.blocksize) is Err(e) {
      return Err(e)
    }
  }
  Ok(Bytes::from_array(dst))
}

///|
fn block_count(h : Header) -> Int32 {
  if h.nbytes == 0 {
    0
  } else {
    1 + (h.nbytes - 1) / h.blocksize
  }
}

///|
fn logical_size(h : Header, i : Int32) -> Int32 {
  let remaining = h.nbytes - i * h.blocksize
  if remaining < h.blocksize {
    remaining
  } else {
    h.blocksize
  }
}

///|
/// Compatibility rule from blosc_d: a short last block is one stream.
fn split_count(h : Header, size : Int32) -> Int32 {
  if (h.flags & 16) == 0 && size == h.blocksize && eligible(h.typesize, size) {
    h.typesize
  } else {
    1
  }
}
