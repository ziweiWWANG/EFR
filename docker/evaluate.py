#!/usr/bin/env python3
"""Flicker-attenuation check for the EFR comb filter (headless, label-free).

The paper's Table 1 SNR (foreground events / flicker events) needs a manual
foreground/flicker labelling that is not released, so this script measures
the same effect from the spectra instead:

* events are binned into 4x4-pixel blocks and 1 ms time bins (1 kHz signal of
  summed polarity, i.e. the log-intensity derivative seen by each block);
* a block is a "flicker block" if, in the RAW stream, more than half of its
  spectral power lies in the mains-flicker bands (100, 200, 300, 400 Hz +-3 Hz);
* reported: event counts, flicker-band power raw vs filtered, and an SNR proxy
  = events in non-flicker blocks / events in flicker blocks (cf. paper Table 1).

The first --settle seconds are skipped so that the filter has converged
(paper: ~0.1 s, 3-5 flicker cycles).
"""
import argparse

import numpy as np
import pandas as pd

BLOCK = 4
BANDS = (100.0, 200.0, 300.0, 400.0)
HALF_WIDTH = 3.0


def load(path):
    with open(path) as f:
        width, height = (int(v) for v in f.readline().split()[:2])
    ev = pd.read_csv(path, sep=" ", header=None, skiprows=1,
                     names=["t", "x", "y", "p"], engine="c",
                     dtype={"t": np.int64, "x": np.int32, "y": np.int32, "p": np.int32})
    pol = np.where(ev["p"].to_numpy() > 0, 1.0, -1.0).astype(np.float32)
    return width, height, ev["t"].to_numpy(), ev["x"].to_numpy(), ev["y"].to_numpy(), pol


def block_signal(t, x, y, pol, t0_us, n_bins, bw, bh):
    keep = (t >= t0_us) & (t < t0_us + n_bins * 1000) & (x >= 0) & (y >= 0) \
        & (x < bw * BLOCK) & (y < bh * BLOCK)
    tb = ((t[keep] - t0_us) // 1000).astype(np.int64)
    blk = (y[keep] // BLOCK).astype(np.int64) * bw + (x[keep] // BLOCK)
    sig = np.zeros((bw * bh, n_bins), dtype=np.float32)
    np.add.at(sig, (blk, tb), pol[keep])
    counts = np.bincount(blk, minlength=bw * bh)
    return sig, counts


def spectra(sig):
    sig = sig - sig.mean(axis=1, keepdims=True)
    win = np.hanning(sig.shape[1]).astype(np.float32)
    spec = np.abs(np.fft.rfft(sig * win, axis=1)) ** 2
    freqs = np.fft.rfftfreq(sig.shape[1], d=1e-3)
    band = np.zeros_like(freqs, dtype=bool)
    for f0 in BANDS:
        band |= np.abs(freqs - f0) <= HALF_WIDTH
    valid = freqs > 5.0
    return spec[:, band].sum(axis=1), spec[:, valid].sum(axis=1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--filtered", required=True)
    ap.add_argument("--t0", type=float, default=0.0)
    ap.add_argument("--t1", type=float, default=2.5)
    ap.add_argument("--settle", type=float, default=0.5)
    a = ap.parse_args()

    w, h, rt, rx, ry, rp = load(a.raw)
    _, _, ft, fx, fy, fp = load(a.filtered)
    win = (rt >= a.t0 * 1e6) & (rt <= a.t1 * 1e6)
    print(f"[eval] raw events in window: {win.sum()}, filtered events: {len(ft)}"
          f" (ratio {len(ft) / max(win.sum(), 1):.3f})")
    print(f"[eval] filtered output sorted: {bool(np.all(np.diff(ft) >= 0))}")

    t0_us = int((a.t0 + a.settle) * 1e6)
    n_bins = int((a.t1 - a.t0 - a.settle) * 1000)
    bw, bh = w // BLOCK, h // BLOCK
    rsig, rcnt = block_signal(rt, rx, ry, rp, t0_us, n_bins, bw, bh)
    fsig, fcnt = block_signal(ft, fx, fy, fp, t0_us, n_bins, bw, bh)
    rband, rtot = spectra(rsig)
    fband, ftot = spectra(fsig)
    del rsig, fsig

    flick = (rtot > 0) & (rband > 0.5 * rtot)
    other = ~flick
    print(f"[eval] analysis window {a.t0 + a.settle:.2f}-{a.t1:.2f} s, {bw}x{bh} blocks of {BLOCK}x{BLOCK} px")
    print(f"[eval] flicker blocks (raw band power > 50%): {flick.sum()} / {bw * bh}")
    rb, fb = rband[flick].sum(), fband[flick].sum()
    print(f"[eval] flicker-band power in flicker blocks: raw {rb:.3e}, filtered {fb:.3e}, "
          f"attenuation {10 * np.log10(rb / max(fb, 1e-12)):.1f} dB")
    rfrac = rband[flick].sum() / rtot[flick].sum()
    ffrac = fband[flick].sum() / max(ftot[flick].sum(), 1e-12)
    print(f"[eval] band share of spectral power in flicker blocks: raw {rfrac:.3f}, filtered {ffrac:.3f}")
    rf, ro = rcnt[flick].sum(), rcnt[other].sum()
    ff, fo = fcnt[flick].sum(), fcnt[other].sum()
    snr_raw = ro / max(rf, 1)
    snr_filt = fo / max(ff, 1)
    print(f"[eval] events in flicker blocks: raw {rf} ({rf / max(rf + ro, 1):.1%}), filtered {ff} ({ff / max(ff + fo, 1):.1%})")
    print(f"[eval] SNR proxy (non-flicker/flicker events): raw {snr_raw:.3f}, filtered {snr_filt:.3f}, "
          f"relative improvement (b-a)/a = {(snr_filt - snr_raw) / max(snr_raw, 1e-12):.2f}")
    ok = len(ft) > 0 and fb < 0.1 * rb and snr_filt > snr_raw
    print(f"[demo] RESULT: {'PASS' if ok else 'FAIL'} (flicker band power -{10 * np.log10(rb / max(fb, 1e-12)):.1f} dB, "
          f"SNR proxy {snr_raw:.2f} -> {snr_filt:.2f})")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
