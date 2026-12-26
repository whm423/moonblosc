"""Compare two release workers. No timing thresholds are used as correctness gates."""
import argparse
import csv
import ctypes as c
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SETS = [("constant", "none"), ("u32", "none"), ("u32", "shuffle"), ("u32", "bits"),
        ("f32", "shuffle"), ("f64", "bits"), ("noise", "none")]


def execute(binary, kind, mode):
    cmd = [str(binary), kind, mode]
    peak = None
    if os.name == "nt":
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True) as p:
            output = p.communicate()[0]
            if p.returncode:
                raise RuntimeError((cmd, p.returncode))
            class Memory(c.Structure):
                _fields_ = [("size", c.c_ulong), ("faults", c.c_ulong),
                            ("peak", c.c_size_t), ("rest", c.c_size_t * 7)]
            mem = Memory()
            mem.size = c.sizeof(mem)
            if c.windll.psapi.GetProcessMemoryInfo(c.c_void_p(int(p._handle)), c.byref(mem), mem.size):
                peak = mem.peak / 1048576
    elif Path("/usr/bin/time").exists() and os.uname().sysname == "Linux":
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "rss"
            output = subprocess.check_output(["/usr/bin/time", "-o", path, "-f", "%M", *cmd], text=True)
            peak = int(path.read_text().strip()) / 1024
    else:
        output = subprocess.check_output(cmd, text=True)
    header, *samples = output.strip().splitlines()
    digest, size = map(int, header.split())
    times = [float(line.split()[0]) for line in samples]
    assert len(times) == 15 and min(times) > 0 and size > 0
    return digest, size, times, peak


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("reference", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    artifacts = subprocess.check_output(["moon", "build", "bench", "--release", "--target",
                                         "native", "--output-json"], cwd=ROOT, text=True)
    moon = next(a["path"] for a in map(json.loads, artifacts.splitlines())
                if a.get("$message_type") == "artifact" and a["package"].endswith("/bench"))
    rows = [["input", "filter", "worker", "fnv32", "bytes", "trial",
             "encode_us", "decode_us", "range_us", "peak_MiB"]]
    print("input filter worker bytes ratio encode_MiB/s decode_MiB/s range_us peak_MiB")
    for kind, mode in SETS:
        hashes = set()
        for worker, path in [("Moon", moon), ("C", args.reference.resolve())]:
            digest, size, times, peak = execute(path, kind, mode)
            hashes.add(digest)
            for i in range(5):
                rows.append([kind, mode, worker, digest, size, i+1, *times[3*i:3*i+3], peak])
            enc, dec, part = [statistics.median(times[k::3]) for k in range(3)]
            print(kind, mode, worker, size, f"{2097152/size:.2f} {2e6/enc:.1f} {2e6/dec:.1f} {part:.2f}",
                  "n/a" if not peak else f"{peak:.1f}", flush=True)
        if len(hashes) != 1:
            raise RuntimeError("input mismatch")
    if args.output:
        with args.output.open("w", newline="", encoding="utf8") as out:
            csv.writer(out, lineterminator="\n").writerows(rows)


if __name__ == "__main__":
    main()
