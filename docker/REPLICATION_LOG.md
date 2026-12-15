---
venue: ICRA
year: 2022
repo: ziweiWWANG__EFR
url: https://github.com/ziweiWWANG/EFR
commit: a0e0189
paper: A Linear Comb Filter for Event Flicker Removal
languages: C++, Python
ros: none
upstream_docker: none
replication_files: Dockerfile, .dockerignore, docker/run_demo.sh, docker/fetch_data.sh, docker/evaluate.py
base_image: ubuntu:22.04
gpu_required: "no"
data: downloaded authors' event flicker sequence 02 (events_raw.txt 400 MB + bias.txt 1.2 MB) from their public Google Drive folder; also sequence 01 (443 MB)
demo: runs the comb filter on 0-2.5 s of the authors' flicker recording, sorts the output with sort_zip_event.py, and measures flicker-band (100-400 Hz) power and an SNR proxy (non-flicker/flicker events) raw vs filtered
run_command: docker build --progress=plain -t osrr/ziweiwwang__efr:demo . && docker run --rm --name osrr_efr --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void -v <data>:/data osrr/ziweiwwang__efr:demo
result: partial
result_detail: "seq 02 (0-2.5 s, 19.96 M raw -> 3.12 M filtered events, 19 s on 3 CPUs): flicker-band power -32.3 dB, flicker-block event share 77.7% -> 41.1%, SNR proxy 0.29 -> 1.43 ((b-a)/a 3.99); seq 01: -37.4 dB, 0.37 -> 4.16 (10.1); paper Table 1 raw SNR 0.17-0.24, (b-a)/a 2.29-7.67, avg 4.63 (hand-labelled SNR, not released, so proxy only)"
fixes: comb_filter.h uses std::ofstream/std::queue without including <fstream>/<queue> (breaks with OpenCV 4.5 / GCC 11), force-included via CMAKE_CXX_FLAGS instead of editing sources; binary and sort script use hard-coded ../configs and ../data paths, so run_demo.sh builds a scratch configs/data/build tree; dataset downloaded with gdown (no login)
image_size: 1.36 GB
build_minutes: 5
work_minutes: 45
date: "2026-12-15"
---

## Summary

EFR is a small C++ program (per-pixel asynchronous linear comb filter, two comb stages with delays
1/50 s and 1/500 s, rho1 = 0.6, plus an integrate-and-fire output sampler) and a Python sorting script.
It builds in an Ubuntu 22.04 container after force-including two missing standard headers, and runs CPU-only
on the authors' own flicker recordings (public Google Drive, ~400 MB per sequence). On sequence 02 (the
repository's default config) the filter processes 20 M events from 2.5 s of data in 19 s on 3 CPUs and
removes the mains flicker: 32 dB less power in the 100/200/300/400 Hz bands in flickering regions, and the
event count drops to 15.6 % of the input. A label-free SNR proxy, analogous to the paper's Table 1
(events outside / inside flicker regions), improves from 0.29 to 1.43 (seq 02) and from 0.37 to 4.16 (seq 01),
in the range the paper reports (raw 0.17-0.24, relative improvement 2.3-7.7, average 4.63).

## Repository

- `main.cpp`, `comb_filter.{h,cpp}`: filter; `configs/EFR_config.yaml`: parameters (default data_id 02, 0-2.5 s,
  base frequency 50 Hz, rho1 0.6, delta_t 10 ms, sampler threshold 0.7, pre-calibrated bias).
- `sort_zip_event.py`: sorts filtered events globally by time and zips them for E2VID.
- No tests, no Docker files, no ROS. The paper's qualitative evaluation uses E2VID reconstructions (external
  network, not in the repo) and a 1 kHz high-pass reconstruction PSD; the quantitative Table 1 uses a manual
  foreground/flicker separation that is not released.

## Steps

1. Read README/sources/config. Listed the Drive folder with `gdown` (`--no-cookies`, no account): five sequences
   01-05, each `events_raw.txt` (~400 MB text, first line `640 480`, then `t x y p`), `bias.txt`,
   `events_raw_no_bias.txt`. Paper details checked from the arXiv version (2205.08090).
2. Wrote `Dockerfile` (ubuntu:22.04, libopencv-dev, libyaml-cpp-dev, python3-pandas/yaml/numpy, gdown 5.2.0,
   `cmake --build -j3`, non-root user `efr`, CMD `docker/run_demo.sh`) and `.dockerignore`.
3. First build failed:
   `comb_filter.h:48:31: error: field 'events_output_txt_' has incomplete type 'std::ofstream'`
   (the header relies on OpenCV 3-era transitive includes). Fixed without touching sources:
   `-DCMAKE_CXX_FLAGS="-include fstream -include queue"`. Build then took 13 s (5 min incl. apt).
4. The binary reads `../configs/EFR_config.yaml` and `../data/<id>/` relative to the cwd and writes its output
   next to the input. `docker/run_demo.sh` therefore builds a scratch tree in `$EFR_OUTPUT_DIR` (default
   `mktemp -d`): a config copy with data_id / time window / bias mode substituted, a symlink to the raw events,
   a copy of bias.txt, and runs the binary from `build/`, then `sort_zip_event.py`, then `docker/evaluate.py`.
   The data volume can be read-only.
