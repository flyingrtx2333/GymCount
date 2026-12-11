"""Render a GymCount cue manifest with the website's VoxCPM2 engine on xjs4080.

Use the website worker's Python environment, including its VoxCPM source
directory on PYTHONPATH. Pass the installed website worker directory,
a JSON object of cue IDs to Mandarin text, and a working directory for the WAVs.
An existing WAV is a completed cue. The website's GPU lock also covers this job.
"""

import argparse
import gc
import json
from pathlib import Path
import re
import sys
from uuid import uuid4


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("worker", type=Path)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--reference-wav", type=Path, help="Match the timbre of an approved 小Y training recording")
    args = parser.parse_args()
    sys.path.insert(0, str(args.worker))
    import engine
    import numpy as np
    import soundfile as sf

    if args.reference_wav:
        engine.VOICES["calm"] = {**engine.VOICES["calm"], "reference": args.reference_wav.resolve(strict=True)}

    args.output.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    if not all(re.fullmatch(r"[a-zA-Z0-9_-]+", key) for key in manifest):
        raise ValueError("Invalid cue ID")
    missing = [(key, text) for key, text in manifest.items() if not (args.output / f"{key}.wav").exists()]
    for offset in range(0, len(missing), 24):
        batch = missing[offset:offset + 24]
        job = dict(id=uuid4().hex, voice="calm", speed=1.04, pause=1.25,
                   direction="像在身旁陪练，清晰自然地说话。报数简短干脆，鼓励温暖有劲。",
                   script="\n\n".join(text for _, text in batch))
        if len(engine.dialogue_parts(job["script"])) != len(batch):
            raise ValueError("Expected one paragraph per cue")
        engine.locked_render(job)
        source = engine.ROOT / f"{job['id']}.wav"
        try:
            audio, rate = sf.read(source, dtype="float32")
            # The website inserts an exact digital-silence gap between paragraphs.
            quiet = np.abs(audio) < 1e-7
            changes = np.diff(np.r_[False, quiet, False].astype(np.int8))
            intervals = zip(np.flatnonzero(changes == 1), np.flatnonzero(changes == -1))
            gaps = [(a, b) for a, b in intervals if a and b < len(audio) and b - a >= rate * 1.2]
            if len(gaps) != len(batch) - 1:
                raise ValueError(f"Expected {len(batch) - 1} gaps, found {len(gaps)}")
            for (key, _), start, end in zip(batch, [0] + [b for _, b in gaps], [a for a, _ in gaps] + [len(audio)]):
                piece = engine.trim_edges(audio[start:end], rate, np)
                if len(piece) < rate * 0.12:
                    raise ValueError(f"Short cue: {key}")
                dest = args.output / f"{key}.wav"
                staging = dest.with_suffix(".partial.wav")
                sf.write(staging, piece, rate, subtype="PCM_24")
                staging.replace(dest)
        finally:
            source.unlink(missing_ok=True)
            # The service usually exits after one job. This process runs several;
            # return cached CUDA memory before the shared worker checks GPU load.
            import torch
            gc.collect()
            torch.cuda.empty_cache()
        print(f"Saved {offset + len(batch)}/{len(missing)}", flush=True)


if __name__ == "__main__":
    main()
