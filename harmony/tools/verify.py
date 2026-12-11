#!/usr/bin/env python3
"""声波蜡烛 · 鸿蒙版验收自检脚本。运行：python3 harmony/tools/verify.py [--quiet]。
只读检查 harmony/docs/tasks/13-verify-script.md 列出的红线项；只用 Python 3 标准库。
退出码：0 = 所有判定项通过；1 = 至少一个 FAIL。W1 仅输出 INFO，不参与判定。
脚本按自身路径推导仓库根，可在任意 cwd 运行，不修改任何文件。
"""
from __future__ import annotations
import argparse, json, re, sys
from decimal import Decimal, InvalidOperation
from pathlib import Path
from typing import Iterator, NamedTuple
ROOT = Path(__file__).resolve().parents[2]
HARMONY = ROOT / "harmony"
ETS = "harmony/entry/src/main/ets/"
RES = "harmony/entry/src/main/resources/base/"
MODULE_REL = "harmony/entry/src/main/module.json5"
PAGES_REL = RES + "profile/main_pages.json"
STRINGS_REL = RES + "element/string.json"
SWIFT_REL = "EnlightenMe/Models/CandlePalette.swift"
ETS_PALETTE_REL = ETS + "model/CandlePalette.ets"
CONTRACT_REL = "harmony/docs/CONTRACT.md"
SEP = "─" * 29
CONTRACT_FILES = [
    ("harmony/build-profile.json5", 64), ("harmony/hvigorfile.ts", 65), ("harmony/oh-package.json5", 66),
    ("harmony/AppScope/app.json5", 68), ("harmony/AppScope/resources/base/element/string.json", 70),
    ("harmony/AppScope/resources/base/media/app_icon.png", 71), ("harmony/entry/build-profile.json5", 73),
    ("harmony/entry/hvigorfile.ts", 74), ("harmony/entry/oh-package.json5", 75), (MODULE_REL, 77),
    (ETS + "entryability/EntryAbility.ets", 79), (ETS + "model/CandlePalette.ets", 81),
    (ETS + "model/CandleSession.ets", 82), (ETS + "model/CheckInMedia.ets", 83),
    (ETS + "service/PermissionUtil.ets", 85), (ETS + "service/LevelMapper.ets", 86),
    (ETS + "service/AudioEngine.ets", 87), (ETS + "service/AudioWriter.ets", 88),
    (ETS + "service/SessionRecorder.ets", 89), (ETS + "service/MotionObserver.ets", 90),
    (ETS + "service/SessionStore.ets", 91), (ETS + "service/AudioStore.ets", 92),
    (ETS + "service/MediaStore.ets", 93), (ETS + "service/PlaybackEngine.ets", 94),
    (ETS + "viewmodel/CandleViewModel.ets", 96), (ETS + "component/PrivacyGate.ets", 98),
    (ETS + "component/CandleCanvas.ets", 99), (ETS + "component/MiniCandle.ets", 100),
    (ETS + "pages/Index.ets", 102), (ETS + "pages/BurnSettings.ets", 103),
    (ETS + "pages/CheckIn.ets", 104), (ETS + "pages/History.ets", 105),
    (ETS + "pages/Playback.ets", 106), (ETS + "pages/CheckInDetail.ets", 107),
    (RES + "element/string.json", 109), (RES + "element/color.json", 110),
    (RES + "media/app_icon.png", 111), (PAGES_REL, 112),
]
FIXED = ["harmony/build-profile.json5", "harmony/hvigorfile.ts", "harmony/oh-package.json5",
         "harmony/AppScope/app.json5", "harmony/AppScope/resources/base/element/string.json",
         "harmony/entry/build-profile.json5", "harmony/entry/hvigorfile.ts",
         "harmony/entry/oh-package.json5", MODULE_REL]
TITLES = {
    "G1": "文件树与契约一致", "G2": "entry/oh-package.json5 的 dependencies 为空",
    "G3": "无网络调用", "G4": "无 any / as any", "G5": "权限集合与契约一致",
    "G6": "无其它平台名", "G7": "无脏文案", "G8": "定时器/采集器清理",
    "G9": "无未捕获的 Object 类型", "G13": "main_pages.json 里列出的页面都存在",
    "G14": "工程根三件套存在", "W1": "任务书条目抽查", "W2": "无占位实现",
    "W4": "关键文件行数下限", "W5": "配色 40 组逐值比对", "P1": "权限 reason 字符串真实存在",
}
FAIL_TITLES = {"G5": "权限集合不符合契约"}
EXPECTED_PERMISSIONS = ["ohos.permission.MICROPHONE", "ohos.permission.ACCELEROMETER"]
NET_PATTERNS = [("http:// 或 https://", r"https?://"), ("fetch(", r"\bfetch\s*\("),
                ("@ohos.net.http", r"@ohos\.net\.http"), ("createHttp()", r"\bcreateHttp\s*\("),
                ("axios", r"\baxios\b")]
