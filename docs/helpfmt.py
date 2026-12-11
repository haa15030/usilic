# BUILD_.txt(HELPの原稿と同じ書式)とBUILD.md(Markdown)の間の決まり。md2help.py・help2md.pyが使う。
#
# BUILD_.txtの書き方(2026-12-11、HELP_.txt・U_.txtの書式に、BUILD.mdへ戻すための決まりを足したもの):
#   名称# / ④題名㊿#         題名(# 題名)
#   はじめに#                 最初の章の前の前書き
#   章の名前#                 行頭の見出し(## 章)
#   ④節の名前⊥㊿#            節(### 節)
#   ⑥<b>小節の名前</b>㊿#     小節(#### 小節)
#   ⑧段落                     1文1行。段落の途中の改行は行末に#、最後の行は㊿#。空の行は#だけ
#   ⑩・項目 / ⑩1. 項目        箇条書き・番号付き(⑭は1段深い入れ子)
#   ⑪段落 / ⑮段落            箇条書きの中の続きの段落(⑪は⑩の中、⑮は⑭の中)
#   ⑨セル｜セル｜セル㊿#      表の行(最初の行が見出し)
#   ⑫  コマンド㊿#           打ち込むコマンドの枠(BUILD.htmlのコピペ集に入る、斜体)。1行ずつ
#   ⑬  文字㊿#               画面に出る文字等の枠(コピペ集には入らない)
#   ⑯・⑰                    ⑫・⑬の、箇条書きの中にあるもの
#   ≪…≫                     文の中のコマンド・ファイル名(BUILD.htmlの茶色の等幅。EPUBでは外す)
#   【…】                     インストーラの設定項目名(BUILD.htmlの色。Linuxの章はオレンジ、ほかは水色)
#   <b>…</b>・<i>…</i>        太字・斜体(斜体は打ち込むキーとコマンド)
#   ＆・＃                     &・#(bu.shが行をつなぐ印・改行の印に使うので全角で書く。bu.shが半角に戻す)
#   ＣＰ等の全角               bu.plが太字・下線にする語が別の語の中にある時(DHＣＰ等。bu.shが半角に戻す)
import re

WIDE = re.compile(r"[　-鿿＀-￯]")
BREAK = ""
CODE_OPEN, CODE_CLOSE = "≪", "≫"
PARA_MARK = "⑧"
TABLE_MARK = "⑨"
LIST_MARK = {0: "⑩", 1: "⑭"}
CONT_MARK = {0: "⑪", 1: "⑮"}
CODE_MARK = {("key", False): "⑫", ("other", False): "⑬", ("key", True): "⑯", ("other", True): "⑰"}
SPAN_COLOR = {"linux": "e95420", "other": "0097a7"}

# bu.plが太字(@p_B)・下線(@p_U)にする語のうち、bu.shが全角から半角へ戻すもの。
REVERSIBLE = {"CPU": "ＣＰＵ", "CP": "ＣＰ", "MV": "ＭＶ", "RM": "ＲＭ", "KEY": "ＫＥＹ", "FILE": "ＦＩＬＥ",
              "URL": "ＵＲＬ", "mode": "ｍｏｄｅ", "EPUB": "ＥＰＵＢ", "HELP": "ＨＥＬＰ", "EXIT": "ＥＸＩＴ",
              "FONT": "ＦＯＮＴ", "MACRO": "ＭＡＣＲＯ", "TOOL": "ＴＯＯＬ", "narou2epub": "ｎａｒｏｕ２ｅｐｕｂ",
              "usilicrc": "ｕｓｉｌｉｃｒｃ"}
MODE_WORDS = {"KEY", "HELP", "EPUB", "EXIT", "FONT", "MACRO", "TOOL"}  # 単独ならusilicのモード名として太字のまま


def guard(text):
    """bu.plに太字・下線にされたくない所を全角にする。"""
    def fix(m):
        out = m.group(0)
        for key in sorted(REVERSIBLE, key=len, reverse=True):
            if key in out and not (out == key and key in MODE_WORDS):
                out = out.replace(key, REVERSIBLE[key])
        return out
    return re.sub(r"[A-Za-z0-9_]+", fix, text)


def unguard(text):
    for key in sorted(REVERSIBLE, key=lambda k: len(REVERSIBLE[k]), reverse=True):
        text = text.replace(REVERSIBLE[key], key)
    return text


def protect(text):
    return text.replace("&", "＆").replace("#", "＃")


def unprotect(text):
    return text.replace("＆", "&").replace("＃", "#")
