"""Build an angle plan or check its local PNG plates. Python 3.10+, standard library."""
import argparse
import csv
import hashlib
import html
import json
from pathlib import Path
from struct import unpack

SCOPES = ["body", "head", "expression", "detail"]
NAMES = dict(body="全身 A 姿势", head="中性闭嘴头颈", expression="面部表情", detail="结构拆解", match="精确匹配输入图")
ROWS = {
    "body": [(0, [-45, 0, 45]), (0, [-90, 90]), (0, [-135, 180, 135]),
             (30, [-45, 0, 45, 180]), (-30, [-45, 0, 45, 180]), (90, [0]), (-90, [0])],
    "head": [(0, [-15, 0, 15]), (0, [-45, -30, 30, 45]), (0, [-75, -60, 60, 75]),
             (0, [-90, 90]), (0, [-135, 180, 135]),
             *[(p, ys) for p in (25, -25) for ys in ([-30, 0, 30], [-90, -60, 60, 90])],
             *[(p, ys) for p in (40, -40) for ys in ([-30, 0, 30], [-135, 180, 135])],
             (90, [0]), (-90, [0])]
}
EMOTIONS = ["自然闭口", "轻微闭口笑", "半张嘴", "开口笑", "圆唇", "半眨眼", "闭眼", "发力"]
DETAILS = [
    ["去刘海正脸和发际线", "去刘海左侧耳根与颈部", "去刘海右侧耳根与颈部", "枕骨发根与后颈"],
    ["发束分层与头顶发旋", "发饰正面", "发饰背面及固定点", "侧发和耳部间隙"],
    ["服装正面拆层", "服装背面拆层", "领口内衬与肩部连接", "腰带与下摆内外层"],
    ["左手掌及拇指根", "右手手背与指节", "握持及腕部配饰", "手部放松侧视"],
    ["鞋正面", "鞋外侧", "鞋跟", "鞋底及脚踝活动范围"]
]


def direction(y, p):
    if abs(p) == 90:
        return "垂直顶视" if p > 0 else "垂直底视"
    horiz = {0: "正面", 180: "正后"}.get(y, f"相机绕向画面{'右' if y > 0 else '左'}方 {abs(y)}°")
    return horiz + ("，平视" if not p else f"，{'俯' if p > 0 else '仰'}视 {abs(p)}°")


def plates(scopes, matches):
    def group(scope, key, entries):
        return [dict(scope=scope, plate=key, id=f"{key}-{i}", yaw=y, pitch=p, label=label)
                for i, (y, p, label) in enumerate(entries, 1)]

    for scope, rows in ROWS.items():
        if scope in scopes:
            for i, (pitch, yaws) in enumerate(rows, 1):
                yield group(scope, f"{scope[0].upper()}{i:02}", [(y, pitch, direction(y, pitch)) for y in yaws])
    if "expression" in scopes:
        for i, (y, p) in enumerate([(0, 0), (-30, 25), (30, 25)]):
            for j in range(2):
                yield group("expression", f"E{i*2+j+1:02}", [(y, p, s) for s in EMOTIONS[4*j:4*j+4]])
        for i, yaw in enumerate([-90, 90], 7):
            yield group("expression", f"E{i:02}", [(yaw, 0, s) for s in ["自然闭口", "半张嘴", "开口笑"]])
    if "detail" in scopes:
        for i, labels in enumerate(DETAILS, 1):
            yield group("detail", f"D{i:02}", [(None, None, s) for s in labels])
    for i, label in enumerate(matches, 1):
        yield group("match", f"M{i:02}", [(None, None, label)])


def plan(root):
    cfg = json.loads((root / "plan.json").read_text(encoding="utf-8"))
    if cfg["version"] != 1 or not cfg["character"].strip():
        raise ValueError("计划版本或角色名称无效")
    if set(cfg["scopes"]) - set(SCOPES):
        raise ValueError("未知组别")
    bundles = list(plates(cfg["scopes"], cfg["matches"]))
    if not bundles:
        raise ValueError("计划为空")
    return cfg, bundles


