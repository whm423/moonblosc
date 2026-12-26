"""An external Zarr v2 writer and reader for an actual grid, no C-Blosc test shim."""
import argparse
from pathlib import Path
import subprocess
import numpy as np
import numcodecs
import zarr

ROOT = Path(__file__).resolve().parents[2]
DIR = ROOT / "testdata" / "grid.zarr"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--generate", action="store_true")
    generate = parser.parse_args().generate
    raw = np.arange(2048, dtype="<u4").reshape(32, 64)
    store = zarr.storage.MemoryStore()
    grid = zarr.create(shape=raw.shape, chunks=raw.shape, dtype="<u4", store=store,
                       compressor=numcodecs.Blosc(cname="lz4", clevel=5, shuffle=1))
    grid[:] = raw
    if generate:
        DIR.mkdir(exist_ok=True)
        for key in (".zarray", "0.0"):
            (DIR / key).write_bytes(store[key])
        (ROOT / "examples/zarr/chunk.mbt").write_text(
            '///|\n// Generated from testdata/grid.zarr/0.0 by zarr_check.py\n'
            f'let chunk_hex = "{store["0.0"].hex()}"\n', encoding="utf8")
        return
    assert (DIR / "0.0").read_bytes().hex() in (ROOT / "examples/zarr/chunk.mbt").read_text()
    np.testing.assert_array_equal(zarr.open_array(str(DIR), mode="r")[:], raw)
    result = subprocess.check_output(["moon", "run", "examples/zarr", "--",
                                      store["0.0"].hex()], cwd=ROOT, text=True)
    store["0.0"] = bytes.fromhex(result.strip())
    np.testing.assert_array_equal(zarr.open_array(store, mode="r")[:], raw)
    print(f"Zarr {zarr.__version__} / Numcodecs {numcodecs.__version__}: "
          "Python -> MoonBit -> Python, 2048 uint32 values verified")


if __name__ == "__main__":
    main()
