"""Fetch sessions of DANDI 001201 (LINK) and convert them into Cortex import bundles.

    uv run link_import.py fetch --count 40 --cache ../../data/cache
    uv run link_import.py extract ../../data/cache --out ../../data/link

A bundle is one folder per session: session.json (metadata, electrodes, trials)
plus three interleaved little-endian int16 files that the Rails importer loads
as recordings: threshold_crossings.i16, spiking_band_power.i16, kinematics.i16.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import urllib.request
from pathlib import Path

import h5py
import numpy as np

DANDISET = "001201"
API = "https://api.dandiarchive.org/api"
BIN_S = 0.02  # every series in LINK is binned at 20 ms
SBP_SCALE = 0.1  # stored int16 units of 0.1 uV
KIN_SCALE = 1e-4  # stored int16 units of 1e-4 flexion units
KIN_SERIES = ["index_position", "index_velocity", "mrs_position", "mrs_velocity"]
TARGET_STYLES = {"CO": "Center-out", "RD": "Random target"}


def text(value) -> str:
    return value.decode() if isinstance(value, bytes) else str(value)


def list_assets() -> list[dict]:
    url = f"{API}/dandisets/{DANDISET}/versions/draft/assets/?page_size=1000&order=path"
    assets = []
    while url:
        with urllib.request.urlopen(url) as res:
            page = json.load(res)
        assets += page["results"]
        url = page["next"]
    return sorted((a for a in assets if a["path"].endswith(".nwb")), key=lambda a: a["path"])


def fetch(args) -> None:
    assets = list_assets()
    n = len(assets)
    picked = [assets[round(i * (n - 1) / (args.count - 1))] for i in range(args.count)] if args.count > 1 else assets[:1]
    args.cache.mkdir(parents=True, exist_ok=True)
    for i, a in enumerate(picked, 1):
        dest = args.cache / Path(a["path"]).name
        if dest.exists() and dest.stat().st_size == a["size"]:
            continue
        print(f"[{i}/{len(picked)}] {dest.name} ({a['size'] / 1e6:.1f} MB)")
        tmp = dest.with_suffix(".part")
        with urllib.request.urlopen(f"{API}/assets/{a['asset_id']}/download/") as res, open(tmp, "wb") as out:
            shutil.copyfileobj(res, out)
        tmp.rename(dest)
        (args.cache / f"{dest.name}.json").write_text(json.dumps({"asset_id": a["asset_id"], "path": a["path"]}))


def to_grid(timestamps: np.ndarray, values: np.ndarray, t0: float, frames: int) -> np.ndarray:
    """Place samples on a uniform 20 ms grid; bins missing from the file stay 0."""
    grid = np.zeros((frames, values.shape[1]), dtype=np.float64)
    idx = np.rint((timestamps - t0) / BIN_S).astype(np.int64)
    grid[idx] = values
    return grid


def as_i16(values: np.ndarray, scale: float) -> bytes:
    return np.clip(np.rint(values / scale), -32768, 32767).astype("<i2").tobytes()


def extract_one(path: Path, out_root: Path) -> Path:
    f = h5py.File(path, "r")
    a = f["analysis"]
    ts = a["ThresholdCrossings/timestamps"][:]
    t0 = float(ts[0])
    frames = int(round((ts[-1] - t0) / BIN_S)) + 1

    tc = to_grid(ts, a["ThresholdCrossings/data"][:], t0, frames)
    sbp = to_grid(a["SpikingBandPower/timestamps"][:], a["SpikingBandPower/data"][:], t0, frames)
    kin = np.hstack([to_grid(a[f"{k}/timestamps"][:], a[f"{k}/data"][:], t0, frames) for k in KIN_SERIES])

    e = f["general/extracellular_ephys/electrodes"]
    imp = e["imp"][:] if "imp" in e else None  # not every session measured impedance
    electrodes = [
        {
            "channel": i,
            "array": text(e["array_name"][i]),
            "row": int(e["row"][i]),
            "col": int(e["col"][i]),
            "bank": text(e["bank"][i]),
            "pin": int(e["pin"][i]),
            "location": text(e["location"][i]),
            "impedance_ohm": None if imp is None or not np.isfinite(imp[i]) else float(imp[i]),
        }
        for i in range(len(e["id"]))
    ]

    t = f["intervals/trials"]
    trials = [
        {
            "number": int(t["trial_number"][i]),
            "run_id": int(t["run_id"][i]),
            "start_s": round(float(t["start_time"][i]) - t0, 4),
            "stop_s": round(float(t["stop_time"][i]) - t0, 4),
            "index_target": round(float(t["index_target_position"][i]), 4),
            "mrs_target": round(float(t["mrs_target_position"][i]), 4),
            "target_style": text(t["target_style"][i]),
            "timeout_ms": int(t["trial_timeout"][i]),
        }
        for i in range(len(t["id"]))
    ]

    s = f["general/subject"]
    date = text(f["session_start_time"][()])[:10]
    style = trials[0]["target_style"] if trials else ""
    meta_file = path.parent / f"{path.name}.json"
    asset = json.loads(meta_file.read_text()) if meta_file.exists() else {}
    session = {
        "source": {
            "dandiset": DANDISET,
            "asset_id": asset.get("asset_id"),
            "path": asset.get("path", path.name),
            "url": f"https://dandiarchive.org/dandiset/{DANDISET}",
            "license": "CC-BY-4.0",
        },
        "subject": {
            "id": text(s["subject_id"][()]),
            "species": text(s["species"][()]),
            "sex": text(s["sex"][()]),
            "date_of_birth": text(s["date_of_birth"][()])[:10],
            "description": text(s["description"][()]),
        },
        "session": {
            "identifier": text(f["identifier"][()]),
            "date": date,
            "description": text(f["session_description"][()]),
            "task": TARGET_STYLES.get(style, style),
            "institution": text(f["general/institution"][()]),
            "lab": text(f["general/lab"][()]),
        },
        "bin_s": BIN_S,
        "frames": frames,
        "recordings": [
            {"kind": "threshold_crossings", "file": "threshold_crossings.i16", "channels": tc.shape[1], "units": "spikes/bin", "scale": 1.0},
            {"kind": "spiking_band_power", "file": "spiking_band_power.i16", "channels": sbp.shape[1], "units": "µV", "scale": SBP_SCALE},
            {"kind": "kinematics", "file": "kinematics.i16", "channels": kin.shape[1], "units": "flexion", "scale": KIN_SCALE,
             "channel_names": ["index position", "index velocity", "MRS position", "MRS velocity"]},
        ],
        "electrodes": electrodes,
        "trials": trials,
    }

    out = out_root / date
    out.mkdir(parents=True, exist_ok=True)
    (out / "threshold_crossings.i16").write_bytes(as_i16(tc, 1.0))
    (out / "spiking_band_power.i16").write_bytes(as_i16(sbp, SBP_SCALE))
    (out / "kinematics.i16").write_bytes(as_i16(kin, KIN_SCALE))
    (out / "session.json").write_text(json.dumps(session, indent=1, ensure_ascii=False), encoding="utf-8")
    return out


def extract(args) -> None:
    files = sorted(args.source.glob("*.nwb")) if args.source.is_dir() else [args.source]
    for i, path in enumerate(files, 1):
        out = extract_one(path, args.out)
        print(f"[{i}/{len(files)}] {path.name} -> {out}")
        if args.delete:
            path.unlink()


def main(argv: list[str]) -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(required=True)
    f = sub.add_parser("fetch", help="download evenly spaced sessions from DANDI")
    f.add_argument("--count", type=int, default=40)
    f.add_argument("--cache", type=Path, required=True)
    f.set_defaults(run=fetch)
    x = sub.add_parser("extract", help="convert NWB files into import bundles")
    x.add_argument("source", type=Path, help="an .nwb file or a folder of them")
    x.add_argument("--out", type=Path, required=True)
    x.add_argument("--delete", action="store_true", help="delete each NWB file after converting it")
    x.set_defaults(run=extract)
    args = p.parse_args(argv)
    args.run(args)


if __name__ == "__main__":
    main(sys.argv[1:])