5. `docker/evaluate.py` (my own metric, since the paper's SNR labels are not available): bins events into 4x4-px
   blocks x 1 ms (1 kHz polarity signal), Hann-windowed FFT over 0.5-2.5 s (skipping convergence, paper:
   ~0.1 s); a block is "flicker" if >50 % of its raw spectral power is within +-3 Hz of 100/200/300/400 Hz.
   Reports band power raw vs filtered, event counts and SNR proxy; PASS if band power drops >10 dB and the SNR
   proxy improves.
6. Ran seq 02 with pre-downloaded data (38 s total), then seq 01 with an empty writable volume to test the
   in-container download (214 s incl. 443 MB download). All runs with `--cpus=3` and
   `-e NVIDIA_VISIBLE_DEVICES=void`; build with `-j3`. pyflakes, bandit and shellcheck clean.

## Result

Sequence 02 (default config):
```
[demo] data_id=02 window=0-2.5s data=/data output=/out/run02
[demo] comb filter wall time: 19.1 s
Sorted events saved to../data/02/events_filter_sort.txt
Zipped events saved to ../data/02/events_filter_sort.zip
[eval] raw events in window: 19962990, filtered events: 3121555 (ratio 0.156)
[eval] filtered output sorted: True
[eval] analysis window 0.50-2.50 s, 160x120 blocks of 4x4 px
[eval] flicker blocks (raw band power > 50%): 1180 / 19200
[eval] flicker-band power in flicker blocks: raw 4.859e+10, filtered 2.872e+07, attenuation 32.3 dB
[eval] band share of spectral power in flicker blocks: raw 0.885, filtered 0.004
[eval] events in flicker blocks: raw 12593873 (77.7%), filtered 1131006 (41.1%)
[eval] SNR proxy (non-flicker/flicker events): raw 0.287, filtered 1.433, relative improvement (b-a)/a = 3.99
[demo] RESULT: PASS (flicker band power -32.3 dB, SNR proxy 0.29 -> 1.43)
```
Sequence 01 (downloaded inside the container):
```
[eval] raw events in window: 16460863, filtered events: 2870143 (ratio 0.174)
[eval] flicker-band power in flicker blocks: raw 3.768e+10, filtered 6.880e+06, attenuation 37.4 dB
[eval] band share of spectral power in flicker blocks: raw 0.946, filtered 0.041
[eval] events in flicker blocks: raw 9575897 (72.8%), filtered 442221 (19.4%)
[eval] SNR proxy (non-flicker/flicker events): raw 0.373, filtered 4.157, relative improvement (b-a)/a = 10.14
[demo] RESULT: PASS (flicker band power -37.4 dB, SNR proxy 0.37 -> 4.16)
```
Paper Table 1: raw SNR 0.24/0.17/0.19/0.17, filtered 2.08/0.92/0.72/0.56, (b-a)/a 7.67/4.41/2.79/2.29, avg 4.63;
flicker is ~84 % of raw events. Here flicker regions hold 73-78 % of raw events.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/ziweiWWANG__EFR.git
cd ziweiWWANG__EFR
docker build --progress=plain -t osrr/ziweiwwang__efr:demo .
mkdir -p <data> && chmod 777 <data>     # container runs as uid 1000; or add --user "$(id -u):$(id -g)"
docker run --rm --cpus=3 -v <data>:/data osrr/ziweiwwang__efr:demo                  # seq 02, downloads ~400 MB once
docker run --rm --cpus=3 -v <data>:/data -e EFR_DATA_ID=01 osrr/ziweiwwang__efr:demo  # other sequences 01..05
```
Options: `EFR_TS_START`/`EFR_TS_END` (seconds), `EFR_COMPUTE_BIAS=1`, `EFR_OUTPUT_DIR=/out` with
`-v <out>:/out` to keep `events_filter.txt`, `events_filter_sort.txt/.zip`.

## Limitations / notes

- The paper's SNR uses a manual foreground/flicker split that is not released, and the dataset names
  (Basketball, Table Tennis, ...) are not mapped to the folder ids 01-05. The SNR numbers here come from a
  spectral proxy written for this replication, so they are comparable in kind, not like-for-like, with Table 1.
- The E2VID reconstructions (Figs. 1, 5) and the PSD of the 1 kHz high-pass reconstruction (Figs. 6, 7) were not
  reproduced (E2VID is an external network; not needed to show the filter itself). The zipped sorted output that
  E2VID takes as input is produced.
- Only sequences 01 and 02, first 2.5 s (the default window) were run; 03-05 were not.
- Upstream quirk: the binary and script hard-code `../configs` and `../data` paths; the README says
  `EFR_config.ymal`. A filtered output event at pixel x/y is written as `t x y p` with p in {1,-1}
  (the raw input uses {0,1}).
- CPU only; no GPU code.

## Reviewer note (2026-12-15)
Downgraded from success to partial. The comb filter ran unmodified on the authors' own sequences 01 and 02 and clearly removes flicker (flicker-band power -32 to -37 dB). But the SNR is our own label-free proxy: the paper's hand-labelled foreground/flicker split is not released, so Table 1 is comparable only in kind. Sequences 03-05, the E2VID reconstructions and Figs. 6-7 were not run.
