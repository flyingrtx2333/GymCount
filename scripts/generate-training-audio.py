"""Build the bundled offline iPhone prompts. The app only ships AAC clips.

Mandarin: run in the MiniMax TTS environment with --mandarin-minimax.
Use --extend for the existing pack, or --approved-clips for the original audition.
For the app's 小Y voice, export the manifest with --studio-manifest,
render it with render-training-voice-studio.py, then pack the WAVs with --studio-wavs.
Use --mandarin-catalog to refresh the in-app listening library without rendering audio.
For Kokoro packs, pass the Kokoro v1.1 ONNX folder and install sherpa-onnx.
Use --coach with that folder and the app resource directory for the separate coaching clips.
For 小Y coaching, combine --coach with --studio-manifest to export mandarin-coach-cues.json.
Use render-training-voice-studio.py with --reference-wav pointing to the decoded rest-90-2
clip from TrainingAudio-zh-xiaoy.json. Pack the WAV folder with --coach --studio-wavs.
Model: https://huggingface.co/hexgrad/Kokoro-82M-v1.1-zh
Both modes need ffmpeg.
"""

import argparse
import array
import base64
import importlib.util
import json
import math
from pathlib import Path
import re
import subprocess
import tempfile

EXERCISES = {
    "bench_press": ("卧推", "bench press"),
    "squat": ("深蹲", "squat"),
    "deadlift": ("硬拉", "dead lift"),
    "overhead_press": ("杠铃推举", "barbell press"),
    "barbell_row": ("杠铃划船", "barbell row"),
    "bicep_curl": ("哑铃弯举", "dumbbell curl"),
    "dumbbell_shoulder_press": ("哑铃推举", "dumbbell press"),
    "lateral_raise": ("哑铃侧平举", "lateral raise"),
    "front_raise": ("哑铃前平举", "dumbbell front raise"),
    "bulgarian_split_squat": ("保加利亚分腿蹲", "Bulgarian split squat"),
    "hammer_curl": ("锤式弯举", "hammer curl"),
    "crunch": ("卷腹", "crunches"),
    "russian_twist": ("俄罗斯转体", "Russian twists"),
}
KEYS = {
    "plan-exercise": ("这个动作的计划组数全部完成了。", "All planned sets for this exercise are complete."),
    "plan-set": ("计划中的一组完成了。", "One set of your plan complete."),
    "rest-120-3": ("已经歇了两分钟，感觉怎么样？", "You’ve rested two minutes. How do you feel?"),
    "rest-120-2": ("两分钟到了，下一组准备好了吗？", "Two minutes. Are you ready for another set?"),
    "rest-120-1": ("休息两分钟了，准备好就继续训练。", "Two minutes of rest. Continue when you’re ready."),
    "rest-90-3": ("歇了九十秒，下一组可以开始了吗？", "You’ve had ninety seconds. Ready for the next set?"),
    "rest-90-2": ("休息一分半了，准备好了就接着练。", "A minute and a half. Pick up when you’re ready."),
    "rest-90-1": ("九十秒了，按自己的节奏继续。", "Ninety seconds. Continue at your own pace."),
    "rest-60-3": ("已经歇了一分钟，下一组准备好了吗？", "You’ve rested a minute. Ready for another set?"),
    "rest-60-2": ("一分钟到了，调整呼吸，再接着练。", "One minute. Take a breath before your next set."),
    "rest-60-1": ("休息一分钟了，准备好就开始下一组。", "One minute of rest. Start your next set when ready."),
    "daily-goal-alt1": ("达标了！今天的目标完成。", "Goal reached! You met the target for today."),
    "daily-goal-alt2": ("今天练到目标了，做得好！", "You hit your goal for today. Nice work!"),
    "daily-goal-alt3": ("今天的训练目标，拿下了！", "That is the training goal for today in the books!"),
    "rest-thirty-alt1": ("休息半分钟了，准备好就开始下一组。", "Half a minute of rest. Start your next set when ready."),
    "rest-thirty-alt2": ("三十秒到了，按自己的节奏接着练。", "Thirty seconds. Continue at your own pace."),
    "rest-thirty-alt3": ("已经歇了三十秒，下一组准备好了吗？", "Thirty seconds of rest. Ready for another set?"),
    "rest-alt1": ("这组先歇一下。", "Take a breather between sets."),
    "rest-alt2": ("休息一下，下一组再接上。", "Take a break before the next set."),
    "rest-alt3": ("这几下记好了，歇会儿。", "Those reps are logged. Take a moment."),
    "idle-alt1": ("休息得怎么样？准备好了就接着练。", "How was your break? Pick up when ready."),
    "idle-alt2": ("下一组，等你准备好。", "Your next set can wait until you are ready."),
    "pause-alt1": ("训练暂停了，按继续就能接上。", "Workout paused. Tap resume to pick up here."),
    "pause-alt2": ("已暂停，先歇会儿。", "Paused. Take a moment."),
    "resume-alt1": ("回来了，继续这一组。", "Welcome back. Let us keep going."),
    "resume-alt2": ("训练恢复，按自己的节奏来。", "Back to training. Go at your own pace."),
    "review-alt1": ("看一眼手表，核对这组次数。", "Take a look at your watch and confirm this set."),
    "review-alt2": ("这组做了几次？请在手表上确认。", "How many reps was that? Confirm on your watch."),
    "encourage-tenReps": ("这一组十次了！", "Ten reps in this set!"),
    "encourage-twentyReps": ("这一组已经二十次了。", "That is twenty in this set."),
    "encourage-surpassedSet": ("比上一组多一次了！", "One more than your last set!"),
    "encourage-firstSetBack": ("新的一组，开了个好头。", "A good start to the new set."),
    "daily-goal": ("今天的训练目标完成了！", "You have reached your training goal for today!"),
    "rest-thirty": ("已休息三十秒，可以继续训练了。", "Thirty seconds of rest. Ready for your next set?"),
    "encourage-benchBeat": ("卧推节奏正好，保持住。", "Good rhythm on the bench press."),
    "encourage-squatBeat": ("深蹲一下一下，节奏真稳。", "Steady squats, rep after rep."),
    "encourage-deadliftBeat": ("这组硬拉，节奏很稳。", "Steady deadlifts this set."),
    "encourage-barPressBeat": ("杠铃推举，保持这个节奏。", "Keep that barbell press rhythm."),
    "encourage-shoulderBeat": ("哑铃推举，一下一下跟上了。", "Nice rhythm on those dumbbell presses."),
    "encourage-rowBeat": ("这几下划船节奏很好。", "Nice rhythm on those rows."),
    "encourage-curlBeat": ("哑铃弯举，就照这个节奏来。", "Keep that dumbbell curl rhythm."),
    "encourage-hammerBeat": ("锤式弯举，这几下很有节奏。", "Nice rhythm on the hammer curls."),
    "encourage-frontBeat": ("前平举，保持这几下的节奏。", "Keep that front raise rhythm."),
    "encourage-lateralBeat": ("侧平举，这组节奏真稳。", "Steady lateral raises this set."),
    "encourage-splitBeat": ("分腿蹲，这几下节奏正好。", "Good pace on the split squats."),

    "encourage-pressSteady": ("这几下推得很稳。", "Those presses are steady."),
    "encourage-curlSteady": ("弯举节奏很好。", "Good curl rhythm."),
    "encourage-squatSteady": ("这几下深蹲节奏很好。", "Good rhythm on those squats."),
    "encourage-raiseSteady": ("平举节奏很稳。", "Steady rhythm on those raises."),
    "encourage-slower": ("慢一点也好，按自己的节奏。", "Take your time. Go at your pace."),
    "encourage-backAgain": ("好，接上了。", "Nice, back at it."),
    "encourage-matchedSet": ("追平上一组了！", "You matched your last set!"),

    "encourage-rhythm": ("加油，保持节奏！", "Keep that rhythm!"),
    "encourage-nice": ("做得好！", "Nice work!"),
    "encourage-steady": ("稳稳来！", "Nice and steady!"),
    "encourage-going": ("继续加油！", "You've got this!"),
    "encourage-lovely": ("漂亮！", "Beautiful!"),
    "encourage-justRight": ("对，就这样！", "Yes, just like that!"),
    "encourage-pace": ("节奏不错！", "Great pace!"),
    "encourage-strongSet": ("这组有劲儿！", "Strong set!"),
    "encourage-yourPace": ("按你的节奏来。", "At your own pace."),
    "encourage-easy": ("慢慢来，不着急。", "Take your time."),
    "encourage-greatRep": ("这一下很棒！", "That was a great rep!"),
    "encourage-breathe": ("呼吸放轻松。", "Breathe easy."),
    "encourage-steadyNow": ("稳住，漂亮！", "Steady. Beautiful!"),
    "encourage-focus": ("专注眼前这一下。", "Focus on this rep."),
    "encourage-inGroove": ("找到感觉了！", "You're in the groove!"),
    "encourage-eachRep": ("每一下都算数。", "Every rep counts."),
    "encourage-goodSet": ("练得不错！", "Good work on this set!"),
    "encourage-withYou": ("我陪你练。", "I'm right here with you."),
    "encourage-bravo": ("好样的！", "Way to go!"),
    "encourage-oneByOne": ("一个一个来。", "One rep at a time."),
    "encourage-ownRhythm": ("对，保持这个速度。", "Yes, keep that pace."),
    "encourage-cheer": ("给自己点个赞！", "Give yourself some credit!"),
    "encourage-keepItUp": ("真棒，继续！", "Great, keep it up!"),
    "encourage-energy": ("好，有力量！", "Nice and strong!"),
    "rest": ("这组不错，休息一下。", "Nice set. Take a breather."),
    "idle": ("准备好了，再继续。", "Continue when you're ready."),
    "pause": ("已暂停。", "Paused."),
    "resume": ("继续。", "Let's continue."),
    "review": ("看一下手表上的次数。", "Check the rep count on your watch."),
}


