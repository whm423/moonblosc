"""Verify the local package in isolation, including a second MoonBit module."""
from pathlib import Path
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]


def moon(directory, *args):
    subprocess.run(["moon", *args], cwd=directory, check=True)


def check(work):
    archive = ROOT / "_build/publish/whm423-moonblosc-0.1.0.zip"
    moon(ROOT, "package")
    library = work / "moonblosc"
    with zipfile.ZipFile(archive) as bundle:
        files = {name.replace("\\", "/") for name in bundle.namelist()}
        assert {"moon.mod", "README.mbt.md", "LICENSE", "LICENSE-bitshuffle",
                "LICENSE-lz4", "THIRD_PARTY.md", "examples/zarr/chunk.mbt"} <= files
        assert not any(f.startswith(("tools/", "testdata/", "bench/")) for f in files)
        bundle.extractall(library)
    moon(library, "test", "--deny-warn")
    moon(library, "test", "README.mbt.md", "--deny-warn")
    for example in ("array", "range", "zarr"):
        moon(library, "run", "--deny-warn", "examples/" + example)
    consumer = work / "consumer"
    consumer.mkdir()
    (consumer / "moon.mod").write_text(
        'name = "smoke/consumer"\nversion = "0.1.0"\nimport { "whm423/moonblosc@0.1.0" }\n',
        encoding="utf8")
    (consumer / "moon.pkg").write_text(
        'import { "whm423/moonblosc" } for "test"\nsupported_targets = "js + native + wasm + wasm-gc"\n',
        encoding="utf8")
    (consumer / "client_test.mbt").write_text("""///|
test "independent consumer" {
  let input = Bytes::make(2048, 3)
  let opts = @moonblosc.Options::new(typesize=4, filter=BitShuffle, split_mode=Split)
  let b = @moonblosc.compress(input, opts).unwrap()
  let selected = @moonblosc.get_items(b, 4, 7, @moonblosc.Limits::new()).unwrap()
  assert_eq(selected, Bytes::make(28, 3))
}
""", encoding="utf8")
    moon(work, "work", "init", "moonblosc", "consumer")
    moon(consumer, "test", ".", "--target", "wasm-gc", "--deny-warn")
    print(f"Local archive: {len(files)} files. Independent consumer passed.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        check(Path(tmp))