def initialize(root, args):
    cfg = dict(version=1, character=args.character, scopes=[s for s in (args.scope or SCOPES) if s != "match"],
               matches=args.match, design=args.design)
    if not args.character.strip() or len(set(args.match)) != len(args.match):
        raise ValueError("请输入角色名，匹配视图名称应唯一")
    if root.exists() and any(root.iterdir()):
        raise ValueError("请使用新的目录，已有计划用 check 复查")
    for d in ["refs", "render", "clay"]:
        (root / d).mkdir(parents=True, exist_ok=True)
    (root / "plan.json").write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    _, groups = plan(root)
    common = ("使用同一身份母图，保持颜色、比例、左右配饰归属与衣料分层一致。"
              "统一正交构图、尺寸基线、素色背景、柔和中性布光，角色无歪头。"
              "逐格按下列机位和状态绘制，禁止镜像复制，画内无字。")
    prompts = [f"# {args.character} 建模参考"]
    with (root / "review.csv").open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["id", "plate", "scope", "yaw", "pitch", "label", "review", "notes"])
        for group in groups:
            first = group[0]
            scope = first["scope"]
            instruction = common
            if scope == "expression":
                instruction += "固定在" + direction(first["yaw"], first["pitch"]) + "，只改变表情。"
            elif scope == "match":
                instruction = "严格跟随输入帧的相机、头身相对姿势、视线、动作相位和裁剪，用身份母图重新绘制指定部位。"
            elif scope == "body":
                instruction += "从最高发饰画至脚底，肢体分开，保持全身完整。"
            elif scope == "head":
                instruction += "画出发顶至锁骨，保持头颈完整，视线随头朝向，双唇休息。"
            labels = " / ".join(v["label"] for v in group)
            prompts.append(f"## {first['plate']}.png\n\n{args.character}。{args.design}\n\n"
                           f"{NAMES[scope]}。{instruction}共 {len(group)} 格，从左至右依次为 {labels}。")
            for v in group:
                writer.writerow([v[k] for k in ("id", "plate", "scope", "yaw", "pitch", "label")] + ["", ""])
    (root / "prompts.md").write_text("\n\n".join(prompts) + "\n", encoding="utf-8")
    print(f"{len(groups)} plates, {sum(map(len, groups))} views -> {root}")


def png(path):
    if not path.is_file():
        return None
    data = path.read_bytes()
    if len(data) < 57 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    if b"IDAT" not in data or b"IEND" not in data[-16:] or not all(unpack(">II", data[16:24])):
        return None
    return hashlib.sha256(data).digest()


def audit(root, stage):
    cfg, groups = plan(root)
    with (root / "review.csv").open(encoding="utf-8-sig", newline="") as f:
        entries = list(csv.DictReader(f))
    ids = [v["id"] for g in groups for v in g]
    review = {e["id"]: e for e in entries}
    if len(entries) != len(ids) or set(review) != set(ids):
        raise ValueError("review.csv 与计划不一致，请检查缺行、重复或错号")
    problems, seen = [], {}
    page = ['<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width">',
            '<title>角色机位</title><style>body{max-width:1280px;margin:2rem auto;padding:0 16px;'
            'font:16px system-ui;background:#161821;color:#eee}section{border-top:1px solid #475061;padding:20px 0}'
            'img{width:100%;max-height:68vh;object-fit:contain}div{display:flex;gap:12px}'
            'article{flex:1;min-width:0}small{color:#9ed9ce}b{color:#ffbc99}</style>',
            "<h1>" + html.escape(cfg["character"]) + "</h1>"]

    def image(rel, required):
        digest = png(root / rel)
        if not digest:
            if required:
                problems.append(f"Missing/invalid {rel}")
            return f'<b>{rel} 缺失或无效</b>' if required else ""
        if required and digest in seen:
            problems.append(f"Identical files {seen[digest]} and {rel}")
        if required:
            seen[digest] = rel
        return f'<a href="{rel}"><img loading="lazy" alt="{rel}" src="{rel}"></a>'

    for g in groups:
        key, scope = g[0]["plate"], g[0]["scope"]
        page.extend([f"<section><h2>{key} · {NAMES[scope]}</h2>", image(f"refs/{key}.png", True), "<div>"])
        for v in g:
            ident = v["id"]
            entry = review[ident]
            if any(entry[k] != ("" if v[k] is None else str(v[k])) for k in ("scope","plate","yaw","pitch","label")):
                raise ValueError(f"{ident} 机位或标签被改写，检查 review.csv")
            status = entry["review"].strip() or "未核"
            if stage != "files" and status != "ok":
                problems.append(f"Review {ident}: {status}")
            caption = v["label"]
            if scope == "expression":
                caption += " · " + direction(v["yaw"], v["pitch"])
            page.append(f"<article>{ident} {html.escape(caption)}<br><small>{html.escape(status)} "
                        f"{html.escape(entry['notes'])}</small>")
            page.append(image(f"clay/{ident}.png", False))
            page.append(image(f"render/{ident}.png", stage == "paired" and scope != "detail"))
            page.append("</article>")
        page.append("</div></section>")
    (root / "review.html").write_text("\n".join(page) + "</html>", encoding="utf-8")
    print(f"{len(groups)} plates, {len(ids)} views, {len(problems)} issues. {root / 'review.html'}")
    for error in problems:
        print(error)
    return int(bool(problems))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    add = commands.add_parser("init")
    add.add_argument("root", type=Path)
    add.add_argument("--character", required=True)
    add.add_argument("--design", default="")
    add.add_argument("--scope", nargs="+", choices=SCOPES + ["match"])
    add.add_argument("--match", action="append", default=[], help="Extra shot from an actual frame. Repeat as needed.")
    check = commands.add_parser("check")
    check.add_argument("root", type=Path)
    check.add_argument("--stage", choices=["files", "review", "paired"], default="files")
    args = parser.parse_args()
    try:
        if args.action == "init":
            if args.scope and "match" in args.scope and not args.match:
                raise ValueError("--scope match 需要至少一个 --match")
            initialize(args.root.resolve(), args)
            return 0
        return audit(args.root.resolve(), args.stage)
    except (OSError, ValueError, KeyError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    raise SystemExit(main())