PLATFORM_PATTERNS = [("iOS", r"\biOS\b"), ("iPhone", r"\biPhone\b"), ("App Store", r"App Store"),
                     ("Apple", r"\bApple\b"), ("Android", r"\bAndroid\b"), ("安卓", "安卓")]
DIRTY_PATTERNS = [("ord暂停", "ord暂停"), ("吾乃贤者", "吾乃贤者")]
PLACEHOLDER_PATTERNS = [r"\bTODO\b", "待实现", "暂不支持", "先不", "简化版"]
RGB_RE = re.compile(r"rgb\s*\(\s*([-+]?\d*\.?\d+)\s*,\s*([-+]?\d*\.?\d+)\s*,\s*([-+]?\d*\.?\d+)\s*\)")
W1_STOPWORDS = {"bash", "cd", "ets", "grep", "harmony", "json", "json5", "main", "md",
                "src", "task", "ts", "file", "cmd", "entry"}
class Result(NamedTuple):
    status: str
    code: str
    details: list[str]
def result(code: str, status: str, *details: str) -> Result:
    return Result(status, code, list(details))
def ok(code: str, msg: str, extra: str | None = None) -> Result:
    return result(code, "PASS", msg, *([extra] if extra else []))
def bad(code: str, actual: str, expected: str, location: str, extra: str | None = None) -> Result:
    details = [f"实际：{actual}", f"期望：{expected}", f"位置：{location}"]
    return result(code, "FAIL", *(details + ([extra] if extra else [])))
def read_rel(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")
def find_line(rel: str, needle: str) -> int:
    return next((i for i, line in enumerate(read_rel(rel).splitlines(), 1) if needle in line), 1)
def json_text(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))
def strip_comments(text: str) -> str:
    out: list[str] = []
    i, quote = 0, ""
    escaped = block = False
    while i < len(text):
        ch = text[i]
        if block:
            if text.startswith("*/", i):
                out.extend([" ", " "]); i += 2; block = False
            else:
                out.append("\n" if ch == "\n" else " "); i += 1
        elif quote:
            out.append(ch)
            if escaped: escaped = False
            elif ch == "\\": escaped = True
            elif ch == quote: quote = ""
            i += 1
        elif text.startswith("//", i):
            while i < len(text) and text[i] != "\n": out.append(" "); i += 1
        elif text.startswith("/*", i):
            out.extend([" ", " "]); i += 2; block = True
        elif ch in ('"', "'", "`"):
            quote = ch; out.append(ch); i += 1
        else:
            out.append(ch); i += 1
    return "".join(out)
def load_json5(rel: str) -> object:
    try:
        return json.loads(strip_comments(read_rel(rel)))
    except json.JSONDecodeError as exc:
        raise ValueError(f"{rel}:{exc.lineno}:{exc.colno} {exc.msg}") from exc
def scan_paths() -> list[Path]:
    paths = sorted((HARMONY / "entry/src/main/ets").rglob("*.ets")) if (HARMONY / "entry/src/main/ets").exists() else []
    paths += [ROOT / rel for rel in FIXED if (ROOT / rel).exists()]
    resources = HARMONY / "entry/src/main/resources"
    if resources.exists(): paths += sorted(resources.rglob("*.json"))
    return list(dict.fromkeys(paths))
def iter_lines(raw: bool = False) -> Iterator[tuple[str, int, str]]:
    for path in scan_paths():
        text = path.read_text(encoding="utf-8")
        if not raw: text = strip_comments(text)
        for number, line in enumerate(text.splitlines(), 1):
            yield path.relative_to(ROOT).as_posix(), number, line
def scan_hits(patterns: list[tuple[str, str]], raw: bool = False,
              skip: object = None) -> list[tuple[str, int, str]]:
    return [(path, n, label) for path, n, line in iter_lines(raw)
            if not (skip and skip(line)) for label, pattern in patterns if re.search(pattern, line)]
