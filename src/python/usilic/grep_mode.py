"""FGREP/EGREP(C++のgrep_mode.cppのGrepMode、画面の中で一致の間を移る形)。

C++版と同じく、見ている画面の行を`grep -Fne`/`grep -Ene`の標準入力へ渡し、`-n`の行番号を画面の行の番号と
して使う。行の中の改行とNULは空白にする(joinLinesForGrep()、docs/CHANGES.md項目1002)。一致した位置(色を
付ける所)は、Pythonのreで求める(EREとPythonのreは、よく使う形では同じ)。
"""
import os
import re
import subprocess

FIXED, REGEX = 'Fixed', 'Regex'


def join_lines_for_grep(lines):
    """joinLinesForGrep(): 1行ずつ\\nでつなぐ。行の中の\\nとNULは空白(1字を1字に)。"""
    return ''.join(line.replace('\n', ' ').replace('\0', ' ') + '\n' for line in lines)


def grep_line_indices(lines, pattern, syntax):
    """一致した行(0始まり)の並び。grepが使えなければNone、パターンの誤りもNone。"""
    argv = ['grep', '-Fne' if syntax == FIXED else '-Ene', pattern]
    # 本文はいつもUTF-8なので、LANGがja_JP.eucJP等でもgrepはUTF-8で読む(C++のforceUtf8CTypeForListing、項目1199。
    # そうでないとHELPの章分けができない)
    environment = dict(os.environ, LC_CTYPE='en_US.UTF-8')
    environment.pop('LC_ALL', None)
    try:
        result = subprocess.run(argv, input=join_lines_for_grep(lines).encode('utf-8', 'surrogateescape'),
                                capture_output=True, env=environment)
    except OSError:
        return None
    if result.returncode not in (0, 1):
        return None
    out = []
    for line in result.stdout.decode('utf-8', 'replace').split('\n'):
        head = line.split(':', 1)[0]
        if head.isdigit():
            out.append(int(head) - 1)
    return out


def match_spans(text, pattern, syntax):
    """行の中の一致した所(開始, 終わり)の並び(色を付ける所)。"""
    if syntax == FIXED:
        spans, start = [], text.find(pattern)
        while pattern and start >= 0:
            spans.append((start, start + len(pattern)))
            start = text.find(pattern, start + len(pattern))
        return spans
    try:
        return [(m.start(), m.end()) for m in re.finditer(pattern, text) if m.end() > m.start()]
    except re.error:
        return [(0, len(text))]


class GrepMode:
    """画面の中での一致(ContentView::setGrepMatchHighlight()の状態)。"""

    def __init__(self):
        self.pattern = ''
        self.syntax = FIXED
        self.matches = []   # 一致した行(画面の行の番号)
        self.occurrences = []  # 一致の出現(行, (開始, 終わり))、1行に2つあれば2つ(C++のgrepInPlaceOccurrences_)
        self.current = -1   # 今いる一致(occurrencesの番号)
        self.origin = 0     # 探し始めた時のカーソル(^Gで戻る所)
        self.view = None    # 探した画面(強調はその画面だけ)
        self.persistent = False  # ^O^Sの一覧から飛んだ後も強調を残す

    def search(self, lines, pattern, syntax, origin):
        self.pattern, self.syntax, self.origin = pattern, syntax, origin
        found = grep_line_indices(lines, pattern, syntax) if pattern else []
        self.set_matches(lines, found or [])
        return found is not None

    def set_matches(self, lines, indices):
        """一致した行から出現の並びを作り、最初の一致へ(カーソルの位置に関わらず、C++版と同じ)。"""
        self.matches = list(indices)
        self.occurrences = []
        for i in self.matches:
            text = lines[i] if 0 <= i < len(lines) else ''
            spans = match_spans(text, self.pattern, self.syntax) or [(0, len(text))]  # 見つからなければ行全体
            self.occurrences += [(i, span) for span in spans]
        self.current = 0 if self.occurrences else -1

    def select_line(self, line):
        """行lineの最初の出現を今の一致に(一覧から飛んだ時)。"""
        self.current = next((k for k, (i, _) in enumerate(self.occurrences) if i == line), self.current)

    def label(self):
        return 'FGREP' if self.syntax == FIXED else 'EGREP'

    def position_text(self):
        return '%d/%d' % (self.current + 1, len(self.occurrences)) if self.occurrences else '0/0'

    def move(self, step):
        """次/前の出現へ。端では反対の端へ巡回する(C++のjumpToGrepInPlaceMatch())。"""
        if self.occurrences:
            self.current = (self.current + step) % len(self.occurrences)

    def current_line(self):
        return self.occurrences[self.current][0] if 0 <= self.current < len(self.occurrences) else None
