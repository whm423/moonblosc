"""Live, two-way interoperability check. Requires Python 3.10+ and BLOSC_LIB."""
import subprocess
from fixtures import tests
from reference import ROOT, VERSION, lib
from verify import reverse
from randomized import run
from threaded import layouts, vectors


def main():
    if not __debug__:
        raise RuntimeError("Run without Python optimization, assertions are required")
    print(f"C-Blosc {VERSION}, {lib.blosc_list_compressors().decode()}, "
          "threads=1, level=5, requested block=1024", flush=True)
    path = ROOT / "live_test.mbt"
    parallel = list(layouts())
    print("Official layouts (codec, threads, reordered):",
          [(s["codec"], s["threads"], s["reordered"]) for s in parallel])
    source = tests("live") + "\n".join(vectors("live", parallel)) + "\n"
    count = source.count('test "live ')
    assert count >= 57, f"missing official input cases: {count}"
    # Never replace a user file. Remove only the temporary test we created.
    with path.open("x", encoding="utf8") as out:
        out.write(source)
    try:
        result = subprocess.run(["moon", "test", "--deny-warn", "--filter", "live *"],
                                cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True)
        print(result.stdout, end="")
        result.check_returncode()
        if f"passed: {count}," not in result.stdout:
            raise RuntimeError(f"Expected {count} live C-Blosc input cases")
    finally:
        if path.read_text(encoding="utf8") == source:
            path.unlink()
    print(f"C-Blosc -> MoonBlosc: {count} passed")
    reverse()
    run()


if __name__ == "__main__":
    main()
