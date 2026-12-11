#!/usr/bin/env python3
# docs/BUILD.md(Markdown)を、HELPの原稿と同じ書式(src/HELP_.txt・src/U_.txt)のBUILD_.txtにする。
# 使い方: python3 md2help.py BUILD.md ../src/BUILD_.txt
# その後 ". f BUILD ~/git/usilic/src" (~/.local/bin/f.sh → bu.sh → usilic -e)でBUILD.epubになる。
#
# 2026-12-11、ユーザーの依頼(md2epub.pyのBUILD.epubは字下げが無く読みにくい、"こちらもBUILD_.txtを作ってほしい"):
#   ## → 章(行頭の見出し)、### → ④の節、#### → 太字の行、段落 → ⑧(1文1行)、箇条書き → ⑩・、
#   コードの枠 → ⑫の等幅の行、表 → ⑧の行(セルを「：」で区切る)。
#   bu.shは「&」を行をつなぐ印に、「#」を改行に使うので、本文の&・#は全角(＆・＃)にしておく(bu.shの最後で
#   ASCIIへ戻す)。bu.plが太字・下線にする語(CP・mode・URL等)が別の語の中にある時は、bu.shが戻す全角にする。
import re
import sys
from pathlib import Path

FENCE = re.compile(r"\s*```(\S*)\s*$")
BULLET = re.compile(r"( *)- (.*)")
NUMBER = re.compile(r"( *)(\d+)\\?\. (.*)")
SPAN = re.compile(r'<span style="color:#[0-9a-fA-F]{6}">(.*?)</span>')

# bu.plが太字(@p_B)・下線(@p_U)にする語のうち、bu.shが全角から半角へ戻すもの。別の語の中にある時は全角にする。
REVERSIBLE = {"CPU": "ＣＰＵ", "CP": "ＣＰ", "MV": "ＭＶ", "RM": "ＲＭ", "KEY": "ＫＥＹ", "FILE": "ＦＩＬＥ",
              "URL": "ＵＲＬ", "mode": "ｍｏｄｅ", "EPUB": "ＥＰＵＢ", "HELP": "ＨＥＬＰ", "EXIT": "ＥＸＩＴ",
              "FONT": "ＦＯＮＴ", "MACRO": "ＭＡＣＲＯ", "TOOL": "ＴＯＯＬ", "narou2epub": "ｎａｒｏｕ２ｅｐｕｂ",
              "usilicrc": "ｕｓｉｌｉｃｒｃ"}
# usilicのモード名として太字のままにするもの(単独の語の時)
MODE_WORDS = {"KEY", "HELP", "EPUB", "EXIT", "FONT", "MACRO", "TOOL"}


def guard_words(text):
    """bu.plに太字・下線にされたくない所を全角にする。"""
    def fix(m):
        word = m.group(0)
        out = word
        for key in sorted(REVERSIBLE, key=len, reverse=True):
            if key not in out:
                continue
            if out == key and key in MODE_WORDS:
                continue  # モード名そのもの
            out = out.replace(key, REVERSIBLE[key])
        return out
    return re.sub(r"[A-Za-z0-9_]+", fix, text)


def inline(text):
    """1行の中のMarkdownを、HELPの原稿の書き方にする。"""
    kept = []

    def keep(piece):
        kept.append(piece)
        return chr(0xE000 + len(kept) - 1)

    text = re.sub(r"`` (.+?) ``|`([^`]+)`", lambda m: keep(guard_words(m.group(1) or m.group(2))), text)
    text = re.sub(r"\\([\\`*_{}\[\]()<>#+.!$@|-])", lambda m: keep(m.group(1)), text)
    text = SPAN.sub(lambda m: "【%s】" % m.group(1), text)
    text = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)", lambda m: "%s（%s）" % (m.group(1), keep(m.group(2))), text)
    text = guard_words(text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"\*(?![\s*])(.+?)(?<![\s*])\*", r"<i>\1</i>", text)
    for _ in range(2):
        text = re.sub("[\\uE000-\\uEFFF]", lambda m: kept[ord(m.group()) - 0xE000], text)
    return text.replace("&", "＆").replace("#", "＃")


