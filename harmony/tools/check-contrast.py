#!/usr/bin/env python3
"""文字对比度自检：正文 ≥ 4.5:1，标题/图标 ≥ 3:1。

用法：python3 harmony/tools/check-contrast.py

做法：
1. PAIRINGS 列出本工程里真实出现的「文字色 × 底色」组合，逐个算 WCAG 对比度。
2. 扫描全部 .ets，把出现过的 fontColor / backgroundColor 收集起来；
   只要出现 PAIRINGS 里没登记的颜色或底色，就报错退出——
   新加的文字必须补进表里，不允许漏检。

半透明底色按「合成到页面底色（#000000 与 #141414）」计算，取更差的一侧。

退出码：0 = 全部达标；1 = 有不达标或漏登记。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ETS = ROOT / "harmony" / "entry" / "src" / "main" / "ets"

BODY_MIN = 4.5      # 正文最小对比度
TITLE_MIN = 3.0     # 标题/图标最小对比度

# 页面可能出现的底色：全黑背景、深色卡片底色
PAGE_BACKDROPS = [(0, 0, 0), (0x14, 0x14, 0x14)]

# (文字色, 底色, 最低要求, 说明)
PAIRINGS = [
    ("#000000", "#FF9500", BODY_MIN, "主按钮：黑字橙底"),
    ("#FFFFFF", "rgba(255,255,255,0.12)", BODY_MIN, "次按钮：白字 + 白色半透明底"),
    ("#FFFFFF", "rgba(255,255,255,0.16)", BODY_MIN, "今天日期格：白字 + 浅灰底"),
    ("#FFFFFF", "#000000", BODY_MIN, "页面正文：纯白字黑底"),
    ("#FFFFFF", "#C0392B", BODY_MIN, "左滑删除区：白字红底"),
    ("#FF9500", "#000000", BODY_MIN, "倒计时与状态文案：橙字黑底"),
    ("#FF9500", "#141414", BODY_MIN, "隐私弹窗里的「完整隐私政策」链接"),
    ("#FF9500", "rgba(255,149,0,0.16)", BODY_MIN, "橙色描边按钮：橙字"),
    ("#FF9500", "rgba(255,255,255,0.06)", BODY_MIN, "设置页时长卡片：橙字"),
    ("rgba(255,255,255,0.85)", "#000000", BODY_MIN, "正文 85% 白"),
    ("rgba(255,255,255,0.85)", "#141414", BODY_MIN, "弹窗正文 85% 白"),
    ("rgba(255,255,255,0.85)", "rgba(255,149,0,0.16)", BODY_MIN, "倍速按钮：85% 白字"),
    ("rgba(255,255,255,0.85)", "rgba(255,255,255,0.16)", BODY_MIN, "今天日期格 85% 白"),
    ("rgba(255,255,255,0.85)", "rgba(255,255,255,0.06)", BODY_MIN, "设置页卡片标题 85% 白"),
    ("rgba(255,255,255,0.75)", "#000000", BODY_MIN, "次级说明文字 75% 白"),
    ("rgba(255,255,255,0.7)", "#000000", BODY_MIN, "日历与列表副文字 70% 白"),
    ("rgba(255,255,255,0.6)", "#000000", BODY_MIN, "日历普通日期 60% 白"),
    ("rgba(255,255,255,0.6)", "rgba(255,255,255,0.16)", BODY_MIN, "今天日期格 60% 白"),
]

COLOR_RE = re.compile(r"fontColor\(\s*'([^']+)'\s*\)")
BG_RE = re.compile(r"backgroundColor\(\s*'([^']+)'\s*\)")


def parse_color(text: str):
    """返回 (r, g, b, a) 或 None。a ∈ [0,1]。"""
    t = text.strip()
    if t.startswith("#"):
        h = t[1:]
        if len(h) == 3:
            h = "".join(c * 2 for c in h)
        if len(h) == 6:
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 1.0)
        return None
    m = re.fullmatch(r"rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)", t)
    if not m:
        return None
    return (int(m.group(1)), int(m.group(2)), int(m.group(3)),
            float(m.group(4)) if m.group(4) is not None else 1.0)


def over(fg, bg):
    """把带透明度的前景合成到不透明底色上。"""
    r, g, b, a = fg
    return (round(r * a + bg[0] * (1 - a)),
            round(g * a + bg[1] * (1 - a)),
            round(b * a + bg[2] * (1 - a)))


def luminance(rgb) -> float:
    def ch(v: float) -> float:
        v = v / 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(fg, bg) -> float:
    l1, l2 = luminance(fg), luminance(bg)
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def worst_ratio(text_color: str, bg_color: str):
    """给定文字色与底色，在两种页面底色上取最差比值。"""
    tc = parse_color(text_color)
    bc = parse_color(bg_color)
    if tc is None or bc is None:
        return None, None
    best = None
    for page in PAGE_BACKDROPS:
        bg_rgb = over(bc, page)
        fg_rgb = over(tc, bg_rgb)
        r = ratio(fg_rgb, bg_rgb)
        if best is None or r < best:
            best = r
            worst_bg = bg_rgb
    return best, worst_bg


def main() -> int:
    if not ETS.exists():
        print("❌ 找不到 ets 目录")
        return 1

    used_fonts: dict[str, list[str]] = {}
    used_bgs: dict[str, list[str]] = {}
    for path in sorted(ETS.rglob("*.ets")):
        rel = path.relative_to(ROOT).as_posix()
        for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            for m in COLOR_RE.finditer(line):
                used_fonts.setdefault(m.group(1), []).append(f"{rel}:{lineno}")
            for m in BG_RE.finditer(line):
                used_bgs.setdefault(m.group(1), []).append(f"{rel}:{lineno}")

    table_fonts = {p[0] for p in PAIRINGS}
    table_bgs = {p[1] for p in PAIRINGS}

    missing_fonts = {c: locs[0] for c, locs in used_fonts.items() if c not in table_fonts}
    missing_bgs = {c: locs[0] for c, locs in used_bgs.items()
                   if c not in table_bgs and parse_color(c) and parse_color(c)[3] != 0}

    print("声波蜡烛 · 文字对比度自检")
    print("─" * 29)
    print(f"扫描到 {len(used_fonts)} 种文字色、{len(used_bgs)} 种底色；"
          f"配对表 {len(PAIRINGS)} 条")
    failures = []
    for text_color, bg_color, need, note in PAIRINGS:
        r, worst_bg = worst_ratio(text_color, bg_color)
        mark = "✔" if r >= need else "✘"
        print(f"  {mark} {r:>6.2f}:1  需 ≥ {need}  {text_color} on {bg_color}"
              f"  rgb{worst_bg}  — {note}")
        if r < need:
            failures.append((text_color, bg_color, r, need, note))

    print("─" * 29)
    if missing_fonts or missing_bgs:
        print("❌ 有颜色没登记进配对表，请补进 PAIRINGS 后重跑：")
        for c, loc in missing_fonts.items():
            print(f"   文字色 {c}  {loc}")
        for c, loc in missing_bgs.items():
            print(f"   底色   {c}  {loc}")
        return 1
    if failures:
        print(f"❌ {len(failures)} 组不达标：")
        for text_color, bg_color, got, need, note in failures:
            print(f"   {text_color} on {bg_color} = {got:.2f}:1（需 ≥ {need}:1）{note}")
        return 1
    print(f"✅ {len(PAIRINGS)} 组配对全部达标，且没有漏登记的颜色")
    return 0


if __name__ == "__main__":
    sys.exit(main())