def words(number, chinese):
    if chinese:
        digit = "零一二三四五六七八九"
        tens, units = divmod(number, 10)
        if not tens:
            return digit[units]
        return (digit[tens] if tens > 1 else "") + "十" + (digit[units] if units else "")
    small = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
    if number < len(small):
        return small[number]
    tens, units = divmod(number, 10)
    decade = "zero ten twenty thirty forty fifty sixty seventy eighty ninety".split()[tens]
    return decade + (" " + small[units] if units else "")


def completion_phrases(chinese):
    for key, names in EXERCISES.items():
        name = "哑铃锤式弯举" if key == "hammer_curl" else names[0]
        yield f"completed-{key}", f"完成，{name}。" if chinese else f"{names[1]} complete."
    for total in range(61):
        number = words(total, chinese)
        yield f"reps-{total}", f"{number}次。" if chinese else f"{number} {'rep' if total == 1 else 'reps'}."


def phrases(chinese):
    yield from completion_phrases(chinese)
    if chinese:
        # Offline word pieces for counts and set numbers outside the recorded ranges.
        yield from {
            "number-zero": "零", "number-hundred": "百", "number-thousand": "千",
            "number-wan": "万", "number-yi": "亿", "set-prefix": "第",
            "set-unit": "组", "rep-unit": "次", "finish-prefix": "完成",
        }.items()
    else:
        yield from {"number-zero": "zero", "number-hundred": "hundred", "number-thousand": "thousand",
                    "set-prefix": "Set", "rep-unit": "reps", "finish-prefix": "Workout complete."}.items()
    index = 0 if chinese else 1
    for key, options in KEYS.items():
        yield key, options[index]
    for key, options in EXERCISES.items():
        name = options[index]
        yield f"begin-{key}", f"开始，{name}。" if chinese else f"Starting {name}."
        yield f"exercise-{key}", f"{name}。" if chinese else f"{name}."
    for reps in range(1, 100):
        yield f"count-{reps}", words(reps, chinese) + ("。" if chinese else ".")
    for group in range(2, 13):
        number = words(group, chinese)
        yield f"group-{group}", f"第{number}组。" if chinese else f"Set {number}."
    for total in range(61):
        number = words(total, chinese)
        unit = "rep" if total == 1 else "reps"
        yield f"finish-{total}", f"练完了，共{number}次。" if chinese else f"Workout complete. {number} {unit}."


