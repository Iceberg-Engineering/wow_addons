#!/usr/bin/env python3
"""Synthesises SealBark's bark sound (SealBark/media/bark.ogg).

The sound is made from scratch here, so it carries the repository's MIT
licence and no third-party recording rights. A seal's bark is a short,
raspy "ork": a buzzy voice around 250-350 Hz with a fast pitch rise and
fall, strong nasal formants and some breath noise. Three barks, the last
one a little longer and lower.

    pip install numpy scipy
    python3 tools/make_seal_bark.py            # writes SealBark/media/bark.ogg
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import butter, lfilter

SR = 44100
rng = np.random.default_rng(7)  # fixed seed: the same file every run


def formant(x, freq, q):
    bw = freq / q
    b, a = butter(2, [max(20, freq - bw / 2) / (SR / 2), (freq + bw / 2) / (SR / 2)], btype="band")
    return lfilter(b, a, x)


def bark(dur, f_start, f_peak, f_end, rough=0.55):
    n = int(dur * SR)
    t = np.arange(n) / SR
    k = t / dur
    # Pitch: quick rise to the peak at 25 %, then a slide down.
    f0 = np.where(k < 0.25, f_start + (f_peak - f_start) * (k / 0.25),
                  f_peak + (f_end - f_peak) * ((k - 0.25) / 0.75))
    f0 = f0 * (1 + 0.02 * rng.standard_normal(n).cumsum() / np.sqrt(n))  # jitter
    phase = 2 * np.pi * np.cumsum(f0) / SR
    # Buzzy source: sawtooth-like pulse train plus a subharmonic for the rasp.
    src = sum(np.sin(h * phase) / h for h in range(1, 24))
    src *= 1 + rough * np.sin(phase / 2)
    src += 0.35 * rng.standard_normal(n)  # breath
    voiced = (formant(src, 650, 4) * 1.0 + formant(src, 1150, 5) * 0.8
              + formant(src, 2500, 6) * 0.35 + formant(src, 320, 3) * 0.6)
    env = np.minimum(1, t / 0.012) * np.clip((dur - t) / (dur * 0.45), 0, 1) ** 1.5
    return voiced * env


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(__file__), "..", "SealBark", "media", "bark.ogg")
    parts = [
        (0.00, bark(0.20, 260, 360, 230)),
        (0.30, bark(0.20, 270, 370, 240)),
        (0.62, bark(0.30, 240, 330, 190, rough=0.7)),
    ]
    total = np.zeros(int(1.05 * SR))
    for start, b in parts:
        i = int(start * SR)
        total[i:i + len(b)] += b
    total = np.tanh(2.2 * total / np.max(np.abs(total)))  # gentle growl
    total = 0.89 * total / np.max(np.abs(total))
    pcm = (total * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, "bark.wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path,
                        "-c:a", "libvorbis", "-q:a", "5", "-map_metadata", "-1", out], check=True)
    print("wrote", os.path.normpath(out))


if __name__ == "__main__":
    main()