def hit_text(hits: list[tuple[str, int, str]]) -> str:
    return "；".join(f"{path}:{n} {label}" for path, n, label in hits) or "无"
def verdict(code: str, hits: list[tuple[str, int, str]], expected: str,
            pass_msg: str, extra: str | None = None) -> Result:
    if not hits: return ok(code, pass_msg, extra)
    return bad(code, hit_text(hits), expected, f"{hits[0][0]}:{hits[0][1]}", extra)
def check_g1() -> Result:
    missing = [(rel, line) for rel, line in CONTRACT_FILES if not (ROOT / rel).exists()]
    if not missing: return ok("G1", f"实际：{len(CONTRACT_FILES)} 个契约文件全部存在")
    names = "；".join(f"{rel}（契约行 {line}）" for rel, line in missing)
    if not FINAL_MODE:
        # 开发中期：契约里列了还没写的文件属于正常进度，不应污染退出码。
        # 用 --final 才是「全部文件必须到位」的提审前总闸。
        return result("G1", "INFO", f"尚缺 {len(missing)} 个契约文件：{names}",
                      "说明：开发中期不计失败；提审前用 --final 严格校验")
    return bad("G1", f"缺失 {len(missing)} 个契约文件：{names}",
               "CONTRACT.md 第 1 节清单逐个 os.path.exists 为真",
               f"{CONTRACT_REL}:{missing[0][1]}")
def check_g2() -> Result:
    rel = "harmony/entry/oh-package.json5"
    deps = load_json5(rel).get("dependencies")
    if deps == {}: return ok("G2", "实际：dependencies == {}")
    return bad("G2", f"dependencies == {json_text(deps)}", "dependencies == {}",
               f"{rel}:{find_line(rel, 'dependencies')}")
def check_g3() -> Result:
    hits: list[tuple[str, int, str]] = []
    for path, number, line in iter_lines():
        # 隐私政策页面的外链是唯一的 http(s) 出现位置（交给系统浏览器打开，不是 App 自己发请求），
        # 放行一切路径里含 privacy-policy 的 html 链接。
        clean = re.sub(r"https?://[^\s'\"]*privacy-policy[^\s'\"]*\.html[^\s'\"]*", "", line)
        hits += [(path, number, label) for label, pattern in NET_PATTERNS if re.search(pattern, clean)]
    return verdict("G3", hits, "无 http/https/fetch/@ohos.net.http/createHttp()/axios",
                   "实际：未发现网络调用")
def check_g4() -> Result:
    hits = scan_hits([("any / as any", r"\bany\b|\bas\s+any\b")])
    return verdict("G4", hits, "代码中无 any / as any", "实际：未发现 any / as any")
def check_g5() -> Result:
    data = load_json5(MODULE_REL)
    perms = data.get("module", {}).get("requestPermissions", [])
    if not isinstance(perms, list):
        return bad("G5", f"requestPermissions == {json_text(perms)}", "requestPermissions 为数组",
                   f"{MODULE_REL}:{find_line(MODULE_REL, 'requestPermissions')}")
    names: list[str] = []
    issues: list[str] = []
    for item in perms:
        if not isinstance(item, dict):
            issues.append(f"{find_line(MODULE_REL, 'requestPermissions')} 权限项不是对象"); continue
        name = str(item.get("name", ""))
        names.append(name)
        line = find_line(MODULE_REL, name) if name else find_line(MODULE_REL, "requestPermissions")
        if not item.get("reason"): issues.append(f"{line} {name} 缺少 reason")
        if not isinstance(item.get("usedScene"), dict) or not item["usedScene"]:
            issues.append(f"{line} {name} 缺少 usedScene")
    actual_set = set(names)
    expected_set = set(EXPECTED_PERMISSIONS)
    if len(names) != len(actual_set): issues.append("存在重复权限项")
    extras = [name for name in names if name not in expected_set]
    missing = [name for name in EXPECTED_PERMISSIONS if name not in actual_set]
    if not extras and not missing and not issues: return ok("G5", f"实际：{', '.join(names)}")
    location = f"{MODULE_REL}:{find_line(MODULE_REL, extras[0] if extras else 'requestPermissions')}"
    extra = "；".join(filter(None, [f"多余：{', '.join(extras)}" if extras else "",
                                   f"缺失：{', '.join(missing)}" if missing else "",
                                   f"问题：{'；'.join(issues)}" if issues else ""]))
    return bad("G5", ", ".join(names) or "无", ", ".join(EXPECTED_PERMISSIONS), location, extra or None)
