#!/usr/bin/env python3
"""Studio-grade zero-dependency DSP SFX generator for Kinetic Descent.

Generates 29 cohesive, 44.1 kHz 16-bit signed PCM Stereo RIFF WAV assets in
assets/audio/sfx/ tuned to a D-minor / D-Dorian tonal center.

Usage:
    python tools/generate_sfx.py
    python tools/generate_sfx.py --reel path/to/sfx_audition_reel.wav
"""

from __future__ import annotations

import argparse
import array
import math
import random
import wave
from pathlib import Path
from typing import Callable, List, Sequence, Tuple

SR = 44100
TWO_PI = 2.0 * math.pi
DEFAULT_OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"

# D-minor / D-Dorian tonal anchors (Hz)
D3 = 146.8324
A3 = 220.0000
D4 = 293.6648
D5 = 587.3295
A5 = 880.0000
D6 = 1174.6591
E6 = 1318.5102

# D-minor pentatonic semitone steps for audition showcase
PENTATONIC_DEMO_SEMITONES = (0, 3, 5, 7, 10)


# ==============================================================================
# Core DSP Primitives
# ==============================================================================


class Biquad:
    """RBJ Audio EQ Cookbook biquad filter (Direct Form II Transposed)."""

    __slots__ = ("b0", "b1", "b2", "a1", "a2", "z1", "z2")

    def __init__(self) -> None:
        self.b0 = 1.0
        self.b1 = 0.0
        self.b2 = 0.0
        self.a1 = 0.0
        self.a2 = 0.0
        self.z1 = 0.0
        self.z2 = 0.0

    def set_lowpass(self, freq: float, q: float = 0.7071) -> None:
        f = max(20.0, min(freq, SR * 0.46))
        q = max(0.1, q)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        alpha = math.sin(w0) / (2.0 * q)
        inv_a0 = 1.0 / (1.0 + alpha)
        self.b0 = (1.0 - cos_w) * 0.5 * inv_a0
        self.b1 = (1.0 - cos_w) * inv_a0
        self.b2 = self.b0
        self.a1 = -2.0 * cos_w * inv_a0
        self.a2 = (1.0 - alpha) * inv_a0

    def set_highpass(self, freq: float, q: float = 0.7071) -> None:
        f = max(15.0, min(freq, SR * 0.46))
        q = max(0.1, q)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        alpha = math.sin(w0) / (2.0 * q)
        inv_a0 = 1.0 / (1.0 + alpha)
        self.b0 = (1.0 + cos_w) * 0.5 * inv_a0
        self.b1 = -(1.0 + cos_w) * inv_a0
        self.b2 = self.b0
        self.a1 = -2.0 * cos_w * inv_a0
        self.a2 = (1.0 - alpha) * inv_a0

    def set_bandpass(self, freq: float, q: float = 1.0) -> None:
        f = max(25.0, min(freq, SR * 0.46))
        q = max(0.1, q)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        alpha = math.sin(w0) / (2.0 * q)
        inv_a0 = 1.0 / (1.0 + alpha)
        self.b0 = alpha * inv_a0
        self.b1 = 0.0
        self.b2 = -alpha * inv_a0
        self.a1 = -2.0 * cos_w * inv_a0
        self.a2 = (1.0 - alpha) * inv_a0

    def set_peak(self, freq: float, q: float, gain_db: float) -> None:
        f = max(25.0, min(freq, SR * 0.46))
        q = max(0.1, q)
        a = 10.0 ** (gain_db / 40.0)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        alpha = math.sin(w0) / (2.0 * q)
        inv_a0 = 1.0 / (1.0 + alpha / a)
        self.b0 = (1.0 + alpha * a) * inv_a0
        self.b1 = -2.0 * cos_w * inv_a0
        self.b2 = (1.0 - alpha * a) * inv_a0
        self.a1 = -2.0 * cos_w * inv_a0
        self.a2 = (1.0 - alpha / a) * inv_a0

    def set_lowshelf(self, freq: float, gain_db: float, slope: float = 1.0) -> None:
        f = max(25.0, min(freq, SR * 0.45))
        a = 10.0 ** (gain_db / 40.0)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        sin_w = math.sin(w0)
        alpha = sin_w * 0.5 * math.sqrt(max(0.01, (a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0))
        sq = 2.0 * math.sqrt(a) * alpha
        inv_a0 = 1.0 / ((a + 1.0) + (a - 1.0) * cos_w + sq)
        self.b0 = a * ((a + 1.0) - (a - 1.0) * cos_w + sq) * inv_a0
        self.b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cos_w) * inv_a0
        self.b2 = a * ((a + 1.0) - (a - 1.0) * cos_w - sq) * inv_a0
        self.a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cos_w) * inv_a0
        self.a2 = ((a + 1.0) + (a - 1.0) * cos_w - sq) * inv_a0

    def set_highshelf(self, freq: float, gain_db: float, slope: float = 1.0) -> None:
        f = max(50.0, min(freq, SR * 0.45))
        a = 10.0 ** (gain_db / 40.0)
        w0 = TWO_PI * f / SR
        cos_w = math.cos(w0)
        sin_w = math.sin(w0)
        alpha = sin_w * 0.5 * math.sqrt(max(0.01, (a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0))
        sq = 2.0 * math.sqrt(a) * alpha
        inv_a0 = 1.0 / ((a + 1.0) - (a - 1.0) * cos_w + sq)
        self.b0 = a * ((a + 1.0) + (a - 1.0) * cos_w + sq) * inv_a0
        self.b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w) * inv_a0
        self.b2 = a * ((a + 1.0) + (a - 1.0) * cos_w - sq) * inv_a0
        self.a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos_w) * inv_a0
        self.a2 = ((a + 1.0) - (a - 1.0) * cos_w - sq) * inv_a0

    def process_buffer(self, buf: List[float]) -> List[float]:
        b0, b1, b2, a1, a2 = self.b0, self.b1, self.b2, self.a1, self.a2
        z1, z2 = self.z1, self.z2
        out = [0.0] * len(buf)
        for i, x in enumerate(buf):
            y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            out[i] = y
        self.z1, self.z2 = z1, z2
        return out


def apply_eq_stereo(
    left: List[float],
    right: List[float],
    stages: Sequence[Tuple[str, float, float, float]],
) -> Tuple[List[float], List[float]]:
    """Apply serial EQ stages: (kind, freq_hz, q_or_slope, gain_db)."""
    out_l = left
    out_r = right
    for kind, freq, param, gain_db in stages:
        fl, fr = Biquad(), Biquad()
        if kind == "peak":
            fl.set_peak(freq, param, gain_db)
            fr.set_peak(freq, param, gain_db)
        elif kind == "highshelf":
            fl.set_highshelf(freq, gain_db, param)
            fr.set_highshelf(freq, gain_db, param)
        elif kind == "lowshelf":
            fl.set_lowshelf(freq, gain_db, param)
            fr.set_lowshelf(freq, gain_db, param)
        elif kind == "highpass":
            fl.set_highpass(freq, param)
            fr.set_highpass(freq, param)
        elif kind == "lowpass":
            fl.set_lowpass(freq, param)
            fr.set_lowpass(freq, param)
        else:
            continue
        out_l = fl.process_buffer(out_l)
        out_r = fr.process_buffer(out_r)
    return out_l, out_r


def sweep_filter(
    buf: List[float],
    mode: str,
    freq_fn: Callable[[float], float],
    q: float = 1.0,
    block: int = 16,
) -> List[float]:
    """Process a buffer through a block-updated time-varying RBJ biquad."""
    n = len(buf)
    if n == 0:
        return []
    flt = Biquad()
    out = [0.0] * n
    denom = max(1, n - 1)
    setter = {
        "lowpass": flt.set_lowpass,
        "highpass": flt.set_highpass,
        "bandpass": flt.set_bandpass,
    }[mode]
    for start in range(0, n, block):
        end = min(start + block, n)
        u = start / denom
        setter(freq_fn(u), q)
        b0, b1, b2, a1, a2 = flt.b0, flt.b1, flt.b2, flt.a1, flt.a2
        z1, z2 = flt.z1, flt.z2
        for i in range(start, end):
            x = buf[i]
            y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            out[i] = y
        flt.z1, flt.z2 = z1, z2
    return out


def clamp(x: float, lo: float, hi: float) -> float:
    return lo if x < lo else (hi if x > hi else x)


def exp_lerp(a: float, b: float, t: float) -> float:
    return a * ((b / a) ** clamp(t, 0.0, 1.0))


def pan_gains(pan: float) -> Tuple[float, float]:
    """Constant-power stereo panning (-1 left, 0 center, +1 right)."""
    angle = (clamp(pan, -1.0, 1.0) + 1.0) * (math.pi * 0.25)
    return math.cos(angle), math.sin(angle)


def new_stereo(n: int) -> Tuple[List[float], List[float]]:
    return [0.0] * n, [0.0] * n


def mix_mono(
    left: List[float],
    right: List[float],
    mono: Sequence[float],
    gain: float = 1.0,
    pan: float = 0.0,
    offset: int = 0,
) -> None:
    gl, gr = pan_gains(pan)
    gl *= gain
    gr *= gain
    n_dst = len(left)
    n_src = len(mono)
    end = min(n_dst, offset + n_src)
    if end <= offset or offset >= n_dst:
        return
    start_j = max(0, -offset)
    for j in range(start_j, end - offset):
        s = mono[j]
        idx = offset + j
        left[idx] += s * gl
        right[idx] += s * gr


def mix_stereo(
    left: List[float],
    right: List[float],
    src_l: Sequence[float],
    src_r: Sequence[float],
    gain: float = 1.0,
    offset: int = 0,
) -> None:
    n_dst = len(left)
    end = min(n_dst, offset + min(len(src_l), len(src_r)))
    start_j = max(0, -offset)
    for j in range(start_j, end - offset):
        idx = offset + j
        left[idx] += src_l[j] * gain
        right[idx] += src_r[j] * gain


def asym_tanh(x: float, drive: float = 2.0, bias: float = 0.08) -> float:
    b_val = math.tanh(drive * bias)
    norm = 1.0 / max(1e-6, math.tanh(drive))
    return (math.tanh(drive * (x + bias)) - b_val) * norm


