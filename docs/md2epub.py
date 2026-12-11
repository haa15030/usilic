#!/usr/bin/env python3
# MarkdownをEPUB3にする(md2html.pyの変換をそのまま使う。外部のライブラリは使わない)。
# 使い方: python3 md2epub.py BUILD.md [../doc/BUILD.epub]
#
# ##の章ごとに1つのXHTMLにし、目次(nav.xhtml)は##・###・####の入れ子。最後の「コピペ集」も
# md2html.pyと同じく本文から作る。章をまたぐリンク(#k番号等)は「chNN.xhtml#id」に書き換える。
# 表紙はHELP.epubと同じusilicのアイコン(2026-12-11、ユーザーの方針「最終的にはHELP同様BUILD.epubを作成したい」)。
import datetime
import html
import re
import sys
import uuid
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

import md2html

COVER = Path(__file__).resolve().parent.parent / "src/cpp/packaging/usilic_icon_256.png"

CSS = """
body { font-family: sans-serif; line-height: 1.7; }
h1 { font-size: 1.5em; }
h2 { font-size: 1.3em; border-bottom: 1px solid #888; }
h3 { font-size: 1.1em; }
h4 { font-size: 1em; }
.item { color: #0097a7; }
.item-orange { color: #d9480f; }
code, pre, em { font-family: monospace; }
code { color: #b35900; }
pre { background: #f2f2f2; border: 1px solid #ccc; padding: .4em .6em; white-space: pre-wrap; }
pre code { color: inherit; }
pre.key { font-style: italic; }
p.note { color: #555; font-size: .92em; }
.from { margin: 1.4em 0 .2em; font-weight: bold; }
.lead { margin: .6em 0 0; font-size: .85em; color: #555; }
table { border-collapse: collapse; }
th, td { border: 1px solid #aaa; padding: .2em .5em; vertical-align: top; }
"""


def xhtml(title, body):
    return ('<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE html>\n'
            '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" '
            'xml:lang="ja" lang="ja">\n<head><meta charset="UTF-8"/><title>%s</title>'
            '<link rel="stylesheet" type="text/css" href="../Style/style.css"/></head>\n<body>\n%s\n</body>\n</html>\n'
            % (html.escape(title), body))


def to_xml(fragment):
    """md2html.pyのHTMLをXHTMLにする(空の要素を閉じ、表の外枠のdivはそのまま)。"""
    fragment = re.sub(r"<br>", "<br/>", fragment)
    return fragment


def main():
    source = Path(sys.argv[1])
    target = Path(sys.argv[2]) if len(sys.argv) > 2 else source.with_suffix(".epub")
    lines = source.read_text(encoding="utf-8").split("\n")
    title = re.sub(r"^# ", "", lines[0])
    md2html.HEADINGS.clear()
    md2html.KEYS.clear()
    body = md2html.parse(lines)
    copies = md2html.copy_paste()
    if copies:
        body += "\n" + copies
        md2html.HEADINGS.append((2, "copy", "コピペ集"))
    body = to_xml(body)

    # ##で章に分ける。最初の##の前(題名と前書き)は「はじめに」。
    parts = re.split(r'(?=<h2 id=")', body)
    chapters = []
    for i, part in enumerate(parts):
        m = re.match(r'<h2 id="([^"]+)">(.*?)</h2>', part)
        name = re.sub(r"<[^>]+>", "", m.group(2)) if m else "はじめに"
        chapters.append(("ch%02d.xhtml" % i, html.unescape(name), part))
    where = {}
    for file, _, part in chapters:
        for hid in re.findall(r'\sid="([^"]+)"', part):
            where[hid] = file
    fixed = []
    for file, name, part in chapters:
        part = re.sub(r'href="#([^"]+)"', lambda m: 'href="%s#%s"' % (where.get(m.group(1), file), m.group(1)), part)
        page = xhtml(name, part)
        ET.fromstring(page.encode("utf-8"))  # XHTMLとして読めるか(読めなければここで止まる)
        fixed.append((file, name, page))

    # 目次(##・###・####の入れ子)
    def nav_items(items):
        out = []
        i = 0
        while i < len(items):
            level, hid, text = items[i]
            j = i + 1
            while j < len(items) and items[j][0] > level:
                j += 1
            link = '<a href="%s#%s">%s</a>' % (where.get(hid, "ch00.xhtml"), hid, re.sub(r"<[^>]+>", "", text))
            inner = "<ol>%s</ol>" % nav_items(items[i + 1:j]) if j > i + 1 else ""
            out.append("<li>%s%s</li>" % (link, inner))
            i = j
        return "".join(out)

    nav = xhtml("目次", '<nav epub:type="toc" id="toc">\n<h2>目次</h2>\n<ol>\n<li><a href="cover.xhtml">表紙</a></li>\n'
                '<li><a href="ch00.xhtml">はじめに</a></li>\n%s\n</ol>\n</nav>' % nav_items(md2html.HEADINGS))
    ET.fromstring(nav.encode("utf-8"))
    cover = xhtml(title, '<div style="text-align:center"><img src="../Images/usilic.png" alt="%s"/></div>'
                  % html.escape(title))
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    ident = uuid.uuid5(uuid.NAMESPACE_URL, "usilic:" + source.name)
    manifest = "".join('<item id="%s" href="Text/%s" media-type="application/xhtml+xml"/>\n' % (f[:-6], f)
                       for f, _, _ in fixed)
    spine = "".join('<itemref idref="%s"/>\n' % f[:-6] for f, _, _ in fixed)
    opf = ('<?xml version="1.0" encoding="UTF-8"?>\n'
           '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="ja">\n'
           '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n'
           '<dc:identifier id="id">urn:uuid:%s</dc:identifier>\n<dc:title>%s</dc:title>\n'
           '<dc:language>ja</dc:language>\n<meta property="dcterms:modified">%s</meta>\n</metadata>\n<manifest>\n'
           '<item id="nav" href="Text/nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>\n'
           '<item id="css" href="Style/style.css" media-type="text/css"/>\n'
           '<item id="cover-image" href="Images/usilic.png" media-type="image/png" properties="cover-image"/>\n'
           '<item id="cover" href="Text/cover.xhtml" media-type="application/xhtml+xml"/>\n%s</manifest>\n'
           '<spine page-progression-direction="ltr">\n<itemref idref="cover"/>\n%s</spine>\n</package>\n'
           % (ident, html.escape(title), now, manifest, spine))
    container = ('<?xml version="1.0" encoding="UTF-8"?>\n'
                 '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
                 '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>'
                 '</rootfiles>\n</container>\n')
    with zipfile.ZipFile(target, "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/epub+zip", compress_type=zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", container, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/content.opf", opf, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/Style/style.css", CSS, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/Text/nav.xhtml", nav, compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("OEBPS/Text/cover.xhtml", cover, compress_type=zipfile.ZIP_DEFLATED)
        if COVER.is_file():
            z.write(COVER, "OEBPS/Images/usilic.png", compress_type=zipfile.ZIP_STORED)
        for file, _, page in fixed:
            z.writestr("OEBPS/Text/" + file, page, compress_type=zipfile.ZIP_DEFLATED)
    print(target)


if __name__ == "__main__":
    main()