def sentences(text):
    """1文1行(句点の後で改行)。"""
    return [s for s in re.split(r"(?<=。)", text) if s.strip()]


def paragraph(lines, mark="⑧"):
    text = ""
    for raw in lines:
        line = raw.strip()
        hard = raw.endswith("  ")
        if text and not re.match(r"[　-鿿＀-￯]", line[:1]) and not re.search(r"[　-鿿＀-￯]$", text):
            text += " "
        text += line + ("\uF000" if hard else "")
    text = inline(text)
    parts = []
    for piece in text.split("\uF000"):
        parts.extend(sentences(piece))
        if parts:
            parts[-1] += "#"  # 行末の空白2つの改行
    parts = [p.rstrip("#") for p in parts]
    return [mark + parts[0]] + parts[1:-1] + [parts[-1] + "㊿#"] if len(parts) > 1 else [mark + parts[0] + "㊿#"]


def convert(lines):
    out = []
    i = 0
    title = re.sub(r"^# ", "", lines[0]).strip()
    out += ["名称#", "④" + inline(title) + "㊿#", "#", "はじめに#"]
    i = 1
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        fence = FENCE.match(line)
        if fence:
            i += 1
            body = []
            while i < len(lines) and not FENCE.match(lines[i]):
                body.append(lines[i])
                i += 1
            i += 1
            for b in body:
                out.append("⑫  " + b.replace("&", "＆").replace("#", "＃") + "㊿#")
            out.append("#")
            continue
        heading = re.match(r"(#{2,6}) (.*)", line)
        if heading:
            level = len(heading.group(1))
            name = inline(heading.group(2))
            if level == 2:
                out += ["#", name + "#", "#"]
            elif level == 3:
                out += ["④" + name + "⊥㊿#", "#"]
            else:
                out += ["⑥<b>" + name + "</b>㊿#", "#"]
            i += 1
            continue
        if line.lstrip().startswith("|"):
            rows = []
            while i < len(lines) and lines[i].lstrip().startswith("|"):
                rows.append(lines[i])
                i += 1
            for n, row in enumerate(rows):
                if n == 1:
                    continue
                cells = [inline(c.strip()) for c in row.strip().strip("|").split("|")]
                out.append("⑧" + "：".join(cells) + "㊿#")
            out.append("#")
            continue
        m = BULLET.match(line) or NUMBER.match(line)
        if m:
            depth = len(m.group(1)) // 2
            mark = "⑩" if depth == 0 else "⑭"
            head = "・" if BULLET.match(line) else m.group(2) + ". "
            item = [m.group(m.lastindex)]
            i += 1
            while i < len(lines) and lines[i].strip() and not BULLET.match(lines[i]) \
                    and not NUMBER.match(lines[i]) and not FENCE.match(lines[i]):
                item.append(lines[i])
                i += 1
            text = paragraph(item, mark)
            text[0] = mark + head + text[0][1:]
            out += text
            if i >= len(lines) or not lines[i].strip():
                out.append("#")
            continue
        para = [line]
        i += 1
        while i < len(lines) and lines[i].strip() and not FENCE.match(lines[i]) \
                and not re.match(r"#{1,6} ", lines[i]) and not lines[i].lstrip().startswith("|") \
                and not BULLET.match(lines[i]):
            para.append(lines[i])
            i += 1
        out += paragraph(para)
        out.append("#")
    return out


def main():
    source = Path(sys.argv[1])
    target = Path(sys.argv[2]) if len(sys.argv) > 2 else source.with_name(source.stem + "_.txt")
    lines = source.read_text(encoding="utf-8").split("\n")
    target.write_text("\n".join(convert(lines)) + "\n", encoding="utf-8")
    print(target)


if __name__ == "__main__":
    main()