def white_noise(n: int, rng: random.Random) -> List[float]:
    uni = rng.uniform
    return [uni(-1.0, 1.0) for _ in range(n)]


def pink_noise(n: int, rng: random.Random) -> List[float]:
    """Paul Kellet 7-pole pink noise approximation."""
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    out = [0.0] * n
    uni = rng.uniform
    for i in range(n):
        w = uni(-1.0, 1.0)
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        out[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.14
        b6 = w * 0.115926
    return out


def brown_noise(n: int, rng: random.Random) -> List[float]:
    """Leaky-integrated Brownian noise."""
    last = 0.0
    out = [0.0] * n
    uni = rng.uniform
    for i in range(n):
        last = (last + 0.045 * uni(-1.0, 1.0)) * 0.993
        out[i] = clamp(last * 3.8, -1.0, 1.0)
    return out


def exp_pitch_drop(
    n: int,
    f_start: float,
    f_end: float,
    tau_pitch: float,
    tau_amp: float,
    attack_ms: float = 0.6,
    sat_drive: float = 0.0,
    phase0: float = 0.0,
    harmonic2: float = 0.0,
) -> List[float]:
    """Exponential pitch-drop sine with optional warm saturation and 2nd harmonic."""
    out = [0.0] * n
    inv_sr = 1.0 / SR
    att_n = max(1, int(attack_ms * 0.001 * SR))
    phase = phase0
    df = f_start - f_end
    inv_tp = 1.0 / max(1e-5, tau_pitch)
    inv_ta = 1.0 / max(1e-5, tau_amp)
    sin = math.sin
    exp = math.exp
    for i in range(n):
        t = i * inv_sr
        freq = f_end + df * exp(-t * inv_tp)
        phase += TWO_PI * freq * inv_sr
        env = exp(-t * inv_ta)
        if i < att_n:
            env *= 0.5 - 0.5 * math.cos(math.pi * i / att_n)
        s = sin(phase)
        if harmonic2 > 0.0:
            s = s + harmonic2 * sin(phase * 2.0)
        if sat_drive > 0.0:
            s = asym_tanh(s, sat_drive, 0.09)
        out[i] = s * env
    return out


def fm_voice(
    n: int,
    f_car: float,
    ratios: Sequence[Tuple[float, float, float]],
    tau_amp: float,
    attack_ms: float = 0.5,
    pitch_env: Tuple[float, float] | None = None,
    phase_offset: float = 0.0,
) -> List[float]:
    """Decaying-index FM/PM oscillator."""
    out = [0.0] * n
    inv_sr = 1.0 / SR
    att_n = max(1, int(attack_ms * 0.001 * SR))
    inv_ta = 1.0 / max(1e-5, tau_amp)
    sin = math.sin
    exp = math.exp
    c_phase = phase_offset
    m_phases = [0.0] * len(ratios)
    inv_mtaus = [1.0 / max(1e-5, r[2]) for r in ratios]
    for i in range(n):
        t = i * inv_sr
        f = f_car
        if pitch_env is not None:
            start_m, tp = pitch_env
            f = f_car * (1.0 + (start_m - 1.0) * exp(-t / max(1e-5, tp)))
        df = TWO_PI * f * inv_sr
        c_phase += df
        mod = 0.0
        for k, (ratio, idx, _tau) in enumerate(ratios):
            m_phases[k] += df * ratio
            mod += idx * exp(-t * inv_mtaus[k]) * sin(m_phases[k])
        env = exp(-t * inv_ta)
        if i < att_n:
            env *= 0.5 - 0.5 * math.cos(math.pi * i / att_n)
        out[i] = sin(c_phase + mod) * env
    return out


def additive_saw_chord(
    n: int,
    freqs: Sequence[float],
    tau_amp: float,
    max_harm: int = 20,
    attack_ms: float = 3.5,
    detune_cents: float = 0.0,
) -> List[float]:
    """Bandlimited-style additive sawtooth chord without aliasing harshness."""
    out = [0.0] * n
    inv_sr = 1.0 / SR
    att_n = max(1, int(attack_ms * 0.001 * SR))
    inv_ta = 1.0 / max(1e-5, tau_amp)
    nyq_limit = SR * 0.42
    det = 2.0 ** (detune_cents / 1200.0)
    voices: List[Tuple[float, float]] = []
    for f0 in freqs:
        f = f0 * det
        h = 1
        while h <= max_harm and f * h < nyq_limit:
            voices.append((TWO_PI * f * h * inv_sr, 1.0 / h))
            h += 1
    norm = 0.65 / max(1, len(freqs))
    sin = math.sin
    exp = math.exp
    for i in range(n):
        t = i * inv_sr
        env = exp(-t * inv_ta)
        if i < att_n:
            env *= 0.5 - 0.5 * math.cos(math.pi * i / att_n)
        acc = 0.0
        for w, a in voices:
            acc += a * sin(w * i)
        out[i] = acc * env * norm
    return out


def parallel_multiband_saturate(
    left: List[float],
    right: List[float],
    drive: float = 2.4,
    mix: float = 0.35,
    low_cut_hz: float = 140.0,
    high_cut_hz: float = 6500.0,
) -> Tuple[List[float], List[float]]:
    """Keep <140 Hz clean & mono-centered; saturate 140 Hz-6.5 kHz for speaker punch."""
    n = len(left)
    lp_l, lp_r = Biquad(), Biquad()
    hp_l, hp_r = Biquad(), Biquad()
    band_lp_l, band_lp_r = Biquad(), Biquad()
    lp_l.set_lowpass(low_cut_hz, 0.7071)
    lp_r.set_lowpass(low_cut_hz, 0.7071)
    hp_l.set_highpass(low_cut_hz, 0.7071)
    hp_r.set_highpass(low_cut_hz, 0.7071)
    band_lp_l.set_lowpass(high_cut_hz, 0.7071)
    band_lp_r.set_lowpass(high_cut_hz, 0.7071)

    low_l = lp_l.process_buffer(left)
    low_r = lp_r.process_buffer(right)
    mid_l = band_lp_l.process_buffer(hp_l.process_buffer(left))
    mid_r = band_lp_r.process_buffer(hp_r.process_buffer(right))

    out_l = [0.0] * n
    out_r = [0.0] * n
    for i in range(n):
        sub_m = (low_l[i] + low_r[i]) * 0.5
        rest_l = left[i] - low_l[i]
        rest_r = right[i] - low_r[i]
        sat_l = asym_tanh(mid_l[i], drive, 0.08)
        sat_r = asym_tanh(mid_r[i], drive, 0.08)
        out_l[i] = sub_m + rest_l + sat_l * mix
        out_r[i] = sub_m + rest_r + sat_r * mix
    return out_l, out_r


def apply_arena_room(
    left: List[float],
    right: List[float],
    mix: float = 0.14,
    damp: float = 0.40,
) -> Tuple[List[float], List[float]]:
    """Subterranean chamber early reflections (stereo decorrelated taps, HF damped)."""
    if mix <= 0.0:
        return left, right
    n = len(left)
    taps_l = [
        (0.0067, 0.34, 0.85),
        (0.0113, 0.28, 0.15),
        (0.0179, 0.23, 0.75),
        (0.0247, 0.19, 0.25),
        (0.0331, 0.15, 0.70),
        (0.0419, 0.12, 0.30),
    ]
    taps_r = [
        (0.0079, 0.33, 0.15),
        (0.0127, 0.27, 0.85),
        (0.0193, 0.22, 0.25),
        (0.0269, 0.18, 0.75),
        (0.0353, 0.14, 0.30),
        (0.0439, 0.11, 0.70),
    ]
    wet_l = [0.0] * n
    wet_r = [0.0] * n
    for delay_s, g, cross in taps_l:
        d = int(delay_s * SR)
        g_l = g * cross
        g_r = g * (1.0 - cross)
        for i in range(d, n):
            j = i - d
            wet_l[i] += left[j] * g_l + right[j] * g_r
    for delay_s, g, cross in taps_r:
        d = int(delay_s * SR)
        g_l = g * cross
        g_r = g * (1.0 - cross)
        for i in range(d, n):
            j = i - d
            wet_r[i] += left[j] * g_l + right[j] * g_r

    alpha = clamp(1.0 - damp, 0.1, 0.95)
    acc_l = 0.0
    acc_r = 0.0
    out_l = [0.0] * n
    out_r = [0.0] * n
    for i in range(n):
        acc_l += (wet_l[i] - acc_l) * alpha
        acc_r += (wet_r[i] - acc_r) * alpha
        out_l[i] = left[i] + acc_l * mix
        out_r[i] = right[i] + acc_r * mix
    return out_l, out_r


def master_stereo(
    left: List[float],
    right: List[float],
    target_peak_dbfs: float = -1.0,
    attack_guard_ms: float = 0.25,
    tail_fade_ms: float = 42.0,
    limiter_drive: float = 1.0,
) -> Tuple[List[float], List[float]]:
    """DC-block HPF (28 Hz), smooth exponential-like tail fade, limiter, normalize."""
    n = len(left)
    hpf_l, hpf_r = Biquad(), Biquad()
    hpf_l.set_highpass(28.0, 0.7071)
    hpf_r.set_highpass(28.0, 0.7071)
    l_buf = hpf_l.process_buffer(left)
    r_buf = hpf_r.process_buffer(right)

    # Smooth micro attack guard
    att_n = min(n // 4, max(1, int(attack_guard_ms * 0.001 * SR)))
    for i in range(att_n):
        g = 0.5 - 0.5 * math.cos(math.pi * i / att_n)
        l_buf[i] *= g
        r_buf[i] *= g

    # Pre-normalize before soft-knee limiting so limiter_drive is predictable
    peak = max(
        max((abs(x) for x in l_buf), default=0.0),
        max((abs(x) for x in r_buf), default=0.0),
    )
    if peak < 1e-9:
        return l_buf, r_buf

    if limiter_drive > 1.01:
        inv_p = limiter_drive / peak
        inv_t = 1.0 / math.tanh(limiter_drive)
        for i in range(n):
            l_buf[i] = math.tanh(l_buf[i] * inv_p) * inv_t
            r_buf[i] = math.tanh(r_buf[i] * inv_p) * inv_t

    # Raised-cosine squared tail fade guarantees clean decay well below -60 dBFS in last 5 ms
    fade_n = min(n // 2, max(24, int(tail_fade_ms * 0.001 * SR)))
    for k in range(fade_n):
        u = (k + 1) / fade_n
        g = (0.5 + 0.5 * math.cos(math.pi * u)) ** 1.75
        idx = n - fade_n + k
        l_buf[idx] *= g
        r_buf[idx] *= g

    # Final DC mean zeroing (weighted away from changing exact zero endpoint)
    mean_l = sum(l_buf) / max(1, n)
    mean_r = sum(r_buf) / max(1, n)
    for i in range(n):
        l_buf[i] -= mean_l
        r_buf[i] -= mean_r
    # Pin last 4 samples to exact zero
    for k in range(min(4, n)):
        w = (3 - k) / 4.0 if n >= 4 else 0.0
        idx = n - 1 - k
        l_buf[idx] *= 1.0 - (1.0 - w)
        r_buf[idx] *= 1.0 - (1.0 - w)
    l_buf[-1] = 0.0
    r_buf[-1] = 0.0

    peak = max(
        max((abs(x) for x in l_buf), default=0.0),
        max((abs(x) for x in r_buf), default=0.0),
    )
    target_lin = 10.0 ** (target_peak_dbfs / 20.0)
    scale = target_lin / max(1e-9, peak)
    for i in range(n):
        l_buf[i] = clamp(l_buf[i] * scale, -0.9999, 0.9999)
        r_buf[i] = clamp(r_buf[i] * scale, -0.9999, 0.9999)
    return l_buf, r_buf


# ==============================================================================
# SFX Recipes (12 IDs, 29 Stereo WAVs) — Ear-Tuned Pass 2
# ==============================================================================


def synth_ammo_low(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Short dry bolt tick for the last rounds. The game raises its pitch shot by shot."""
    rng = random.Random(seed)
    n = int(0.07 * SR)
    L, R = new_stereo(n)
    body = exp_pitch_drop(int(0.05 * SR), 1250.0, 760.0, 0.006, 0.012, 0.15, sat_drive=1.8)
    mix_mono(L, R, body, gain=0.8, pan=0.0)
    click_n = int(0.02 * SR)
    band = Biquad()
    band.set_bandpass(3400.0 * rng.uniform(0.96, 1.04), 1.6)
    click = band.process_buffer(white_noise(click_n, rng))
    for i in range(click_n):
        click[i] *= math.exp(-(i / SR) * 260.0)
    mix_mono(L, R, click, gain=1.1, pan=0.0)
    return master_stereo(L, R, target_peak_dbfs=-3.0, attack_guard_ms=0.2, tail_fade_ms=18.0, limiter_drive=1.2)


def synth_reload_hit(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Tactile kinetic bolt-lock + tight sparkling Overcharge micro-arpeggio."""
    rng = random.Random(seed)
    dur = 0.40
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.992, 1.008)

    # 1) Solid mag-seat thump (0 ms)
    thump = exp_pitch_drop(int(0.065 * SR), 290.0 * det, 92.0 * det, 0.014, 0.022, 0.25, sat_drive=1.7)
    mix_mono(L, R, thump, gain=0.74, pan=-0.06)
    seat_n = int(0.020 * SR)
    seat_bp = Biquad()
    seat_bp.set_bandpass(1950.0 * det, 2.0)
    seat_noise = seat_bp.process_buffer(white_noise(seat_n, rng))
    for i in range(seat_n):
        seat_noise[i] *= math.exp(-(i / SR) * 230.0)
    mix_mono(L, R, seat_noise, gain=0.85, pan=-0.08)

    # 2) Twice-as-crisp machined-steel bolt-catch CLACK (28 ms)
    clack_off = int(rng.uniform(0.026, 0.031) * SR)
    clack_n = int(0.055 * SR)
    clack_hp = Biquad()
    clack_hp.set_highpass(3200.0 * det, 1.0)
    cn = clack_hp.process_buffer(white_noise(clack_n, rng))
    for i in range(clack_n):
        cn[i] *= math.exp(-(i / SR) * 200.0)
    mix_mono(L, R, cn, gain=1.25, pan=0.10, offset=clack_off)
    m1 = exp_pitch_drop(clack_n, 3150.0 * det, 2980.0 * det, 0.008, 0.014, 0.12)
    m2 = exp_pitch_drop(clack_n, 6100.0 * det, 5880.0 * det, 0.006, 0.010, 0.12)
    m3 = exp_pitch_drop(clack_n, 520.0 * det, 165.0 * det, 0.008, 0.015, 0.15, sat_drive=2.0)
    mix_mono(L, R, m1, gain=0.58, pan=0.14, offset=clack_off)
    mix_mono(L, R, m2, gain=0.48, pan=-0.14, offset=clack_off)
    mix_mono(L, R, m3, gain=0.46, pan=0.0, offset=clack_off)

    # 3) Tighter, cleaner sparkling Overcharge ZING arpeggio (D5 -> A5 -> D6 -> E6)
    notes = [
        (D5, 0.040, 0.095, 0.30, -0.22),
        (A5, 0.054, 0.092, 0.28, 0.24),
        (D6, 0.068, 0.088, 0.26, -0.14),
        (E6, 0.082, 0.082, 0.20, 0.28),
    ]
    for freq, off_s, tau, g, pan in notes:
        off = int((off_s + rng.uniform(-0.002, 0.002)) * SR)
        seg = n - off
        tone_l = fm_voice(seg, freq * det * 0.998, [(2.0, 2.0, 0.022), (3.0, 0.8, 0.016)], tau, 0.6)
        tone_r = fm_voice(seg, freq * det * 1.002, [(2.0, 1.9, 0.024), (3.0, 0.7, 0.016)], tau, 0.6, phase_offset=0.2)
        gl, gr = pan_gains(pan)
        for j in range(seg):
            L[off + j] += tone_l[j] * g * gl
            R[off + j] += tone_r[j] * g * gr

    # Crisp airy sparkle tail
    shim_off = int(0.050 * SR)
    shim_n = n - shim_off
    shim_hp = Biquad()
    shim_hp.set_highpass(6800.0, 0.8)
    shim_src = shim_hp.process_buffer(pink_noise(shim_n, rng))
    for i in range(shim_n):
        t = i / SR
        shim_src[i] *= math.sin(min(1.0, t / 0.03) * math.pi * 0.5) * math.exp(-t * 11.5)
    mix_mono(L, R, shim_src, gain=0.26, pan=0.0, offset=shim_off)

    L, R = parallel_multiband_saturate(L, R, drive=1.9, mix=0.24)
    L, R = apply_eq_stereo(L, R, [("peak", 3800.0, 1.2, 3.5), ("highshelf", 7500.0, 0.9, 4.0)])
    L, R = apply_arena_room(L, R, mix=0.11, damp=0.33)
    return master_stereo(L, R, target_peak_dbfs=-1.0, attack_guard_ms=0.2, tail_fade_ms=75.0, limiter_drive=1.28)


def synth_reload_miss(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Mechanical bolt-jam stall: dry dead-stop clunk + metallic catch clatter."""
    rng = random.Random(seed)
    dur = 0.28
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.96, 1.04)

    # 1) Heavy dry dead-stop clunk
    for freq, g, tau in [(215.0, 0.48, 0.025), (360.0, 0.34, 0.019), (540.0, 0.26, 0.014)]:
        m = exp_pitch_drop(int(0.09 * SR), freq * det * 1.06, freq * det * 0.86, 0.012, tau, 0.25, sat_drive=2.1)
        mix_mono(L, R, m, gain=g, pan=rng.uniform(-0.1, 0.1))

    # Crisp jammed metallic scrape at t=0
    clunk_n = int(0.032 * SR)
    c_bp = Biquad()
    c_bp.set_bandpass(2450.0 * det, 1.5)
    cn = c_bp.process_buffer(white_noise(clunk_n, rng))
    for i in range(clunk_n):
        cn[i] *= math.exp(-(i / SR) * 145.0)
    mix_mono(L, R, cn, gain=0.95, pan=0.0)

    # 2) Sharp dead-latch metallic clatter (2.0-4.5 kHz) at ~48 ms
    rat_off = int(rng.uniform(0.045, 0.052) * SR)
    rat_n = int(0.065 * SR)
    rat_bp = Biquad()
    rat_bp.set_bandpass(rng.uniform(2600.0, 3800.0), 1.9)
    rn = rat_bp.process_buffer(white_noise(rat_n, rng))
    for i in range(rat_n):
        t = i / SR
        rn[i] *= math.exp(-t * 95.0) * (1.0 + 0.6 * math.sin(TWO_PI * 72.0 * t))
    mix_mono(L, R, rn, gain=1.05, pan=0.14, offset=rat_off)
    rat_m = exp_pitch_drop(int(0.035 * SR), 3100.0 * det, 2600.0 * det, 0.007, 0.010, 0.12)
    mix_mono(L, R, rat_m, gain=0.38, pan=-0.12, offset=rat_off)

    # 3) Low stalled actuator buzz (124 -> 72 Hz)
    buz_off = int(0.014 * SR)
    buz_n = n - buz_off
    phase = 0.0
    buzz = [0.0] * buz_n
    for i in range(buz_n):
        t = i / SR
        f = exp_lerp(126.0 * det, 72.0 * det, clamp(t / 0.17, 0.0, 1.0))
        phase += TWO_PI * f / SR
        sq = 1.0 if math.sin(phase) > 0.15 else -1.0
        env = math.sin(min(1.0, t / 0.01) * math.pi * 0.5) * math.exp(-t * 12.5)
        buzz[i] = asym_tanh(sq, 1.8, 0.1) * env
    buz_lp = Biquad()
    buz_lp.set_lowpass(620.0, 1.2)
    mix_mono(L, R, buz_lp.process_buffer(buzz), gain=0.45, pan=-0.05, offset=buz_off)

    L, R = parallel_multiband_saturate(L, R, drive=2.3, mix=0.32)
    L, R = apply_eq_stereo(L, R, [("peak", 2900.0, 1.2, 4.5), ("lowshelf", 180.0, 0.9, -2.5)])
    L, R = apply_arena_room(L, R, mix=0.08, damp=0.48)
    return master_stereo(L, R, target_peak_dbfs=-1.8, attack_guard_ms=0.25, tail_fade_ms=55.0, limiter_drive=1.25)


def synth_reload_normal(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Clean grounded 2-stage mechanical reload with fuller body and presence."""
    rng = random.Random(seed)
    dur = 0.23
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.97, 1.03)

    # Stage 1: solid magazine seat click (0 ms)
    t1 = exp_pitch_drop(int(0.065 * SR), 275.0 * det, 98.0 * det, 0.013, 0.024, 0.2, sat_drive=2.0)
    mix_mono(L, R, t1, gain=0.82, pan=-0.10)
    s1_n = int(0.028 * SR)
    s1_bp = Biquad()
    s1_bp.set_bandpass(2100.0 * det, 1.8)
    s1 = s1_bp.process_buffer(white_noise(s1_n, rng))
    for i in range(s1_n):
        s1[i] *= math.exp(-(i / SR) * 180.0)
    mix_mono(L, R, s1, gain=0.92, pan=-0.10)

    # Stage 2: fuller slide-return metal scrape (44-76 ms) into crisp latch snap (74 ms)
    scr_off = int(0.044 * SR)
    scr_n = int(0.034 * SR)
    scr = sweep_filter(
        white_noise(scr_n, rng), "bandpass",
        lambda u: exp_lerp(2000.0 * det, 4900.0 * det, u), q=2.2, block=8,
    )
    for i in range(scr_n):
        u = i / max(1, scr_n - 1)
        scr[i] *= math.sin(u * math.pi)
    mix_mono(L, R, scr, gain=0.68, pan=0.08, offset=scr_off)

    lat_off = int(rng.uniform(0.072, 0.078) * SR)
    lat_n = int(0.065 * SR)
    lat_t = exp_pitch_drop(lat_n, 3550.0 * det, 3200.0 * det, 0.005, 0.014, 0.12)
    lat_body = exp_pitch_drop(lat_n, 420.0 * det, 138.0 * det, 0.010, 0.020, 0.18, sat_drive=1.9)
    lat_hp = Biquad()
    lat_hp.set_highpass(2600.0 * det, 1.0)
    lat_n_buf = lat_hp.process_buffer(white_noise(lat_n, rng))
    for i in range(lat_n):
        lat_n_buf[i] *= math.exp(-(i / SR) * 200.0)
    mix_mono(L, R, lat_t, gain=0.45, pan=0.14, offset=lat_off)
    mix_mono(L, R, lat_body, gain=0.68, pan=0.12, offset=lat_off)
    mix_mono(L, R, lat_n_buf, gain=0.95, pan=0.14, offset=lat_off)

    L, R = parallel_multiband_saturate(L, R, drive=2.1, mix=0.28)
    L, R = apply_eq_stereo(L, R, [("peak", 3200.0, 1.1, 3.0)])
    L, R = apply_arena_room(L, R, mix=0.09, damp=0.42)
    return master_stereo(L, R, target_peak_dbfs=-2.0, attack_guard_ms=0.2, tail_fade_ms=42.0, limiter_drive=1.48)


def synth_kill_chime(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Swarmer geometric glass shatter pop + warm musical D5 crystal bell confirm."""
    rng = random.Random(seed)
    dur = 0.24
    n = int(dur * SR)
    L, R = new_stereo(n)

    # 1) Punchy body pop (0-26 ms)
    body = exp_pitch_drop(int(0.055 * SR), 330.0 * rng.uniform(0.95, 1.05), 90.0, 0.010, 0.018, 0.2, sat_drive=2.0)
    mix_mono(L, R, body, gain=0.68, pan=0.0)

    # Crisp geometric glass-shard shatter burst (3.5-8.5 kHz)
    for k in range(3):
        off = int(k * rng.uniform(0.004, 0.009) * SR)
        seg = int(0.030 * SR)
        bp = Biquad()
        bp.set_bandpass(rng.uniform(3600.0, 6800.0), 1.8)
        sn = bp.process_buffer(white_noise(seg, rng))
        for i in range(seg):
            sn[i] *= math.exp(-(i / SR) * 230.0)
        mix_mono(L, R, sn, gain=rng.uniform(0.45, 0.72), pan=rng.uniform(-0.45, 0.45), offset=off)
        ping = fm_voice(int(0.045 * SR), rng.uniform(3200.0, 5600.0), [(1.618, 1.2, 0.010)], 0.016, 0.15)
        mix_mono(L, R, ping, gain=0.14, pan=rng.uniform(-0.55, 0.55), offset=off)

    # 2) Clean, warm glassy FM bell accurately tuned to D5 (587.33 Hz)
    ch_off = int(0.006 * SR)
    ch_n = n - ch_off
    mod_idx_1 = rng.uniform(1.35, 1.65)
    bell_l = fm_voice(
        ch_n, D5 * 0.999,
        ratios=[(2.0, mod_idx_1, 0.020), (3.0, 0.58, 0.014)],
        tau_amp=0.062, attack_ms=0.5,
    )
    bell_r = fm_voice(
        ch_n, D5 * 1.001,
        ratios=[(2.0, mod_idx_1 * 0.96, 0.021), (3.0, 0.55, 0.015)],
        tau_amp=0.062, attack_ms=0.5, phase_offset=0.15,
    )
    mix_stereo(L, R, bell_l, bell_r, gain=0.62, offset=ch_off)

    oct_h = exp_pitch_drop(ch_n, D5 * 2.0, D5 * 2.0, 0.05, 0.040, 0.6)
    mix_mono(L, R, oct_h, gain=0.22, pan=rng.uniform(-0.15, 0.15), offset=ch_off)

    L, R = apply_eq_stereo(L, R, [("highshelf", 3400.0, 0.9, 3.0)])
    L, R = apply_arena_room(L, R, mix=0.10, damp=0.33)
    return master_stereo(L, R, target_peak_dbfs=-2.0, attack_guard_ms=0.2, tail_fade_ms=52.0, limiter_drive=1.22)


def synth_special_kill(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Elite deletion: crunch + deep sub-drop + wide glass shatter + bright D-power swell."""
    rng = random.Random(seed)
    dur = 0.56
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.985, 1.015)

    # 1) Aggressive mid-range impact crack (0-35 ms)
    cr_n = int(0.050 * SR)
    cr_bp = Biquad()
    cr_bp.set_bandpass(3000.0 * det, 0.85)
    cr_f = cr_bp.process_buffer(white_noise(cr_n, rng))
    for i in range(cr_n):
        cr_f[i] *= math.exp(-(i / SR) * 140.0)
    mix_mono(L, R, cr_f, gain=1.25, pan=0.0)
    punch = exp_pitch_drop(int(0.095 * SR), 270.0 * det, 70.0, 0.014, 0.032, 0.2, sat_drive=3.0)
    mix_mono(L, R, punch, gain=0.72, pan=0.0)

    # 2) Deep exponential sub-drop (8 ms offset, trimmed slightly so crunch shines)
    sub_off = int(0.008 * SR)
    sub = exp_pitch_drop(n - sub_off, 148.0 * det, 36.0, 0.064, 0.165, 0.8, sat_drive=2.2, harmonic2=0.22)
    mix_mono(L, R, sub, gain=0.78, pan=0.0, offset=sub_off)

    # 3) 12 micro-staggered crystalline geometric shards panned wide
    for k in range(12):
        off = int((0.012 + k * rng.uniform(0.009, 0.019)) * SR)
        if off >= n - 200:
            continue
        seg = min(n - off, int(rng.uniform(0.08, 0.17) * SR))
        freq = rng.uniform(2200.0, 7400.0)
        shard = fm_voice(seg, freq, [(1.618, rng.uniform(1.1, 2.2), 0.018)], rng.uniform(0.025, 0.052), 0.15)
        mix_mono(L, R, shard, gain=rng.uniform(0.20, 0.34), pan=rng.uniform(-0.90, 0.90), offset=off)

    # 4) Dark-but-articulate D-power synth chord through brighter resonant LPF sweep
    ch_off = int(0.016 * SR)
    ch_n = n - ch_off
    chord_l = additive_saw_chord(ch_n, [D3, A3, D4, A5 * 0.5], tau_amp=0.17, max_harm=18, attack_ms=4.0, detune_cents=-5.5)
    chord_r = additive_saw_chord(ch_n, [D3, A3, D4, A5 * 0.5], tau_amp=0.17, max_harm=18, attack_ms=4.0, detune_cents=5.5)
    sw_l = sweep_filter(chord_l, "lowpass", lambda u: exp_lerp(3900.0, 420.0, u ** 0.72), q=2.1, block=16)
    sw_r = sweep_filter(chord_r, "lowpass", lambda u: exp_lerp(3700.0, 440.0, u ** 0.72), q=2.1, block=16)
    mix_stereo(L, R, sw_l, sw_r, gain=0.82, offset=ch_off)

    L, R = parallel_multiband_saturate(L, R, drive=2.8, mix=0.40)
    L, R = apply_eq_stereo(L, R, [("peak", 2800.0, 1.0, 4.0), ("highshelf", 5800.0, 0.85, 3.5), ("lowshelf", 130.0, 0.9, -2.5)])
    L, R = apply_arena_room(L, R, mix=0.18, damp=0.38)
    return master_stereo(L, R, target_peak_dbfs=-0.6, attack_guard_ms=0.2, tail_fade_ms=85.0, limiter_drive=1.42)


def synth_player_hit(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Armor segment shatter + visceral chest thump + urgent glass crack."""
    rng = random.Random(seed)
    dur = 0.42
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.97, 1.03)

    # 1) Heavy gut-punch low kick
    kick = exp_pitch_drop(int(0.18 * SR), 172.0 * det, 36.0, 0.032, 0.082, 0.3, sat_drive=2.6, harmonic2=0.24)
    mix_mono(L, R, kick, gain=0.82, pan=0.0)

    # Mid-body crunch
    th_n = int(0.055 * SR)
    th_bp = Biquad()
    th_bp.set_bandpass(1350.0, 0.9)
    th_buf = th_bp.process_buffer(pink_noise(th_n, rng))
    for i in range(th_n):
        th_buf[i] *= math.exp(-(i / SR) * 75.0)
    mix_mono(L, R, th_buf, gain=0.95, pan=0.0)

    # 2) Sharp urgent energy-armor / glass segment fracture (10 staggered cracks wide)
    for k in range(10):
        off = int((k * rng.uniform(0.006, 0.019)) * SR)
        seg = min(n - off, int(rng.uniform(0.045, 0.11) * SR))
        if seg <= 16:
            continue
        freq = rng.uniform(2600.0, 8200.0)
        crack = fm_voice(seg, freq, [(1.414, rng.uniform(1.6, 3.0), 0.015)], rng.uniform(0.018, 0.036), 0.12)
        bp = Biquad()
        bp.set_bandpass(freq, 2.0)
        grit = bp.process_buffer(white_noise(min(seg, int(0.014 * SR)), rng))
        for i in range(len(grit)):
            grit[i] *= math.exp(-(i / SR) * 280.0)
        pan = rng.uniform(-0.90, 0.90)
        mix_mono(L, R, crack, gain=rng.uniform(0.28, 0.44), pan=pan, offset=off)
        mix_mono(L, R, grit, gain=rng.uniform(0.55, 0.85), pan=pan, offset=off)

    # 3) Tight falling power-down groan emphasizing lost Overdrive tier
    gr_off = int(0.020 * SR)
    gr_n = n - gr_off
    phase = 0.0
    groan = [0.0] * gr_n
    for i in range(gr_n):
        t = i / SR
        f = exp_lerp(255.0 * det, 86.0 * det, clamp(t / 0.24, 0.0, 1.0))
        phase += TWO_PI * f / SR
        raw = math.sin(phase + 1.2 * math.sin(phase * 1.5))
        env = math.sin(min(1.0, t / 0.014) * math.pi * 0.5) * math.exp(-t * 8.5)
        groan[i] = asym_tanh(raw, 2.0, 0.1) * env
    gr_sw = sweep_filter(groan, "lowpass", lambda u: exp_lerp(1800.0, 320.0, u), q=1.5, block=16)
    mix_mono(L, R, gr_sw, gain=0.50, pan=0.0, offset=gr_off)

    L, R = parallel_multiband_saturate(L, R, drive=2.6, mix=0.36)
    L, R = apply_eq_stereo(L, R, [("peak", 4200.0, 1.0, 4.5), ("highshelf", 7200.0, 0.9, 3.0), ("lowshelf", 130.0, 0.9, -2.0)])
    L, R = apply_arena_room(L, R, mix=0.14, damp=0.40)
    return master_stereo(L, R, target_peak_dbfs=-0.8, attack_guard_ms=0.2, tail_fade_ms=70.0, limiter_drive=1.38)


def synth_bullet_hit(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Ultra-tight, meaty kinetic hitmarker thwack with razor carapace snap."""
    rng = random.Random(seed)
    dur = 0.080
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.94, 1.07)

    # 1) Punchy body thud (0-24 ms)
    thud = exp_pitch_drop(n, 265.0 * det, 88.0 * det, 0.008, 0.015, 0.15, sat_drive=2.1)
    mix_mono(L, R, thud, gain=0.66, pan=0.0)

    # 2) Sharp carapace tick/snap (2.8-6.5 kHz) so gunfire cuts through mixes
    sn_n = int(0.026 * SR)
    sn_bp = Biquad()
    sn_bp.set_bandpass(rng.uniform(3600.0, 5600.0), 1.4)
    sn = sn_bp.process_buffer(white_noise(sn_n, rng))
    for i in range(sn_n):
        sn[i] *= math.exp(-(i / SR) * 260.0)
    mix_mono(L, R, sn, gain=1.35, pan=rng.uniform(-0.15, 0.15))

    # 3) Micro metallic bite
    bite = fm_voice(int(0.042 * SR), 1920.0 * det, [(1.62, 1.8, 0.006)], 0.010, 0.12)
    mix_mono(L, R, bite, gain=0.38, pan=rng.uniform(-0.2, 0.2))

    L, R = parallel_multiband_saturate(L, R, drive=2.2, mix=0.32)
    L, R = apply_eq_stereo(L, R, [("peak", 4200.0, 1.0, 4.5), ("lowshelf", 180.0, 0.9, -2.0)])
    L, R = apply_arena_room(L, R, mix=0.04, damp=0.45)
    return master_stereo(L, R, target_peak_dbfs=-2.5, attack_guard_ms=0.15, tail_fade_ms=22.0, limiter_drive=1.25)


def synth_explosion(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Massive subterranean volatile canister blast with sharp crack & debris."""
    rng = random.Random(seed)
    dur = 0.80
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.95, 1.05)

    # 1) Tiny 6 ms pre-blast ignition crunch
    ig_n = int(0.009 * SR)
    ig_hp = Biquad()
    ig_hp.set_highpass(2200.0, 0.9)
    ig_f = ig_hp.process_buffer(white_noise(ig_n, rng))
    for i in range(ig_n):
        ig_f[i] *= (i / max(1, ig_n - 1)) * 0.75
    mix_mono(L, R, ig_f, gain=0.80, pan=0.0)

    # Supersonic detonation crack (6 ms offset) — much sharper presence
    det_off = int(0.006 * SR)
    cr_n = int(0.055 * SR)
    cr_bp = Biquad()
    cr_bp.set_bandpass(3600.0 * det, 0.72)
    cr = cr_bp.process_buffer(white_noise(cr_n, rng))
    for i in range(cr_n):
        cr[i] *= math.exp(-(i / SR) * 145.0)
    mix_mono(L, R, cr, gain=1.65, pan=0.0, offset=det_off)
    cr_low = exp_pitch_drop(int(0.065 * SR), 460.0 * det, 92.0, 0.010, 0.022, 0.12, sat_drive=3.2)
    mix_mono(L, R, cr_low, gain=0.82, pan=0.0, offset=det_off)

    # 2) Heavy saturated sub-boom (10 ms offset)
    sub_off = int(0.010 * SR)
    sub = exp_pitch_drop(n - sub_off, 152.0 * det, 29.0, 0.062, 0.22, 0.8, sat_drive=2.8, harmonic2=0.28)
    mix_mono(L, R, sub, gain=0.84, pan=0.0, offset=sub_off)

    # 3) Billowing gritty fire/concussion roar (brighter sweep for mobile speakers)
    ro_off = int(0.012 * SR)
    ro_n = n - ro_off
    ro_l_src = [0.65 * p + 0.35 * b for p, b in zip(pink_noise(ro_n, rng), brown_noise(ro_n, rng))]
    ro_r_src = [0.65 * p + 0.35 * b for p, b in zip(pink_noise(ro_n, rng), brown_noise(ro_n, rng))]
    ro_l = sweep_filter(ro_l_src, "lowpass", lambda u: exp_lerp(3600.0 * det, 165.0, u ** 0.65), q=1.5, block=16)
    ro_r = sweep_filter(ro_r_src, "lowpass", lambda u: exp_lerp(3350.0 * det, 180.0, u ** 0.65), q=1.5, block=16)
    for i in range(ro_n):
        t = i / SR
        env = math.sin(min(1.0, t / 0.012) * math.pi * 0.5) * math.exp(-t * 4.5)
        ro_l[i] *= env
        ro_r[i] *= env
    mix_stereo(L, R, ro_l, ro_r, gain=1.18, offset=ro_off)

    # 4) Brighter cascading subterranean debris ticks
    for k in range(20):
        off = int(rng.uniform(0.045, 0.62) * SR)
        seg = min(n - off, int(rng.uniform(0.014, 0.046) * SR))
        if seg <= 12:
            continue
        bp = Biquad()
        bp.set_bandpass(rng.uniform(1200.0, 5200.0), rng.uniform(1.6, 3.2))
        deb = bp.process_buffer(white_noise(seg, rng))
        decay = rng.uniform(85.0, 210.0)
        for i in range(seg):
            deb[i] *= math.exp(-(i / SR) * decay)
        amp = rng.uniform(0.28, 0.62) * math.exp(-(off / SR) * 2.6)
        mix_mono(L, R, deb, gain=amp, pan=rng.uniform(-0.92, 0.92), offset=off)

    L, R = parallel_multiband_saturate(L, R, drive=3.0, mix=0.42)
    L, R = apply_eq_stereo(L, R, [("peak", 2400.0, 0.85, 4.0), ("highshelf", 5200.0, 0.85, 3.5), ("lowshelf", 110.0, 0.9, -2.0)])
    L, R = apply_arena_room(L, R, mix=0.22, damp=0.44)
    return master_stereo(L, R, target_peak_dbfs=-0.4, attack_guard_ms=0.2, tail_fade_ms=95.0, limiter_drive=1.48)


def synth_cover_shatter(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Destructible slate/masonry pillar collapse: crisp fracture + tumbling stone clacks."""
    rng = random.Random(seed)
    dur = 0.44
    n = int(dur * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.95, 1.05)

    # 1) Trimmed structural thud (distinctly lighter than explosive canister)
    thud = exp_pitch_drop(int(0.11 * SR), 205.0 * det, 62.0 * det, 0.020, 0.040, 0.2, sat_drive=2.2)
    mix_mono(L, R, thud, gain=0.58, pan=0.0)

    # Sharp slate/ceramic fracture crack (1.4-5.5 kHz)
    fr_n = int(0.060 * SR)
    fr_bp = Biquad()
    fr_bp.set_bandpass(2850.0 * det, 0.85)
    fr = fr_bp.process_buffer(white_noise(fr_n, rng))
    for i in range(fr_n):
        fr[i] *= math.exp(-(i / SR) * 115.0)
    mix_mono(L, R, fr, gain=1.45, pan=0.0)

    # 2) Subtle dry dust crumble
    rum_lp = Biquad()
    rum_lp.set_lowpass(360.0, 0.85)
    rum = rum_lp.process_buffer(brown_noise(n, rng))
    for i in range(n):
        t = i / SR
        rum[i] *= math.sin(min(1.0, t / 0.012) * math.pi * 0.5) * math.exp(-t * 7.8)
    mix_mono(L, R, rum, gain=0.32, pan=0.0)

    # 3) 14 staggered crisp tumbling slate/concrete shard clacks across stereo field
    for k in range(14):
        off = int((0.016 + k * rng.uniform(0.014, 0.028)) * SR)
        if off >= n - 64:
            continue
        seg = min(n - off, int(rng.uniform(0.020, 0.060) * SR))
        cf = rng.uniform(1150.0, 5200.0)
        bp = Biquad()
        bp.set_bandpass(cf, rng.uniform(2.2, 4.2))
        cl = bp.process_buffer(white_noise(seg, rng))
        dec = rng.uniform(85.0, 185.0)
        for i in range(seg):
            cl[i] *= math.exp(-(i / SR) * dec)
        tap = exp_pitch_drop(min(seg, int(0.030 * SR)), cf * 0.62, cf * 0.58, 0.008, 0.012, 0.1)
        amp = rng.uniform(0.42, 0.82) * math.exp(-(off / SR) * 2.8)
        pan = rng.uniform(-0.90, 0.90)
        mix_mono(L, R, cl, gain=amp, pan=pan, offset=off)
        mix_mono(L, R, tap, gain=amp * 0.36, pan=pan, offset=off)

    L, R = parallel_multiband_saturate(L, R, drive=2.3, mix=0.34)
    L, R = apply_eq_stereo(L, R, [("peak", 2900.0, 0.95, 5.0), ("highshelf", 5400.0, 0.85, 3.5), ("lowshelf", 160.0, 0.9, -4.5)])
    L, R = apply_arena_room(L, R, mix=0.16, damp=0.40)
    return master_stereo(L, R, target_peak_dbfs=-1.4, attack_guard_ms=0.2, tail_fade_ms=72.0, limiter_drive=1.32)


def synth_telegraph_pouncer(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Rising predatory shriek that peaks exactly when the 0.55s coil releases."""
    rng = random.Random(seed)
    n = int(0.55 * SR)
    L, R = new_stereo(n)
    det = rng.uniform(0.96, 1.05)
    phase = 0.0
    buf = [0.0] * n
    for i in range(n):
        t = i / n
        freq = exp_lerp(620.0, 2350.0, t * t) * det * (1.0 + 0.03 * math.sin(TWO_PI * 31.0 * i / SR))
        phase += TWO_PI * freq / SR
        buf[i] = asym_tanh(math.sin(phase + 1.6 * math.sin(phase * 1.5)), 2.2) * (0.15 + 0.85 * t * t)
    mix_mono(L, R, buf, gain=0.7, pan=0.0)
    return master_stereo(L, R, target_peak_dbfs=-5.0, tail_fade_ms=14.0)


def synth_telegraph_spitter(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Wet bubbling charge: accelerating blips over a swelling low gurgle (0.6s)."""
    rng = random.Random(seed)
    n = int(0.60 * SR)
    L, R = new_stereo(n)
    buf = [0.0] * n
    phase = 0.0
    bubble = 0.0
    for i in range(n):
        t = i / n
        bubble += exp_lerp(9.0, 30.0, t) / SR
        frac = bubble % 1.0
        phase += TWO_PI * (190.0 + 420.0 * t + 520.0 * frac) / SR
        buf[i] = math.sin(phase) * math.exp(-frac * 4.0) * (0.3 + 0.7 * t)
    mix_mono(L, R, buf, gain=0.8, pan=0.0)
    hiss = pink_noise(n, rng)
    for i in range(n):
        hiss[i] *= 0.35 * (i / n) ** 2
    mix_mono(L, R, hiss, gain=0.5, pan=rng.uniform(-0.2, 0.2))
    return master_stereo(L, R, target_peak_dbfs=-6.0, tail_fade_ms=20.0)


def synth_telegraph_bulwark(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Heavy servo growl winding up under a 0.6s ground slam."""
    rng = random.Random(seed)
    n = int(0.60 * SR)
    L, R = new_stereo(n)
    buf = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / n
        phase += TWO_PI * exp_lerp(58.0, 128.0, t) / SR
        saw = sum(math.sin(phase * k) / k for k in range(1, 9))
        buf[i] = asym_tanh(saw * (0.7 + 0.3 * math.sin(TWO_PI * 24.0 * i / SR)), 2.6) * (0.25 + 0.75 * t)
    mix_mono(L, R, buf, gain=0.8, pan=0.0)
    return master_stereo(L, R, target_peak_dbfs=-4.5, tail_fade_ms=18.0)


def synth_armor_deflect(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Short ricochet ping that tells the player a shot did nothing."""
    rng = random.Random(seed)
    n = int(0.16 * SR)
    L, R = new_stereo(n)
    base = rng.uniform(2300.0, 2900.0)
    buf = [0.0] * n
    for i in range(n):
        s = i / SR
        buf[i] = sum(
            math.sin(TWO_PI * base * ratio * (1.0 - 0.5 * s) * s) * amp * math.exp(-s * decay)
            for ratio, amp, decay in ((1.0, 0.6, 26.0), (1.51, 0.35, 38.0), (2.37, 0.22, 55.0))
        )
    mix_mono(L, R, buf, gain=0.8, pan=rng.uniform(-0.2, 0.2))
    return master_stereo(L, R, target_peak_dbfs=-6.0, tail_fade_ms=20.0)


def synth_chain_arc(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Dry electric snap with a jittering buzz tail."""
    rng = random.Random(seed)
    n = int(0.18 * SR)
    L, R = new_stereo(n)
    buf = [0.0] * n
    phase = 0.0
    freq = 1400.0
    for i in range(n):
        if i % 90 == 0:
            freq = rng.uniform(500.0, 3800.0)
        phase += TWO_PI * freq / SR
        env = math.exp(-(i / SR) * 22.0)
        buf[i] = (0.6 if math.sin(phase) > 0.0 else -0.6) * env + rng.uniform(-0.5, 0.5) * env * env
    mix_mono(L, R, buf, gain=0.7, pan=rng.uniform(-0.3, 0.3))
    return master_stereo(L, R, target_peak_dbfs=-7.0, tail_fade_ms=25.0)


def punch(n: int, rng: random.Random, high: float, low: float, sweep: float, decay: float, drive: float = 2.6, first: int = 0) -> List[float]:
    """Saturated pitch-drop hit. The drive adds overtones, so it still lands on phone speakers
    that cannot play the low note itself."""
    buf = [0.0] * n
    phase = 0.0
    for i in range(max(first, 0), n):
        t = (i - first) / SR
        phase += TWO_PI * (low + (high - low) * math.exp(-t * sweep)) / SR
        buf[i] = math.tanh(drive * math.sin(phase)) * math.exp(-t * decay)
        buf[i] += rng.uniform(-0.9, 0.9) * math.exp(-t * 170.0)
    return buf


def bell(n: int, freq: float, decay: float, first: int = 0, index: float = 1.6, ratio: float = 2.76) -> List[float]:
    """Struck FM tone whose brightness fades before the note does."""
    buf = [0.0] * n
    for i in range(max(first, 0), n):
        t = (i - first) / SR
        mod = index * math.exp(-t * decay * 2.2) * math.sin(TWO_PI * freq * ratio * t)
        buf[i] = math.sin(TWO_PI * freq * t + mod) * math.exp(-t * decay)
    return buf


def crackle(n: int, rng: random.Random, rate: float, decay: float, first: int = 0) -> List[float]:
    """Dry random snaps that thin out over time."""
    buf = [0.0] * n
    level = 0.0
    for i in range(max(first, 0), n):
        t = (i - first) / SR
        if rng.random() < rate * math.exp(-t * decay):
            level = rng.uniform(0.5, 1.0)
        level *= 0.975
        buf[i] = rng.uniform(-1.0, 1.0) * level
    return buf


def whoosh(n: int, rng: random.Random, length: float, peak: float, low_cut: float, high_cut: float) -> List[float]:
    """Noise whose filter opens toward `peak` (0 to 1 of the length) and closes again."""
    buf = [0.0] * n
    low = 0.0
    lower = 0.0
    count = min(int(length * SR), n)
    for i in range(count):
        t = i / count
        swell = (t / peak) ** 1.6 if t < peak else ((1.0 - t) / (1.0 - peak)) ** 1.8
        cut = low_cut + (high_cut - low_cut) * swell
        low += cut * (rng.uniform(-1.0, 1.0) - low)
        lower += 0.02 * (low - lower)
        buf[i] = (low - lower) * swell * 2.4
    return buf


def finish(L: List[float], R: List[float], peak: float, tail: float, room: float = 0.2, drive: float = 1.5) -> Tuple[List[float], List[float]]:
    L, R = apply_arena_room(L, R, mix=room)
    return master_stereo(L, R, target_peak_dbfs=peak, tail_fade_ms=tail, limiter_drive=drive)


def synth_cryo_nova(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A deep slam, a blast of cold air, then a whole sheet of ice ringing as it locks."""
    rng = random.Random(seed)
    n = int(0.95 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 420.0, 62.0, 26.0, 8.0), gain=0.75, pan=0.0)
    mix_mono(L, R, whoosh(n, rng, 0.55, 0.16, 0.1, 0.75), gain=0.55, pan=0.0)
    for k, freq in enumerate((D5, A5, D6, E6, D6 * 1.5, A5 * 2.0 * 1.5, D6 * 2.0)):
        first = int((0.03 + 0.022 * k) * SR)
        mix_mono(L, R, bell(n, freq, 4.5 + k * 0.7, first, 2.2, 3.53), gain=0.24, pan=(-0.7 if k % 2 else 0.7) * (k / 6.0))
    mix_mono(L, R, crackle(n, rng, 0.006, 7.0, int(0.1 * SR)), gain=0.3, pan=0.0)
    return finish(L, R, -2.0, 140.0, 0.3)


def synth_split_shot(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A snap, then two bright pings ricochet apart left and right."""
    rng = random.Random(seed)
    n = int(0.34 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 900.0, 190.0, 70.0, 34.0), gain=0.6, pan=0.0)
    for start, pan, base in ((0.0, -0.8, D6 * 1.5), (0.03, 0.8, D6 * 2.0)):
        first = int(start * SR)
        buf = [0.0] * n
        phase = 0.0
        for i in range(first, n):
            t = (i - first) / SR
            phase += TWO_PI * base * (1.0 + 0.7 * math.exp(-t * 45.0)) / SR
            buf[i] = (math.sin(phase) + 0.45 * math.sin(phase * 2.76)) * math.exp(-t * 17.0)
        mix_mono(L, R, buf, gain=0.45, pan=pan)
    return finish(L, R, -6.0, 50.0)


def synth_fire_jump(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A fireball catching: a chesty whump, a roar that opens up, and dry crackles."""
    rng = random.Random(seed)
    n = int(0.5 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 260.0, 88.0, 20.0, 13.0, 2.0), gain=0.7, pan=0.0)
    mix_mono(L, R, whoosh(n, rng, 0.42, 0.28, 0.05, 0.42), gain=0.95, pan=rng.uniform(-0.3, 0.3))
    mix_mono(L, R, crackle(n, rng, 0.005, 5.0, int(0.05 * SR)), gain=0.5, pan=rng.uniform(-0.5, 0.5))
    return finish(L, R, -5.5, 70.0)


def synth_thunderclap(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A ripping triple crack, a body slam under it, then a long rolling tail."""
    rng = random.Random(seed)
    n = int(1.35 * SR)
    L, R = new_stereo(n)
    for start, gain, pan in ((0.0, 1.0, 0.0), (0.032, 0.7, -0.6), (0.071, 0.55, 0.6)):
        first = int(start * SR)
        buf = [0.0] * n
        for i in range(first, n):
            t = (i - first) / SR
            buf[i] = math.tanh(3.0 * rng.uniform(-1.0, 1.0)) * math.exp(-t * 42.0)
        mix_mono(L, R, buf, gain=0.6 * gain, pan=pan)
    mix_mono(L, R, punch(n, rng, 520.0, 46.0, 15.0, 4.6, 3.4), gain=0.95, pan=0.0)
    for pan in (-0.7, 0.7):
        roll = [0.0] * n
        low = 0.0
        wobble = rng.uniform(7.0, 13.0)
        for i in range(n):
            t = i / SR
            low += 0.05 * (rng.uniform(-1.0, 1.0) - low)
            roll[i] = low * 4.0 * math.exp(-t * 2.9) * (0.6 + 0.4 * math.sin(TWO_PI * wobble * t))
        mix_mono(L, R, roll, gain=0.5, pan=pan)
    return finish(L, R, -1.0, 220.0, 0.3, 2.0)


def synth_well_open(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Everything is sucked inward: rising growl and air, then a dead stop before the burst."""
    rng = random.Random(seed)
    n = int(0.5 * SR)
    L, R = new_stereo(n)
    for detune, pan in ((1.0, 0.0), (1.012, -0.8), (0.988, 0.8)):
        buf = [0.0] * n
        phase = 0.0
        for i in range(n):
            t = i / n
            phase += TWO_PI * exp_lerp(73.4, 587.3, t * t) * detune / SR
            pulse = 0.65 + 0.35 * math.sin(TWO_PI * (6.0 + 34.0 * t) * i / SR)
            buf[i] = math.tanh(2.4 * math.sin(phase + 1.6 * math.sin(phase * 0.5))) * t ** 1.5 * pulse
        mix_mono(L, R, buf, gain=0.42, pan=pan)
    mix_mono(L, R, whoosh(n, rng, 0.5, 0.96, 0.02, 0.6), gain=0.7, pan=0.0)
    return master_stereo(L, R, target_peak_dbfs=-3.5, tail_fade_ms=8.0, limiter_drive=1.5)


def synth_well_burst(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """The biggest hit in the game: slap, falling body, and a dark fifth hanging after it."""
    rng = random.Random(seed)
    n = int(1.25 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 760.0, 41.0, 13.0, 3.8, 4.0), gain=1.0, pan=0.0)
    mix_mono(L, R, whoosh(n, rng, 0.8, 0.05, 0.03, 0.8), gain=0.7, pan=0.0)
    for freq, pan in ((D3, 0.0), (A3, -0.5), (D4, 0.5)):
        mix_mono(L, R, bell(n, freq, 3.4, 0, 2.6, 0.5), gain=0.28, pan=pan)
    mix_mono(L, R, crackle(n, rng, 0.004, 4.0, int(0.06 * SR)), gain=0.4, pan=0.0)
    return finish(L, R, -0.8, 200.0, 0.32, 2.2)


def synth_ice_shatter(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A thick pane breaking: knock, glass crack, then splinters raining down both sides."""
    rng = random.Random(seed)
    n = int(0.55 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 620.0, 150.0, 48.0, 24.0), gain=0.65, pan=0.0)
    crack = [rng.uniform(-1.0, 1.0) * math.exp(-(i / SR) * 75.0) for i in range(n)]
    mix_mono(L, R, crack, gain=0.7, pan=0.0)
    for k in range(13):
        first = int((0.006 + 0.24 * (k / 13.0) ** 1.4 + rng.uniform(0.0, 0.02)) * SR)
        freq = rng.choice((D6, E6, D6 * 1.5, D6 * 2.0, E6 * 2.0, D6 * 3.0)) * rng.uniform(0.985, 1.015)
        mix_mono(L, R, bell(n, freq, rng.uniform(17.0, 34.0), first, 1.8, 3.53), gain=0.32 * (1.0 - 0.5 * k / 13.0), pan=rng.uniform(-0.9, 0.9))
    return finish(L, R, -4.5, 70.0)


def synth_shrapnel(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A shotgun thump that sprays ringing metal outward."""
    rng = random.Random(seed)
    n = int(0.36 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 480.0, 96.0, 40.0, 19.0, 3.2), gain=0.95, pan=0.0)
    blast = [rng.uniform(-1.0, 1.0) * math.exp(-(i / SR) * 48.0) for i in range(n)]
    mix_mono(L, R, blast, gain=0.4, pan=0.0)
    for k in range(6):
        first = int((0.01 + 0.02 * k + rng.uniform(0.0, 0.008)) * SR)
        mix_mono(L, R, bell(n, rng.uniform(1500.0, 3400.0), 40.0, first, 2.6, 1.41), gain=0.32, pan=(-0.85 if k % 2 else 0.85))
    return finish(L, R, -5.0, 50.0)


def synth_volatile_blast(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Fat, short explosion with a hard front, built to be heard many times in a row."""
    rng = random.Random(seed)
    n = int(0.55 * SR)
    L, R = new_stereo(n)
    mix_mono(L, R, punch(n, rng, 560.0, 70.0, 24.0, 10.5, 3.6), gain=1.0, pan=0.0)
    mix_mono(L, R, whoosh(n, rng, 0.45, 0.05, 0.04, 0.55), gain=0.85, pan=rng.uniform(-0.2, 0.2))
    mix_mono(L, R, crackle(n, rng, 0.006, 8.0, int(0.04 * SR)), gain=0.5, pan=rng.uniform(-0.4, 0.4))
    return finish(L, R, -3.5, 80.0, 0.24, 2.0)


def synth_wire_zap(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """A plucked power cable: a tight electric twang with a spark on the front."""
    rng = random.Random(seed)
    n = int(0.28 * SR)
    L, R = new_stereo(n)
    buf = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        phase += TWO_PI * (D4 * (1.0 + 1.6 * math.exp(-t * 60.0)) + 9.0 * math.sin(TWO_PI * 38.0 * t)) / SR
        bright = 1.0 + 7.0 * math.exp(-t * 22.0)
        buf[i] = math.tanh(bright * math.sin(phase)) * math.exp(-t * 15.0)
    mix_mono(L, R, buf, gain=0.5, pan=0.0)
    mix_mono(L, R, crackle(n, rng, 0.03, 26.0), gain=0.6, pan=rng.uniform(-0.6, 0.6))
    mix_mono(L, R, bell(n, D6 * 2.0, 32.0, 0, 2.4, 1.41), gain=0.22, pan=rng.uniform(-0.6, 0.6))
    return finish(L, R, -6.5, 40.0)


def synth_overclock_install(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Parts fly in and lock: suction, two latches, then a slam with a power chord on top."""
    rng = random.Random(seed)
    n = int(1.3 * SR)
    L, R = new_stereo(n)
    lock = 0.2
    at = int(lock * SR)
    mix_mono(L, R, whoosh(n, rng, lock, 0.97, 0.02, 0.7), gain=0.7, pan=0.0)
    for start, pan in ((0.1, -0.7), (0.15, 0.7)):
        mix_mono(L, R, bell(n, 1900.0, 70.0, int(start * SR), 3.0, 1.41), gain=0.4, pan=pan)
    mix_mono(L, R, punch(n, rng, 620.0, 55.0, 17.0, 6.0, 3.6, at), gain=0.95, pan=0.0)
    for k, (freq, pan) in enumerate(((D4, 0.0), (A3 * 2.0, -0.5), (D5, 0.5), (A5, -0.3), (D6, 0.3))):
        mix_mono(L, R, bell(n, freq, 3.0 + 0.6 * k, at, 2.4, 1.0), gain=0.3, pan=pan)
    return finish(L, R, -1.5, 220.0, 0.28, 1.8)


def synth_fusion(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Two tones race together, collide into one huge chord, then a run climbs out of it."""
    rng = random.Random(seed)
    n = int(1.9 * SR)
    L, R = new_stereo(n)
    lock = 0.3
    at = int(lock * SR)
    for start, pan in ((D3 * 0.5, -0.9), (D5, 0.9)):
        buf = [0.0] * n
        phase = 0.0
        for i in range(at):
            t = i / at
            phase += TWO_PI * exp_lerp(start, D4, t * t) / SR
            buf[i] = math.tanh(2.6 * math.sin(phase)) * t ** 1.4
        mix_mono(L, R, buf, gain=0.45, pan=pan)
    mix_mono(L, R, whoosh(n, rng, lock, 0.97, 0.02, 0.8), gain=0.6, pan=0.0)
    mix_mono(L, R, punch(n, rng, 820.0, 44.0, 13.0, 3.6, 4.0, at), gain=1.0, pan=0.0)
    for k, (freq, pan) in enumerate(((D3, 0.0), (D4, -0.3), (A3 * 2.0, 0.3), (D5, -0.6), (A5, 0.6))):
        mix_mono(L, R, bell(n, freq, 2.0 + 0.4 * k, at, 2.8, 1.0), gain=0.32, pan=pan)
    for k, semi in enumerate((0, 3, 5, 7, 12)):
        first = at + int((0.16 + 0.07 * k) * SR)
        mix_mono(L, R, bell(n, D5 * 2.0 ** (semi / 12.0), 6.0, first, 1.4, 2.0), gain=0.26, pan=(-0.6 if k % 2 else 0.6))
    return finish(L, R, -0.8, 320.0, 0.3, 2.0)


def synth_chain_tier(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Reward hit for a long chain: a three-note climb landing on a hard drum."""
    rng = random.Random(seed)
    n = int(0.95 * SR)
    L, R = new_stereo(n)
    for k, semi in enumerate((0, 7, 12)):
        first = int(0.055 * k * SR)
        decay = 15.0 if k < 2 else 4.0
        for freq, pan in ((D5, -0.4), (D5 * 2.0, 0.4)):
            mix_mono(L, R, bell(n, freq * 2.0 ** (semi / 12.0), decay, first, 2.2, 1.0), gain=0.34, pan=pan)
    mix_mono(L, R, punch(n, rng, 540.0, 66.0, 20.0, 7.0, 3.2, int(0.11 * SR)), gain=0.9, pan=0.0)
    return finish(L, R, -2.0, 170.0, 0.26, 1.7)


def synth_portal_open(seed: int, var_idx: int) -> Tuple[List[float], List[float]]:
    """Rising open-fifth swell announcing the descent."""
    rng = random.Random(seed)
    n = int(0.95 * SR)
    L, R = new_stereo(n)
    for ratio, pan in ((1.0, 0.0), (1.5, -0.4), (2.0, 0.4), (3.0, 0.0)):
        buf = [0.0] * n
        phase = 0.0
        for i in range(n):
            t = i / n
            phase += TWO_PI * 110.0 * ratio * exp_lerp(0.5, 1.0, min(t * 2.2, 1.0)) / SR
            buf[i] = math.sin(phase + 0.8 * math.sin(phase * 2.0)) * math.sin(math.pi * t) ** 0.7
        mix_mono(L, R, buf, gain=0.34 / ratio ** 0.4, pan=pan)
    return master_stereo(L, R, target_peak_dbfs=-4.5, tail_fade_ms=90.0)


# ==============================================================================
# Manifest, Serialization & Acoustic QA
# ==============================================================================

MANIFEST: List[Tuple[str, Callable[[int, int], Tuple[List[float], List[float]]], int, int]] = [
    ("ammo_low",      synth_ammo_low,      2, 1501),
    ("reload_hit",    synth_reload_hit,    2, 2001),
    ("reload_miss",   synth_reload_miss,   2, 3001),
    ("reload_normal", synth_reload_normal, 2, 4001),
    ("kill_chime",    synth_kill_chime,    3, 5001),
    ("special_kill",  synth_special_kill,  2, 6001),
    ("player_hit",    synth_player_hit,    2, 7001),
    ("bullet_hit",    synth_bullet_hit,    3, 10001),
    ("explosion",     synth_explosion,     3, 11001),
    ("cover_shatter", synth_cover_shatter, 2, 12001),
    ("telegraph_pouncer", synth_telegraph_pouncer, 1, 14100),
    ("telegraph_spitter", synth_telegraph_spitter, 1, 14200),
    ("telegraph_bulwark", synth_telegraph_bulwark, 1, 14300),
    ("armor_deflect", synth_armor_deflect, 2, 14400),
    ("cryo_nova", synth_cryo_nova, 1, 15100),
    ("chain_arc", synth_chain_arc, 2, 15200),
    ("portal_open", synth_portal_open, 1, 15300),
    ("split_shot", synth_split_shot, 2, 15400),
    ("fire_jump", synth_fire_jump, 2, 15500),
    ("thunderclap", synth_thunderclap, 2, 15600),
    ("well_open", synth_well_open, 1, 15700),
    ("well_burst", synth_well_burst, 1, 15800),
    ("ice_shatter", synth_ice_shatter, 2, 15900),
    ("shrapnel", synth_shrapnel, 2, 16000),
    ("fusion", synth_fusion, 1, 16100),
    ("volatile_blast", synth_volatile_blast, 2, 16200),
    ("wire_zap", synth_wire_zap, 2, 16300),
    ("overclock_install", synth_overclock_install, 1, 16400),
    ("chain_tier", synth_chain_tier, 1, 16500),
]


def write_stereo_wav(path: Path, left: Sequence[float], right: Sequence[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    n = min(len(left), len(right))
    pcm = array.array("h", [0] * (n * 2))
    for i in range(n):
        pcm[i * 2] = int(clamp(left[i], -1.0, 1.0) * 32767.0)
        pcm[i * 2 + 1] = int(clamp(right[i], -1.0, 1.0) * 32767.0)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def dbfs(x: float) -> float:
    return 20.0 * math.log10(max(x, 1e-9))


def analyze_stereo(left: Sequence[float], right: Sequence[float]) -> dict:
    n = len(left)
    peak = 0.0
    sq_sum = 0.0
    dc_max = max(abs(sum(left) / max(1, n)), abs(sum(right) / max(1, n)))

    mono = [0.0] * n
    for i in range(n):
        l_s, r_s = left[i], right[i]
        al, ar = abs(l_s), abs(r_s)
        if al > peak:
            peak = al
        if ar > peak:
            peak = ar
        sq_sum += l_s * l_s + r_s * r_s
        mono[i] = 0.5 * (l_s + r_s)

    rms = math.sqrt(sq_sum / max(1, n * 2))
    peak_db = dbfs(peak)
    rms_db = dbfs(rms)
    crest_db = peak_db - rms_db

    tail_n = min(n, int(0.005 * SR))
    tail_peak = max(
        (max(abs(left[i]), abs(right[i])) for i in range(n - tail_n, n)),
        default=0.0,
    )
    tail_db = dbfs(tail_peak)

    def lp_energy(cut: float) -> float:
        flt = Biquad()
        flt.set_lowpass(cut, 0.7071)
        out = flt.process_buffer(mono)
        return sum(x * x for x in out)

    e_tot = max(1e-12, sum(x * x for x in mono))
    e_120 = min(e_tot, lp_energy(120.0))
    e_500 = min(e_tot, max(e_120, lp_energy(500.0)))
    e_2500 = min(e_tot, max(e_500, lp_energy(2500.0)))
    e_8000 = min(e_tot, max(e_2500, lp_energy(8000.0)))

    bands = (
        100.0 * e_120 / e_tot,
        100.0 * (e_500 - e_120) / e_tot,
        100.0 * (e_2500 - e_500) / e_tot,
        100.0 * (e_8000 - e_2500) / e_tot,
        100.0 * (e_tot - e_8000) / e_tot,
    )
    return {
        "dur_ms": 1000.0 * n / SR,
        "peak_db": peak_db,
        "rms_db": rms_db,
        "crest_db": crest_db,
        "dc": dc_max,
        "tail_db": tail_db,
        "bands": bands,
    }


def resample_linear_stereo(
    left: Sequence[float],
    right: Sequence[float],
    pitch_scale: float,
) -> Tuple[List[float], List[float]]:
    n_src = len(left)
    n_dst = max(1, int(n_src / pitch_scale))
    out_l = [0.0] * n_dst
    out_r = [0.0] * n_dst
    for i in range(n_dst):
        pos = i * pitch_scale
        idx = int(pos)
        if idx >= n_src - 1:
            out_l[i] = left[-1]
            out_r[i] = right[-1]
        else:
            frac = pos - idx
            out_l[i] = left[idx] * (1.0 - frac) + left[idx + 1] * frac
            out_r[i] = right[idx] * (1.0 - frac) + right[idx + 1] * frac
    return out_l, out_r


def build_audition_reel(reel_path: Path, samples_by_id: dict) -> None:
    gap_n = int(0.38 * SR)
    short_gap_n = int(0.11 * SR)
    reel_l: List[float] = []
    reel_r: List[float] = []

    def append_clip(l: Sequence[float], r: Sequence[float], post_gap: int) -> None:
        reel_l.extend(l)
        reel_r.extend(r)
        reel_l.extend([0.0] * post_gap)
        reel_r.extend([0.0] * post_gap)

    order = [
        "reload_hit",
        "reload_miss",
        "reload_normal",
        "kill_chime",
        "special_kill",
        "player_hit",
        "bullet_hit",
        "explosion",
        "cover_shatter",
    ]
    for sfx_id in order:
        l, r = samples_by_id[sfx_id]
        append_clip(l, r, gap_n)

    base_l, base_r = samples_by_id["kill_chime"]
    for step_i, semi in enumerate(PENTATONIC_DEMO_SEMITONES):
        pitch = 2.0 ** (semi / 12.0)
        pl, pr = resample_linear_stereo(base_l, base_r, pitch)
        post = short_gap_n if step_i < len(PENTATONIC_DEMO_SEMITONES) - 1 else gap_n
        append_clip(pl, pr, post)

    write_stereo_wav(reel_path, reel_l, reel_r)
    print(f"\nAudition reel written: {reel_path} ({len(reel_l) / SR:.2f}s, 44.1 kHz stereo)")


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Kinetic Descent SFX WAV bank.")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory for WAV files.")
    parser.add_argument("--reel", type=Path, default=None, help="Optional path for combined audition reel WAV.")
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    header = (
        f"{'File':<24} {'Dur':>6} {'Peak':>7} {'RMS':>7} {'Crest':>6} {'DC':>8} {'Tail':>7}  "
        f"{'Sub%':>5} {'Low%':>5} {'Mid%':>5} {'Pre%':>5} {'Air%':>5}"
    )
    print(header)
    print("-" * len(header))

    first_by_id: dict = {}
    total_files = 0
    for sfx_id, fn, count, base_seed in MANIFEST:
        for idx in range(count):
            seed = base_seed + idx * 137
            l_buf, r_buf = fn(seed, idx)
            fname = f"{sfx_id}_{idx + 1:02d}.wav"
            write_stereo_wav(out_dir / fname, l_buf, r_buf)
            if idx == 0:
                first_by_id[sfx_id] = (l_buf, r_buf)
            m = analyze_stereo(l_buf, r_buf)
            b = m["bands"]
            print(
                f"{fname:<24} {m['dur_ms']:>5.0f}m {m['peak_db']:>6.2f}d {m['rms_db']:>6.2f}d "
                f"{m['crest_db']:>5.1f}d {m['dc']:>8.5f} {m['tail_db']:>6.1f}d  "
                f"{b[0]:>5.1f} {b[1]:>5.1f} {b[2]:>5.1f} {b[3]:>5.1f} {b[4]:>5.1f}"
            )
            total_files += 1

    print(f"\nGenerated {total_files} stereo 44.1 kHz 16-bit WAV files in {out_dir}")
    if args.reel is not None:
        build_audition_reel(args.reel, first_by_id)


if __name__ == "__main__":
    main()
