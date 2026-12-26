///|
/// Metadata for one Blosc buffer. Lengths are measured in bytes.
pub struct Header {
  version : Int32
  versionlz : Int32
  flags : Int32
  typesize : Int32
  nbytes : Int32
  blocksize : Int32
  cbytes : Int32
  stored : Bool
}

///|
/// Unsupported contains the version, codec version and flag byte.
#derive(Eq)
pub(all) enum BloscError {
  InvalidHeader
  Unsupported(Int32, Int32, Int32)
  InvalidOptions
  LimitExceeded
  InvalidIndex(Int32)
  InvalidRange(Int32, Int32)
  InvalidSplit(Int32, Int32)
  CodecFailure(Int32, Int32)
}