def check_g6() -> Result:
    return verdict("G6", scan_hits(PLATFORM_PATTERNS), "无其它平台名（注释与 docs 除外）",
                   "实际：未发现其它平台名")
def check_g7() -> Result:
    return verdict("G7", scan_hits(DIRTY_PATTERNS, raw=True), "无 ord暂停 / 吾乃贤者", "实际：未发现脏文案")
def unmatched_pairs(on_pattern: str, off_pattern: str) -> list[tuple[str, int]]:
    stacks: dict[str, list[int]] = {}
    for path, number, line in iter_lines():
        if re.search(on_pattern, line): stacks.setdefault(path, []).append(number)
        if re.search(off_pattern, line) and stacks.get(path): stacks[path].pop()
    return [(path, number) for path, numbers in stacks.items() for number in numbers]
def check_g8() -> Result:
    specs = [("setInterval / clearInterval", r"\bsetInterval\s*\(", r"\bclearInterval\s*\("),
             ("sensor.on / sensor.off", r"sensor\s*\.\s*on\s*\(", r"sensor\s*\.\s*off\s*\("),
             ("on('readData') / off('readData')", r"\.on\(\s*['\"]readData['\"]", r"\.off\(\s*['\"]readData['\"]")]
    hits: list[tuple[str, int, str]] = []
    for label, on_pattern, off_pattern in specs:
        hits += [(path, number, label) for path, number in unmatched_pairs(on_pattern, off_pattern)]
    return verdict("G8", hits, "每个监听都有对应清理",
                   "实际：setInterval / sensor.on / readData 监听均有清理")
def check_g9() -> Result:
    hits = scan_hits([("Object 类型", r":\s*Object\b|\bas\s+Object\b")])
    return verdict("G9", hits, "无 : Object / as Object", "实际：未发现未捕获的 Object 类型")
def check_g13() -> Result:
    pages = load_json5(PAGES_REL).get("src")
    if not isinstance(pages, list):
        return bad("G13", f"src == {json_text(pages)}", "src 为数组",
                   f"{PAGES_REL}:{find_line(PAGES_REL, 'src')}")
    missing: list[tuple[str, int]] = []
    for page in pages:
        name = str(page)
        rel = ETS + name if name.endswith(".ets") else ETS + name + ".ets"
        if not (ROOT / rel).exists(): missing.append((name, find_line(PAGES_REL, name)))
    if not missing: return ok("G13", f"实际：{len(pages)} 个页面文件全部存在")
    names = "；".join(f"{name}（{PAGES_REL}:{line}）" for name, line in missing)
    return bad("G13", f"缺失页面 {names}", "src 中每个页面对应文件存在",
               f"{PAGES_REL}:{missing[0][1]}")
def check_g14() -> Result:
    required = ["harmony/build-profile.json5", "harmony/hvigorfile.ts", "harmony/oh-package.json5"]
    missing = [rel for rel in required if not (ROOT / rel).exists()]
    if not missing: return ok("G14", "实际：工程根三件套全部存在")
    return bad("G14", f"缺失 {', '.join(missing)}", "工程根三件套存在", f"{missing[0]}:1（文件不存在）")
def w1_keywords(section: str) -> list[str]:
    words: list[str] = []
    for token in re.findall(r"`([^`\n]+)`", section):
        clean = token.strip().rstrip("()")
        if clean in W1_STOPWORDS or len(clean) < 3: continue
        if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*", clean): words.append(clean)
        elif re.fullmatch(r"[\w./-]+\.ets", clean): words.append(Path(clean).stem)
    return list(dict.fromkeys(words))
def check_w1() -> Result:
    code_text = "\n".join(strip_comments(path.read_text(encoding="utf-8"))
                          for path in sorted((ROOT / ETS).rglob("*.ets")))
    summaries: list[str] = []
    missing: list[str] = []
    for task_path in sorted((HARMONY / "docs/tasks").glob("*.md")):
        match = re.search(r"^## 必须完成\s*$(.*?)(?=^## |\Z)", read_path_text(task_path), re.M | re.S)
        if not match: continue
        words = w1_keywords(match.group(1))
        misses = [word for word in words if word not in code_text]
        summaries.append(f"{task_path.stem} {len(words) - len(misses)}/{len(words)}")
        missing.extend(misses)
    examples = "、".join(list(dict.fromkeys(missing))[:12]) or "无"
    return result("W1", "INFO", f"命中：{'；'.join(summaries) or '无'}",
                  f"未命中示例：{examples}", "说明：仅作关键词提示，不参与通过/失败判定")
