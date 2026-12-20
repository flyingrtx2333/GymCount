# /// script
# dependencies = ["numpy>=2.0", "av>=14"]
# ///
"""uv run scripts/generate-companion-speech.py [--check]

Analyse final AACs, including edits, speed changes and pauses. Each 20 ms
key is three unsigned bytes: jaw opening, rounding, spread. No microphone,
inference model or realtime FFT is required on the phone.
"""
import base64
import io
import json
import sys
from pathlib import Path

import av
import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "GymCount iOS"


def analyse(data):
    with av.open(io.BytesIO(data)) as media:
        stream = media.streams.audio[0]
        rate = stream.codec_context.sample_rate
        frames = [f.to_ndarray().mean(axis=0) for f in media.decode(stream)]
        samples = np.concatenate(frames)
        if stream.duration:
            samples = samples[:round(stream.duration * stream.time_base * rate)]
    # Centred Hann windows. AAC packet padding must not shift the lip attack.
    step = rate / 50
    centers = np.rint(np.arange(0, len(samples), step)).astype(int)
    size = round(step * 2)
    x = np.pad(samples, size // 2 + 1)
    windows = x[centers[:, None] + np.arange(size)] * np.hanning(size)
    spectrum = np.abs(np.fft.rfft(windows)) ** 2
    hz = np.fft.rfftfreq(size, 1 / rate)

    def band(lo, hi):
        return spectrum[:, (hz >= lo) & (hz < hi)].sum(axis=1)

    def smooth(a):
        return np.convolve(np.pad(a, 2), [0.06, 0.24, 0.4, 0.24, 0.06], 'valid')

    def unit(a):
        return np.clip(a, 0, 1)

    # Overall energy alone makes sibilants look like stressed vowels.
    # Estimate aperture from the lower formant band. Low/back vowels
    # narrow the corners, bright/front vowels pull them outwards.
    voice = band(120, 3600)
    total = voice + band(3600, 9500)
    ref = np.percentile(total, 94)
    if not np.isfinite(ref) or ref <= 0:
        raise ValueError("silent recording")
    active = unit((10 * np.log10(total / ref + 1e-9) + 32) / 27)
    voiced = unit(voice / (total + 1e-8))
    low = band(140, 550)
    mid = band(550, 1180)
    high = band(1650, 3300)
    aperture = np.sqrt(mid / (mid + low + 1e-8))
    brightness = np.log10((high + ref * 0.001) / (low + mid + ref * 0.001))
    power = active * np.sqrt(voiced)
    jaw = smooth(active * 0.17 + power * (0.22 + 0.55 * aperture))
    rounded = smooth(power * unit((-brightness - 0.9) / 1.55) * (1 - 0.56 * aperture))
    wide = smooth(power * unit((brightness + 1.35) / 1.35) * (1 - 0.4 * aperture))
    track = np.column_stack((jaw, rounded, wide))
    if len(track) < 3 or jaw.max() < 0.24:
        raise ValueError("no vowel energy")
    return base64.b64encode(np.rint(unit(track) * 255).astype('uint8').tobytes()).decode()


def main():
    tracks = {}
    for name in ["CompanionVoice-zh", "TrainingAudio-en", "TrainingAudio-ko",
                 "TrainingAudio-zh", "TrainingAudio-zh-xiaoy", "TrainingAudio-zh-feiyu"]:
        bank = json.loads((ROOT / (name + ".json")).read_text())
        if name.startswith("TrainingAudio"):
            coach = json.loads((ROOT / (name.replace("TrainingAudio", "TrainingCoach") + ".json")).read_text())
            bank = {**coach, **bank}
        tracks[name] = {}
        for key, value in bank.items():
            try:
                tracks[name][key] = analyse(base64.b64decode(value, validate=True))
            except Exception as error:
                raise ValueError(f"{name}/{key}") from error
        print(name, len(tracks[name]), flush=True)
    output = ROOT / "CompanionSpeech.json"
    text = json.dumps(tracks, sort_keys=True, indent=2) + "\n"
    if "--check" in sys.argv:
        if output.read_text() != text:
            raise SystemExit("Rebuild CompanionSpeech.json after editing the audio banks")
    else:
        output.write_text(text)


if __name__ == "__main__":
    main()
