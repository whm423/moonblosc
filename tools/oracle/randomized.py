"""Reproducible cross-language differential test, including partial reads."""
import argparse
import base64
from collections import Counter
import json
import random
import struct
import subprocess
from reference import ROOT, VERSION, encode, get_items
from verify import verify

SEED = 0xB105C
CASES = 1024


def sample(i):
    rng = random.Random(SEED + i)
    width = 1 + (i % 255) if i < 510 else rng.choice([1, 2, 3, 4, 5, 7, 8, 16, 17, 255])
    mode = rng.randrange(3)
    split = rng.choice([False, True])
    n = rng.choice([0, 1, 127, 128, 129, 1023, 1024, 1025, 2048, 2049,
                    width * 8 - 1, rng.randrange(4097)]) if i % 5 == 0 else rng.randrange(256, 4097)
    kind = rng.randrange(5)
    if kind == 0:
        raw = rng.randbytes(n)
    elif kind == 1:
        raw = rng.randbytes(1) * n
    elif kind == 2:
        raw = b"".join(struct.pack("<f", rng.uniform(-1, 1)) for _ in range(n // 4 + 1))[:n]
    elif kind == 3:
        raw = bytes((k // width) & 255 for k in range(n))
    else:
        pattern = rng.randbytes(rng.randrange(1, 65))
        raw = (pattern * (n // len(pattern) + 1))[:n]
    start = rng.randrange(n // width + 1)
    count = rng.randrange(n // width - start + 1)
    # ALWAYS in libblosc forces an invalid layout outside its decoder thresholds.
    force = split and 1 < width <= 16 and min(n, 1024) // width >= 128
    # 1.21.7 clamps capacity to n+16, then rejects an n-entry index when
    # there are no complete elements. Keep the input at official level 0.
    level = 0 if 128 <= n < width else 5
    chunk = encode(raw, width, mode, force, level=level)
    header = struct.pack("<HHBB", start, count, mode, split)
    packet = base64.b64encode(header + chunk + raw).decode()
    return (i, width, mode, split, raw, chunk, start, count, packet)


def compare(label, actual, expected, chunk, base=0):
    if actual == expected:
        return
    at = next((k for k, pair in enumerate(zip(actual, expected)) if pair[0] != pair[1]),
              min(len(actual), len(expected)))
    block = int.from_bytes(chunk[8:12], "little")
    absolute = base + at
    w, flags = chunk[3], chunk[2]
    size = min(block, int.from_bytes(chunk[4:8], "little") - absolute // block * block)
    split = 0
    if not flags & 18 and w <= 16 and size == block and size // w >= 128:
        pos = absolute % block
        if flags & 1 or (flags & 4 and size // w % 8 == 0):
            split = pos % w
        else:
            split = pos // (size // w)
    raise AssertionError(f"{label}: first differing byte={absolute}, block={absolute // block}, "
                         f"split={split}, offset={absolute % block}, header={chunk[:16].hex()}")


def executable():
    lines = subprocess.check_output(["moon", "build", "--target", "native", "--output-json",
                                     "tools/differential"], cwd=ROOT, text=True)
    return next(obj["path"] for obj in map(json.loads, lines.splitlines())
                if obj.get("$message_type") == "artifact" and obj["package"].endswith("/differential"))


def run(only=None):
    if not __debug__:
        raise RuntimeError("assertions required")
    binary = executable()
    stats = Counter()
    widths = set()

    def batch(rows):
        result = subprocess.run([binary] + [r[-1] for r in rows], capture_output=True, text=True)
        lines = result.stdout.splitlines()
        if result.returncode or len(lines) != len(rows):
            if len(rows) > 1:
                for row in rows:
                    batch([row])
                raise AssertionError("batch-only failure at " + str(rows[0][0]))
            raise AssertionError(f"replay --case {rows[0][0]}: {result.stderr[:400]}")
        for row, line in zip(rows, lines):
            i, w, mode, split, raw, chunk, start, count, _ = row
            try:
                decoded, section, encoded = [base64.b64decode(x, validate=True) for x in line.split(":")]
                compare("decode", decoded, raw, chunk)
                expected = raw[start*w:(start+count)*w]
                if count:
                    assert get_items(chunk, start, count) == expected
                    assert get_items(encoded, start, count) == expected
                    stats["nonempty_ranges"] += 1
                compare("range", section, expected, chunk, start*w)
                verify(raw, encoded)
                if 128 <= len(raw) < w:
                    stats["official_level0"] += 1
                widths.add(w)
                stats["cases"] += 1
                for direction, buf in (("read", chunk), ("write", encoded)):
                    flags = buf[2]
                    branch = "stored" if flags & 2 else ("bits" if flags & 4 else
                                                       "shuffle" if flags & 1 else "plain")
                    stats[direction + "_" + branch] += 1
                    if not (flags & 18) and w > 1:
                        stats[direction + "_split"] += 1
            except Exception as exc:
                raise AssertionError(f"C-Blosc {VERSION}, seed={SEED+i}, width={w}, "
                                     f"length={len(raw)}, filter={mode}, split={split}, "
                                     f"range={start}+{count}; replay --case {i}") from exc

    rows, length = [], 0
    for i in (range(CASES) if only is None else [only]):
        row = sample(i)
        if length + len(row[-1]) > 24000:
            batch(rows)
            rows, length = [], 0
        rows.append(row)
        length += len(row[-1]) + 1
    batch(rows)
    if only is None:
        assert stats["cases"] == CASES and len(widths) == 255
        for d in ("read", "write"):
            for branch in ("stored", "plain", "shuffle", "bits", "split"):
                assert stats[d + "_" + branch] > 0
    print(f"Random differential: {stats['cases']} bidirectional pairs, "
          f"{len(widths)} widths, 0 failed, 0 skipped. {dict(stats)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--case", type=int)
    run(parser.parse_args().case)