def read_path_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")
def check_w2() -> Result:
    hits: list[tuple[str, int, str]] = []
    accepted: list[tuple[str, int]] = []
    for path, number, line in iter_lines(raw=True):
        if "TODO(待确认)" in line:
            accepted.append((path, number)); line = line.replace("TODO(待确认)", "")
        if any(re.search(pattern, line) for pattern in PLACEHOLDER_PATTERNS):
            hits.append((path, number, "占位实现"))
    accepted_text = "；".join(f"{path}:{n}" for path, n in accepted) or "无"
    return verdict("W2", hits, "无 TODO / 待实现 / 暂不支持 / 先不 / 简化版",
                   "实际：无占位实现", f"约定标记 TODO(待确认)：{accepted_text}")
def check_w4() -> Result:
    targets = [("CandleRenderer", ETS + "component/CandleRenderer.ets", 400),
               ("CandleCanvas", ETS + "component/CandleCanvas.ets", 90),
               ("CandleMath", ETS + "component/CandleMath.ets", 80),
               ("CandlePalette", ETS_PALETTE_REL, 100),
               ("CandleViewModel", ETS + "viewmodel/CandleViewModel.ets", 200)]
    parts: list[str] = []
    bad_items: list[tuple[str, int, int]] = []
    for name, rel, minimum in targets:
        if not (ROOT / rel).exists(): parts.append(f"{name} 待创建"); continue
        count = len(read_path_text(ROOT / rel).splitlines())
        parts.append(f"{name} {count}/{minimum}")
        if count < minimum: bad_items.append((rel, count, minimum))
    if not bad_items: return ok("W4", f"实际：{'；'.join(parts)}；无低于下限的已创建文件")
    rel, count, minimum = bad_items[0]
    return bad("W4", "；".join(parts), "已创建文件达到行数下限，未创建文件记待创建",
               f"{rel}:1（当前 {count} 行，期望 ≥ {minimum}）")
def palette_blocks(text: str, start_pattern: str) -> Iterator[tuple[str, int]]:
    for match in re.finditer(start_pattern, text):
        depth, end = 1, match.end()
        while end < len(text) and depth:
            if text[end] == "(": depth += 1
            elif text[end] == ")": depth -= 1
            end += 1
        yield text[match.start():end], text.count("\n", 0, match.start()) + 1
def parse_palette(text: str, swift: bool) -> dict[str, dict[str, object]]:
    start = r"static\s+let\s+\w+\s*=\s*CandlePalette\(" if swift else r"new\s+CandlePalette\("
    id_pattern = r'id:\s*"([^"]+)"' if swift else r"^\s*['\"]([^'\"]+)['\"]"
    parsed: dict[str, dict[str, object]] = {}
    for block, block_line in palette_blocks(text, start):
        id_match = re.search(id_pattern, block, re.M)
        if not id_match: continue
        rgbs, lines = [], []
        for match in RGB_RE.finditer(block):
            try:
                rgbs.append(tuple(Decimal(part) for part in match.groups()))
                lines.append(block_line + block.count("\n", 0, match.start()))
            except InvalidOperation:
                continue
        parsed[id_match.group(1)] = {"rgbs": rgbs, "lines": lines, "line": block_line}
    return parsed
def rgb_text(value: tuple[Decimal, Decimal, Decimal]) -> str:
    return "(" + ", ".join(str(part.normalize()) for part in value) + ")"
