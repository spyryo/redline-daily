"""Generates the placeholder sound effects in assets/audio/ (spec 18.1).

44.1 kHz mono 16-bit WAV, peak normalised to -6 dBFS. Standard library only:
    python tool/generate_placeholder_audio.py
Replace any file with a real sound of the same name; see assets/audio/README.md.
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')
PEAK = 10 ** (-6 / 20)  # -6 dBFS


def tone(freq, dur, wave_='square', start=0.0, gain=1.0, sweep=None):
    n = int(dur * RATE)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = freq if sweep is None else freq + (sweep - freq) * (i / max(1, n))
        phase += 2 * math.pi * f / RATE
        if wave_ == 'square':
            v = 1.0 if math.sin(phase) >= 0 else -1.0
        elif wave_ == 'saw':
            v = 2 * ((phase / (2 * math.pi)) % 1) - 1
        elif wave_ == 'noise':
            v = random.uniform(-1, 1)
        else:
            v = math.sin(phase)
        # 3 ms attack, exponential decay
        env = min(1.0, t / 0.003) * math.exp(-3.0 * t / max(dur, 1e-3))
        out.append(v * env * gain)
    return start, out


def mix(parts, total):
    buf = [0.0] * int(total * RATE)
    for start, samples in parts:
        o = int(start * RATE)
        for i, s in enumerate(samples):
            if o + i < len(buf):
                buf[o + i] += s
    peak = max(1e-9, max(abs(x) for x in buf))
    # fade the last 5 ms to avoid clicks
    fade = int(0.005 * RATE)
    for i in range(fade):
        buf[-1 - i] *= i / fade
    return [x / peak * PEAK for x in buf]


def write(name, samples):
    path = os.path.join(OUT, name)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(
            struct.pack('<h', int(max(-1, min(1, s)) * 32767)) for s in samples))
    print('wrote', name, f'{len(samples) / RATE * 1000:.0f} ms')


def main():
    random.seed(7)
    os.makedirs(OUT, exist_ok=True)
    S = [
        ('ui_click.wav', 0.04, [tone(2200, 0.03, 'square')]),
        ('ui_hover.wav', 0.02, [tone(3200, 0.015, 'sine', gain=0.4)]),
        ('toggle_on.wav', 0.06, [tone(900, 0.025), tone(1400, 0.03, start=0.028)]),
        ('toggle_off.wav', 0.06, [tone(1400, 0.025), tone(900, 0.03, start=0.028)]),
        ('habit_complete.wav', 0.22, [tone(80, 0.18, 'sine', gain=1.4),
                                      tone(880, 0.07), tone(1320, 0.12, start=0.07)]),
        ('count_inc.wav', 0.05, [tone(1600, 0.04, 'square', gain=0.7)]),
        ('task_complete.wav', 0.2, [tone(0, 0.03, 'noise', gain=0.8),
                                    tone(1100, 0.15, 'square', start=0.04)]),
        ('session_start.wav', 0.3, [tone(200, 0.3, 'saw', sweep=1400)]),
        ('phase_change.wav', 0.4, [tone(988, 0.18, 'sine'), tone(1319, 0.22, 'sine', start=0.18)]),
        ('timer_end.wav', 2.0, [tone(1760 if k % 2 == 0 else 1320, 0.12, 'square',
                                     start=k * 0.15, gain=1.0 - k / 16) for k in range(13)]),
        ('rank_up.wav', 1.2, [tone(55, 0.5, 'sine', gain=1.6), tone(0, 0.08, 'noise'),
                              tone(220, 1.1, 'saw', start=0.1, sweep=880, gain=0.7),
                              tone(330, 1.0, 'square', start=0.2, sweep=1320, gain=0.4)]),
        ('rank_down.wav', 0.7, [tone(300, 0.7, 'saw', sweep=60)]),
        ('error.wav', 0.15, [tone(110, 0.15, 'square'), tone(116, 0.15, 'square')]),
        ('glitch.wav', 0.12, [tone(0, 0.12, 'noise')]),
        ('boot.wav', 1.4, [tone(60, 1.3, 'sine', gain=0.8), tone(15000, 0.05, 'sine', start=1.2, gain=0.3)]),
    ]
    for name, total, parts in S:
        write(name, mix(parts, total))


if __name__ == '__main__':
    main()
