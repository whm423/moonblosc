///|
#derive(Eq)
pub(all) enum Filter {
  None
  Shuffle
  BitShuffle
}

///|
#derive(Eq)
pub(all) enum SplitMode {
  NoSplit
  Split
}

///|
pub struct Options {
  split_mode : SplitMode
  typesize : Int32
  filter : Filter
  block_size : Int32
}

///|
/// Target size is rounded down to a whole element.
pub fn Options::new(
  typesize~ : Int32,
  split_mode~ : SplitMode = NoSplit,
  filter~ : Filter = Shuffle,
  block_size~ : Int32 = 65536,
) -> Options {
  { typesize, filter, block_size, split_mode, }
}

///|
pub struct Limits {
  max_output : Int32
  max_block : Int32
  max_blocks : Int32
}

///|
/// Bounds on decoded bytes, scratch block size and index entries.
pub fn Limits::new(
  max_output~ : Int32 = 268435456,
  max_block~ : Int32 = 8388608,
  max_blocks~ : Int32 = 65536,
) -> Limits {
  { max_output, max_block, max_blocks, }
}
