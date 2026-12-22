# data/

Downloaded datasets live here and are **never committed** (everything but this file is git-ignored).
`infra/docker-compose.yml` mounts this folder read-only into the backend at `/data`.

| Folder | What | Made by |
|---|---|---|
| `cache/` | Raw NWB files from DANDI (~40 MB each). Safe to delete after extracting. | `tools/link_import fetch` |
| `link/<date>/` | One import bundle per session: `session.json` + three int16 files | `tools/link_import extract` |

## The dataset

**DANDI 001201, "LINK: Long-Term Intracortical Neural Activity and Kinematics"**, Chestek Lab, University of Michigan.
One rhesus macaque (Monkey N) with Utah arrays in the hand area of primary motor cortex, doing a finger
movement task over 3.5 years (2020–2023). License **CC-BY-4.0**: credit the authors when you use it.
https://dandiarchive.org/dandiset/001201

What each session holds, all binned at 20 ms (50 Hz):

| Bundle file | Recording kind | Channels | Stored as |
|---|---|---|---|
| `threshold_crossings.i16` | spike counts per bin (threshold −4.5 × RMS) | 96 | int16 counts |
| `spiking_band_power.i16` | mean 300–1000 Hz power per bin | 96 | int16, 0.1 µV units |
| `kinematics.i16` | index and middle-ring-small finger position and velocity | 4 | int16, 1e-4 units |
| `session.json` | subject, electrode geometry + impedance, 375 trials, provenance | | JSON |

This is *processed* data from an implant, not raw voltage: there is no 30 kHz broadband signal in the archive.
Telemetry and ERP data in the app are still generated demo data; there is no public equivalent.
