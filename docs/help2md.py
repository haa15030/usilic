#!/usr/bin/env python3
# src/BUILD_.txt(HELPの原稿と同じ書式、原本)からdocs/BUILD.mdを作る(BUILD.htmlはそれをmd2html.pyで)。
# 使い方: python3 help2md.py ../src/BUILD_.txt BUILD.md && python3 md2html.py BUILD.md BUILD.html
# 書式の決まりはhelpfmt.pyの冒頭。BUILD.epubはBUILD_.txtから ". f BUILD ~/git/usilic/src" で作る。
# 2026-12-11、ユーザーの判断("BUILD_.txtからBUILD.mdは作れない？"): BUILD_.txtを原本にして手で直せるようにし、
# BUILD.md・BUILD.htmlはそこから作る(2か所に書くと食い違うため)。
import re
import sys
from pathlib import Path

import helpfmt

MARKS = "①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳"
CODE_KIND = {v: k for k, v in helpfmt.CODE_MARK.items()}


def inline(text, linux):
    """HELPの原稿の1行の中の書き方を、Markdownにする。"""
    kept = []

    def keep(piece):
        kept.append(piece)
        return chr(0xE000 + len(kept) - 1)

    def code(m):
        body = helpfmt.unguard(helpfmt.unprotect(m.group(1)))
        return keep("`` %s ``" % body if "`" in body else "`%s`" % body)

    text = re.sub(re.escape(helpfmt.CODE_OPEN) + "(.*?)" + re.escape(helpfmt.CODE_CLOSE), code, text)
    text = helpfmt.unguard(helpfmt.unprotect(text))
    text = text.replace("\\", "\\\\")
    text = re.sub(r"([*`])", r"\\\1", text)
    text = text.replace("<b>", "**").replace("</b>", "**").replace("<i>", "*").replace("</i>", "*")
    color = helpfmt.SPAN_COLOR["linux" if linux else "other"]
    text = re.sub(r"【(.*?)】", lambda m: '<span style="color:#%s">%s</span>' % (color, m.group(1)), text)
    for _ in range(2):
        text = re.sub("[\\uE000-\\uEFFF]", lambda m: kept[ord(m.group()) - 0xE000], text)
    return text


def strip_end(line):
    """行末の㊿#・#を外す。改行(#だけ)ならTrue。"""
    if line.endswith("㊿#"):
        return line[:-2], False
    if line.endswith("#"):
        return line[:-1], True
    return line, False


def convert(lines):
    out = []
    linux = False
    i = 0
    while i < len(lines):
        line = lines[i]
        if line in ("", "#"):
            i += 1
            continue
        if line == "名称#":
            out += ["# " + inline(strip_end(lines[i + 1][1:])[0], False), ""]
            i += 2
            continue
        if line == "はじめに#":
            i += 1
            continue
        mark = line[0]
        if mark not in MARKS:  # 章
            name = line[:-1]
            linux = name.startswith("Linux")
            out += ["## " + inline(name, linux), ""]
            i += 1
            continue
        if mark == "④":
            out += ["### " + inline(line[1:].replace("⊥", "")[:-2], linux), ""]
            i += 1
            continue
        if mark == "⑥":
            out += ["#### " + inline(re.sub(r"</?b>", "", line[1:-2]), linux), ""]
            i += 1
            continue
        if mark in CODE_KIND:
            kind, inlist = CODE_KIND[mark]
            pad = "   " if inlist else ""
            out.append(pad + ("```key" if kind == "key" else "```"))
            while i < len(lines) and lines[i][:1] == mark:
                body = strip_end(lines[i][1:])[0]
                body = body[2:] if body.startswith("  ") else body
                out.append((pad + helpfmt.unguard(helpfmt.unprotect(body))).rstrip() if body.strip() else "")
                i += 1
            out += [pad + "```", ""]
            continue
        if mark == helpfmt.TABLE_MARK:
            rows = []
            while i < len(lines) and lines[i][:1] == mark:
                rows.append([inline(c, linux) for c in strip_end(lines[i][1:])[0].split("｜")])
                i += 1
            out.append("| " + " | ".join(rows[0]) + " |")
            out.append("|" + "|".join("---" for _ in rows[0]) + "|")
            out += ["| " + " | ".join(r) + " |" for r in rows[1:]]
            out.append("")
            continue
        # 段落・箇条書き: ㊿#の行まで
        text = [line[1:]]
        while not text[-1].endswith("㊿#") and i + 1 < len(lines):
            i += 1
            text.append(lines[i])
        i += 1
        md = []
        for piece in text:
            body, hard = strip_end(piece)
            md.append(inline(body, linux) + ("  " if hard else ""))
        if mark == helpfmt.PARA_MARK:
            md[0] = re.sub(r"^(\d+)\. ", r"\1\\. ", md[0])
            out += md
        elif mark in helpfmt.LIST_MARK.values():
            depth = 0 if mark == helpfmt.LIST_MARK[0] else 1
            pad = "  " * depth
            first = re.sub(r"^・", "- ", md[0])
            out.append(pad + first)
            out += [pad + "  " + m for m in md[1:]]
        else:  # 箇条書きの中の続きの段落
            pad = "   " if mark == helpfmt.CONT_MARK[0] else "     "
            out += [pad + m for m in md]
        out.append("")
    return out


def main():
    source = Path(sys.argv[1])
    target = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("BUILD.md")
    lines = source.read_text(encoding="utf-8").split("\n")
    note = ("<!-- このファイルはsrc/BUILD_.txtからdocs/help2md.pyで作る。直す時はBUILD_.txtを直して作り直す"
            "(docs/helpfmt.py参照) -->")
    text = note + "\n" + "\n".join(convert(lines)).rstrip("\n") + "\n"
    target.write_text(text, encoding="utf-8")
    print(target)


if __name__ == "__main__":
    main()
