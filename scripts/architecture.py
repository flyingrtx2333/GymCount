"""Resolve the human-maintained task map and check the app source boundaries."""
from collections import defaultdict
import json
from pathlib import Path
import subprocess
import sys

WATCH = Path("GymCount Watch App")
PHONE = Path("GymCount iOS")
INDEX = Path("docs/module-index.md")


def modules(files):
    names = defaultdict(list)
    for path in files:
        names[path.stem].append(path)
    rows = []
    for number, line in enumerate(INDEX.read_text().splitlines(), 1):
        if not line.startswith("|") or line.startswith(("| 任务 ", "|---")):
            continue
        task, sources, check = (part.strip() for part in line.strip("|").split("|"))
        paths = []
        for name in sources.split():
            if len(names[name]) != 1:
                raise ValueError(f"{INDEX}:{number}: {name} matched {len(names[name])} files")
            paths.append(names[name][0])
        if not task or not paths or not check:
            raise ValueError(f"{INDEX}:{number}: incomplete entry")
        rows.append((task, paths, check))
    if not rows:
        raise ValueError(f"{INDEX}: empty index")
    return rows


def check_projects(shared):
    # The paired and standalone phone apps explicitly import Watch sources.
    # Compare phase membership with Models, including projects with several targets.
    for project in ("GymCount", "GymCountSync", "GymCountCapture"):
        pbx = f"{project}.xcodeproj/project.pbxproj"
        objects = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", pbx]))["objects"]
        targets = [v for v in objects.values() if v["isa"] == "PBXNativeTarget"]
        groups = [objects[g].get("path") for t in targets for g in t.get("fileSystemSynchronizedGroups", [])]
        if project != "GymCount" and str(WATCH) not in groups:
            raise ValueError(f"{pbx}: missing Watch synchronized group")
        if project == "GymCountCapture":
            continue
        phases = []
        for target in targets:
            for key in target["buildPhases"]:
                phase = objects[key]
                if phase["isa"] == "PBXSourcesBuildPhase":
                    phases.append([objects.get(objects[f].get("fileRef"), {}).get("path") for f in phase["files"]])
        expected = [files.count(str(WATCH / "Models.swift")) for files in phases]
        if sum(expected) != 1:
            raise ValueError(f"{pbx}: expected one Models.swift source")
        for path in shared:
            if not Path(path).is_file() or [files.count(path) for files in phases] != expected:
                raise ValueError(f"{pbx}: verify shared source membership for {path}")


def check_capture():
    for name in ("PhoneCaptureView", "VideoCaptureHistoryView", "VideoCaptureDetailView", "CaptureUploadProgressView"):
        path = PHONE / "Features/CaptureSync" / (name + ".swift")
        lines = path.read_text().strip().splitlines()
        if not lines or lines[0] != "#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE":
            raise ValueError(f"{path}: missing internal capture guard")
        depth = 0
        for number, line in enumerate(lines, 1):
            directive = line.strip().split(maxsplit=1)
            if not directive:
                continue
            if directive[0] == "#if":
                depth += 1
            elif directive[0] == "#endif":
                depth -= 1
            elif depth == 1 and directive[0] in ("#else", "#elseif"):
                raise ValueError(f"{path}:{number}: unexpected capture fallback")
            if depth <= 0 and number < len(lines):
                raise ValueError(f"{path}:{number}: capture guard ends early")
        if depth:
            raise ValueError(f"{path}: unclosed capture guard")


def main():
    files = sorted(p for root in (WATCH, PHONE) for p in root.rglob("*.swift"))
    rows = modules(files)
    if sys.argv[1] == "locate":
        query = " ".join(sys.argv[2:]).strip().casefold()
        found = False
        for task, paths, check in rows:
            if not query or query in task.casefold() or any(query in p.stem.casefold() for p in paths):
                print(f"{task}  ·  ./scripts/check.sh {check}")
                print(*(str(p) for p in paths), sep="\n")
                found = True
        if not found:
            raise ValueError("未匹配到模块，请查阅 docs/module-index.md")
        return
    check_projects(sys.argv[2:])
    check_capture()
    for path in files:
        size = len(path.read_bytes().splitlines())
        if size > 500:
            print(f"WARN  {path} ({size} lines)")
    print(f"PASS  architecture ({len(rows)} tasks, {len(files)} Swift files, 3 projects)")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"FAIL  {error}")