def engine(folder, extra_lexicon=None):
    import sherpa_onnx

    lexicons = [folder / "lexicon-us-en.txt", folder / "lexicon-zh.txt"]
    if extra_lexicon:
        lexicons.append(extra_lexicon)
    model = sherpa_onnx.OfflineTtsKokoroModelConfig(
        model=str(folder / "model.int8.onnx"),
        voices=str(folder / "voices.bin"),
        tokens=str(folder / "tokens.txt"),
        data_dir=str(folder / "espeak-ng-data"),
        lexicon=",".join(map(str, lexicons)),
    )
    return sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(kokoro=model, num_threads=2),
        max_num_sentences=1,
    ))


def encode(samples, rate, filename, bitrate="28k"):
    peak = max(map(abs, samples))
    audible = [i for i, value in enumerate(samples) if abs(value) > peak * 0.025]
    if not audible or peak < 0.003:
        raise ValueError("Generated speech is silent")
    active = samples[audible[0]:audible[-1] + 1]
    body = samples[max(0, audible[0] - rate // 50):audible[-1] + rate // 17]
    rms = math.sqrt(sum(value * value for value in active) / len(active))
    gain = min(0.69 / peak, 0.10 / rms)
    fade = max(1, rate // 180)
    pcm = array.array("h", (round(value * gain * 32767 * min(1, i / fade, (len(body) - 1 - i) / fade))
                             for i, value in enumerate(body)))
    subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(rate), "-ac", "1",
         "-i", "pipe:0", "-c:a", "aac", "-b:a", bitrate, "-movflags", "+faststart", str(filename)],
        input=pcm.tobytes(), check=True,
    )
    return filename.read_bytes()


def mandarin_phrase(key, original):
    if key == "begin-hammer_curl":
        return "锤式弯举开始。"
    if key.startswith("begin-"):
        return f"{EXERCISES[key.removeprefix('begin-')][0]}，开始。"
    if key.startswith("finish-") and key.removeprefix("finish-").isdigit():
        total = words(int(key.removeprefix("finish-")), True)
        return f"完成，{total}次。"
    return {"rest": "休息一下。", "idle": "准备好了就继续。"}.get(key, original)


def generate_mandarin(source, filename, approved_clips, bank):
    spec = importlib.util.spec_from_file_location("minimax_tts", source)
    provider = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(provider)
    api_key, group_id, _ = provider.load_minimax_secret()
    provider.MINIMAX_BASE_URL = "https://api.minimaxi.com/v1/t2a_v2"
    provider.MINIMAX_MODEL = "speech-02-hd"
    settings = argparse.Namespace(voice_id="female-chengshu", speed=0.96, pitch=0, emotion="neutral")

    approved_keys = ["rest", *(f"count-{number}" for number in range(1, 7))]
    if approved_clips:
        for key in approved_keys:
            bank[key] = base64.b64encode((approved_clips / f"{key}.m4a").read_bytes()).decode("ascii")
    prompts = list(phrases(chinese=True))
    counts = [(key, text) for key, text in prompts if key.startswith("count-") and key not in bank]
    other = [(key, mandarin_phrase(key, text)) for key, text in prompts if not key.startswith("count-") and key not in bank]
    spoken_prompts = counts + other
    rate = 44100
    raw = filename.with_suffix(".mp3")
    for start in range(0, len(spoken_prompts), 8):
        items = spoken_prompts[start:start + 8]
        text = "<#0.95#>".join(phrase if phrase.endswith(("。", "！")) else phrase + "。" for _, phrase in items)
        provider.minimax_tts(text, raw, settings, api_key, group_id)
        result = subprocess.run(
            ["ffmpeg", "-hide_banner", "-i", str(raw), "-af", "silencedetect=noise=-42dB:d=0.65",
             "-ar", str(rate), "-ac", "1", "-f", "s16le", "pipe:1"],
            capture_output=True, check=True,
        )
        samples = array.array("h", result.stdout)
        pauses = [
            (float(begin), float(end))
            for begin, end in re.findall(
                r"silence_start: ([\d.]+).*?silence_end: ([\d.]+)", result.stderr.decode(), re.S
            )
            if float(begin) > 0.05 and float(end) < len(samples) / rate - 0.05
        ]
        if len(pauses) != len(items) - 1:
            raise ValueError(f"{items[0][0]}: expected {len(items) - 1} pauses, found {len(pauses)}")
        cuts = [0, *(round((begin + end) * rate / 2) for begin, end in pauses), len(samples)]
        for (key, _), lower, upper in zip(items, cuts, cuts[1:]):
            voice = [sample / 32768 for sample in samples[lower:upper]]
            data = encode(voice, rate, filename, bitrate="56k")
            bank[key] = base64.b64encode(data).decode("ascii")
        print(f"zh {len(bank)} clips", flush=True)
    if bank.keys() != dict(prompts).keys():
        raise ValueError("Mandarin audio pack is incomplete")
    return bank


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--mandarin-minimax", action="store_true", help="Regenerate the original Mandarin pack with MiniMax")
    mode.add_argument("--studio-manifest", action="store_true", help="Write the 小Y cue manifest to the output directory")
    mode.add_argument("--studio-wavs", action="store_true", help="Encode the complete set of 小Y WAV files from source")
    mode.add_argument("--mandarin-catalog", action="store_true", help="Write titles for the bundled Mandarin recordings")
    mode.add_argument("--english-only", action="store_true", help="Generate only English with Kokoro")
    parser.add_argument("--coach", action="store_true", help="Use only form and rest cues (Kokoro or 小Y studio)")
    parser.add_argument("--approved-clips", type=Path, help="Directory containing the approved Mandarin audition clips")
    parser.add_argument("--extend", action="store_true", help="Keep existing audio and generate only missing keys")
    args = parser.parse_args()
    if args.approved_clips and not args.mandarin_minimax:
        parser.error("The approved clips belong to the original Mandarin voice")
    if args.coach:
        if args.mandarin_minimax or args.mandarin_catalog:
            parser.error("Coaching clips require Kokoro or the studio workflow")
        catalog = json.loads((Path(__file__).resolve().parents[1] / "GymCount iOS/TrainingCoach.json").read_text())
    args.output.mkdir(parents=True, exist_ok=True)

    def existing(path):
        return json.loads(path.read_text()) if args.extend and path.is_file() else {}

    def save(path, bank):
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as staging:
            staging.write(json.dumps(bank, indent=2, sort_keys=True, ensure_ascii=False) + "\n")
        staged_path = Path(staging.name)
        staged_path.chmod(0o644)
        staged_path.replace(path)
    def save_mandarin_catalog():
        save(args.output / "MandarinClipTitles.json", [
            {"id": key, "text": mandarin_phrase(key, text)} for key, text in phrases(chinese=True)
        ])

    if args.mandarin_catalog:
        save_mandarin_catalog()
        return
    with tempfile.TemporaryDirectory() as work:
        m4a = Path(work) / "cue.m4a"
        if args.studio_manifest or args.studio_wavs:
            if args.coach:
                manifest = {"coach-" + key: line["zh"] for key, line in catalog["lines"].items()}
            else:
                manifest = {key: mandarin_phrase(key, text) for key, text in phrases(chinese=True)}
            if args.studio_manifest:
                name = "mandarin-coach-cues.json" if args.coach else "mandarin-cues.json"
                (args.output / name).write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
                return
            path = args.output / ("TrainingCoach-zh-xiaoy.json" if args.coach else "TrainingAudio-zh-xiaoy.json")
            bank = existing(path)
            rate = 44100
            for key in manifest:
                if key in bank:
                    continue
                pcm = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(args.source / f"{key}.wav"),
                                               "-ar", str(rate), "-ac", "1", "-f", "f32le", "pipe:1"])
                clip = encode(array.array("f", pcm), rate, m4a, bitrate="56k")
                bank[key] = base64.b64encode(clip).decode("ascii")
            if bank.keys() != manifest.keys():
                raise ValueError("Unexpected cue IDs in the 小Y pack")
            save(path, bank)
            if not args.coach:
                save_mandarin_catalog()
            return
        if args.mandarin_minimax:
            path = args.output / "TrainingAudio-zh.json"
            bank = existing(path)
            if not bank and not args.approved_clips:
                parser.error("The original Mandarin voice requires the approved audition clips or an existing pack")
            bank = generate_mandarin(args.source.resolve(), m4a, args.approved_clips, bank)
            save(path, bank)
            save_mandarin_catalog()
            return
        import sherpa_onnx

        extra = None
        if args.coach:
            # Kokoro's bundled dictionary lacks the plurals and otherwise silently skips them.
            extra = Path(work) / "coach-lexicon.txt"
            extra.write_text("elbows ˈ ɛ l b ˌ O z\nforearms f ˈ ɔ ɹ ˌ ɑ ɹ m z\nminutes m ˈ ɪ n ə t s\npalms p ˈ ɑ m z\n")
        tts = engine(args.source, extra)
        for language, speaker in (("zh", 3), ("en", 0)):  # zf_001 · af_maple
            if args.english_only and language != "en":
                continue
            if args.coach:
                path = args.output / f"TrainingCoach-{language}.json"
                cues = ((f"coach-{key}", words[language]) for key, words in catalog["lines"].items())
            else:
                path = args.output / f"TrainingAudio-{language}.json"
                cues = phrases(chinese=language == "zh")
            bank = existing(path)
            for key, phrase in cues:
                if key in bank:
                    continue
                config = sherpa_onnx.GenerationConfig()
                config.sid = speaker
                config.speed = 1.10 if args.coach else (1.12 if key.startswith("count-") else 1.03)
                config.silence_scale = 0.16
                audio = tts.generate(phrase.replace("’", "'"), config)
                clip = encode(audio.samples, audio.sample_rate, m4a, bitrate="48k" if args.coach else "28k")
                bank[key] = base64.b64encode(clip).decode("ascii")
            save(path, bank)
            print(language, len(bank), path.stat().st_size, flush=True)


if __name__ == "__main__":
    main()
