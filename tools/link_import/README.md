# link_import

Turns sessions of [DANDI 001201 (LINK)](https://dandiarchive.org/dandiset/001201) into bundles the Rails
importer (`bin/rails link:import`, `backend/app/services/datasets/link_importer.rb`) can load.

```bash
uv run link_import.py fetch --count 40 --cache ../../data/cache       # evenly spaced across all 312 sessions
uv run link_import.py extract ../../data/cache --out ../../data/link --delete
```

Why Python: NWB files are HDF5, and `h5py` is the standard reader. Ruby has no maintained equivalent,
so the boundary is a simple file format (JSON + little-endian int16) that both sides understand.
Samples are placed on a uniform 20 ms grid by timestamp, so a dropped bin becomes a zero instead of
shifting every later sample.
