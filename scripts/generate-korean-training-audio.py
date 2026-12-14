"""Generate the Korean coaching pack; cache each completed clip for resumable renders."""

import argparse
import array
import base64
import json
import re
import runpy
import subprocess
import time
from pathlib import Path
from types import SimpleNamespace


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("provider", type=Path)
    parser.add_argument("cache", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    generator = runpy.run_path(str(root / "scripts/generate-training-audio.py"))
    provider = runpy.run_path(str(args.provider))
    tts = provider["minimax_tts"]
    tts.__globals__.update(
        MINIMAX_BASE_URL="https://api.minimaxi.com/v1/t2a_v2",
        MINIMAX_MODEL="speech-02-hd",
    )
    key, group, _ = provider["load_minimax_secret"]()
    options = SimpleNamespace(
        voice_id="Korean_CalmLady", speed=1.03, pitch=0, emotion="neutral"
    )
    folder = root / "GymCount iOS"
    strings = dict(
        re.findall(
            r'^"([^"]+)" = "([^"]+)";',
            (folder / "ko.lproj/Localizable.strings").read_text(),
            re.MULTILINE,
        )
    )
    units = ["", "하나", "둘", "셋", "넷", "다섯", "여섯", "일곱", "여덟", "아홉"]
    tens = ["", "열", "스물", "서른", "마흔", "쉰", "예순", "일흔", "여든", "아흔"]
    motion = {
        ex: strings.get(zh) or strings.get(ex)
        for ex, (zh, _) in generator["EXERCISES"].items()
    }
    motion.update(
        hammer_curl="해머 컬", bulgarian_split_squat="덤벨 불가리안 스플릿 스쿼트"
    )
    phrases = {}
    for cue, zh in generator["phrases"](True):
        if cue in generator["KEYS"]:
            phrases[cue] = strings[zh]
            continue
        role, value = cue.split("-", 1)
        if role in ("begin", "exercise", "completed"):
            name = motion[value]
            assert name, value
            phrases[cue] = (
                name + {"begin": " 시작.", "exercise": ".", "completed": " 완료."}[role]
            )
        elif role in ("count", "reps", "finish", "group") and value.isdigit():
            n = int(value)
            if role == "count":
                phrases[cue] = tens[n // 10] + units[n % 10] + "."
            else:
                phrases[cue] = {
                    "reps": f"{n}회.",
                    "finish": f"운동 종료. 총 {n}회.",
                    "group": f"{n}세트.",
                }[role]
    phrases.update(
        {f"number-{i}": word for i, word in enumerate("영일이삼사오육칠팔구")}
    )
    phrases.update(
        {
            "number-ten": "십",
            "number-hundred": "백",
            "number-thousand": "천",
            "number-wan": "만",
            "rep-unit": "회",
            "set-unit": "세트",
            "finish-prefix": "운동 종료.",
        }
    )
    catalog = json.loads((folder / "TrainingCoach.json").read_text())
    phrases.update({"coach-" + k: line["ko"] for k, line in catalog["lines"].items()})
    args.cache.mkdir(parents=True, exist_ok=True)

    def render(batch):
        raw = args.cache / "session.mp3"
        script = "<#1.20#>".join(text.rstrip(".!?") + "." for _, text in batch)
        for attempt in range(5):
            try:
                tts(script, raw, options, key, group)
                break
            except RuntimeError as exc:
                if "rate limit" not in str(exc) or attempt == 4:
                    raise
                time.sleep(35)
        pcm = array.array("f")
        pcm.frombytes(
            subprocess.check_output(
                [
                    "ffmpeg",
                    "-v",
                    "error",
                    "-i",
                    str(raw),
                    "-ar",
                    "44100",
                    "-ac",
                    "1",
                    "-f",
                    "f32le",
                    "pipe:1",
                ]
            )
        )
        silence = subprocess.run(
            [
                "ffmpeg",
                "-hide_banner",
                "-i",
                str(raw),
                "-af",
                "silencedetect=noise=-42dB:d=0.85",
                "-f",
                "null",
                "-",
            ],
            capture_output=True,
            text=True,
            check=True,
        ).stderr
        gaps = [
            (float(a), float(b))
            for a, b in re.findall(
                r"silence_start: ([\d.]+).*?silence_end: ([\d.]+)", silence, re.DOTALL
            )
            if float(a) > 0.05 and float(b) < len(pcm) / 44100 - 0.05
        ]
        if len(batch) > 1 and len(gaps) != len(batch) - 1:
            middle = len(batch) // 2
            render(batch[:middle])
            render(batch[middle:])
            return
        cuts = (
            [0]
            + ([round((a + b) * 22050) for a, b in gaps] if len(batch) > 1 else [])
            + [len(pcm)]
        )
        for (cue, _), start, end in zip(batch, cuts, cuts[1:]):
            data = generator["encode"](
                pcm[start:end], 44100, args.cache / "encoded.m4a", bitrate="48k"
            )
            dest = args.cache / (cue + ".m4a")
            stage = dest.with_suffix(".partial")
            stage.write_bytes(data)
            stage.replace(dest)

    missing = [
        (k, v) for k, v in phrases.items() if not (args.cache / (k + ".m4a")).exists()
    ]
    for i in range(0, len(missing), 10):
        render(missing[i : i + 10])
        print(min(i + 10, len(missing)), "/", len(missing), flush=True)
    bank = {
        k: base64.b64encode((args.cache / (k + ".m4a")).read_bytes()).decode()
        for k in phrases
    }
    for is_coach, filename in [(False, "TrainingAudio-ko.json"), (True, "TrainingCoach-ko.json")]:
        clips = {k: v for k, v in bank.items() if k.startswith("coach-") == is_coach}
        staging = args.cache / "packed.json"
        staging.write_text(json.dumps(clips, sort_keys=True, indent=2) + "\n")
        (folder / filename).write_bytes(staging.read_bytes())
    print(len(bank), "Korean clips")


if __name__ == "__main__":
    main()