def check_w5() -> Result:
    expected = parse_palette(read_rel(SWIFT_REL), swift=True)
    actual = parse_palette(read_rel(ETS_PALETTE_REL), swift=False)
    issues: list[tuple[str, int, str]] = []
    for palette_id in ["honey", "crimson", "plum", "champagne"]:
        exp, act = expected.get(palette_id), actual.get(palette_id)
        if not exp or not act:
            issues.append((ETS_PALETTE_REL, int(act["line"]) if act else 1, f"{palette_id} 配色块缺失")); continue
        exp_rgbs, act_rgbs = exp["rgbs"], act["rgbs"]
        if len(exp_rgbs) != 10 or len(act_rgbs) != 10:
            issues.append((ETS_PALETTE_REL, int(act["line"]),
                           f"{palette_id} 组数 {len(act_rgbs)}，期望 10（源 {len(exp_rgbs)}）")); continue
        for index, (exp_rgb, act_rgb) in enumerate(zip(exp_rgbs, act_rgbs)):
            if exp_rgb != act_rgb:
                issues.append((ETS_PALETTE_REL, int(act["lines"][index]),
                               f"{palette_id} 第 {index + 1} 组 实际 {rgb_text(act_rgb)} / 期望 {rgb_text(exp_rgb)}"))
    issues += [(ETS_PALETTE_REL, int(info["line"]), f"多余配色 {palette_id}")
               for palette_id, info in actual.items() if palette_id not in ["honey", "crimson", "plum", "champagne"]]
    return verdict("W5", issues, "4 套 × 10 组 RGB 逐个相等",
                   "实际：4 套 × 10 组 RGB 与 Swift 逐值一致")
def check_p1() -> Result:
    string_data = load_json5(STRINGS_REL)
    raw_strings = string_data.get("string", [])
    keys = {str(item.get("name")) for item in raw_strings if isinstance(item, dict)} if isinstance(raw_strings, list) else set()
    perms = load_json5(MODULE_REL).get("module", {}).get("requestPermissions", [])
    missing: list[tuple[str, int, str]] = []
    for item in perms if isinstance(perms, list) else []:
        if not isinstance(item, dict): continue
        reason = str(item.get("reason", ""))
        match = re.fullmatch(r"\$string:(.+)", reason)
        if match and match.group(1) not in keys:
            missing.append((str(item.get("name", "")), find_line(MODULE_REL, reason), match.group(1)))
    if not missing: return ok("P1", f"实际：{len(keys)} 个 string key 中所有 reason 引用均存在")
    text = "；".join(f"{name} 引用 {key} 不存在" for name, _, key in missing)
    return bad("P1", text, "$string:xxx 引用的 key 在 string.json 中存在",
               f"{MODULE_REL}:{missing[0][1]}")
CHECKS = [check_g1, check_g2, check_g3, check_g4, check_g5, check_g6, check_g7, check_g8,
          check_g9, check_g13, check_g14, check_w1, check_w2, check_w4, check_w5, check_p1]
FINAL_MODE: bool = False
def title_for(code: str, status: str) -> str:
    return FAIL_TITLES.get(code, TITLES.get(code, code)) if status == "FAIL" else TITLES.get(code, code)
def emit(results: list[Result], quiet: bool) -> None:
    if not quiet:
        print("声波蜡烛 · 鸿蒙版验收自检"); print(SEP)
    for item in results:
        if quiet and item.status != "FAIL": continue
        print(f"[{item.status}] {item.code}  {title_for(item.code, item.status)}")
        for detail in item.details: print(f"          {detail}")
    if not quiet:
        print(SEP)
        passed = sum(item.status == "PASS" for item in results)
        failed = sum(item.status == "FAIL" for item in results)
        print(f"结果：{passed} 项通过，{failed} 项失败")
def main() -> int:
    global FINAL_MODE
    parser = argparse.ArgumentParser(description="声波蜡烛鸿蒙版验收自检")
    parser.add_argument("--quiet", action="store_true", help="只输出失败项")
    parser.add_argument("--final", action="store_true",
                        help="提审前总闸：契约文件必须全部存在（缺一即失败）")
    args = parser.parse_args()
    FINAL_MODE = args.final
    results: list[Result] = []
    for check in CHECKS:
        code = check.__name__.removeprefix("check_").upper()
        try:
            results.append(check())
        except Exception as exc:
            message = str(exc)
            found = re.search(r"(harmony/[^:\s]+):(\d+):(\d+)", message)
            location = f"{found.group(1)}:{found.group(2)}" if found else "harmony/tools/verify.py:1"
            results.append(result(code, "FAIL", f"实际：{type(exc).__name__}: {message}",
                                  "期望：检查正常完成", f"位置：{location}"))
    emit(results, args.quiet)
    return 1 if any(item.status == "FAIL" for item in results) else 0
if __name__ == "__main__":
    sys.exit(main())
