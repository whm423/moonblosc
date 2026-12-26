///|
/// Inspect a 16-byte header without touching the payload. An accepted
/// header does not guarantee that its declared bytes are available.
pub fn inspect(src : BytesView) -> Result[Header, BloscError] {
  guard src.length() >= 16 else { return Err(InvalidHeader) }
  let version = src[0].to_int()
  let versionlz = src[1].to_int()
  let flags = src[2].to_int()
  let typesize = src[3].to_int()
  let stored = (flags & 2) != 0
  guard version == 2 &&
    versionlz == 1 &&
    flags >> 5 == 1 &&
    (flags & 8) == 0 &&
    (flags & 5) != 5 &&
    typesize > 0 else {
    return Err(Unsupported(version, versionlz, flags))
  }
  let nbytes = @layout.le32(src, 4)
  let blocksize = @layout.le32(src, 8)
  let cbytes = @layout.le32(src, 12)
  guard nbytes >= 0 &&
    nbytes <= 2147483631 &&
    cbytes >= 16 &&
    blocksize > 0 &&
    blocksize <= 715827542 &&
    (if nbytes == 0 { stored && blocksize == 1 } else { blocksize <= nbytes }) else {
    return Err(InvalidHeader)
  }
  guard !stored || cbytes - 16 == nbytes else { return Err(InvalidHeader) }
  Ok({ version, versionlz, flags, typesize, nbytes, blocksize, cbytes, stored, })
}
