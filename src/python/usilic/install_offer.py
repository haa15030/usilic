"""起動時の、足りないプログラムのインストールの案内(C++のmain.cppのofferGroffInstallOnce())。

groff・mg・info・7-Zip・w3m等(macOSはMacPortsのport、FreeBSDはpkg、LinuxはDebian系がapt・Fedoraがdnf・Archがpacman・openSUSEがzypper・Gentooがemerge)と、-gの既定のフォント(IPAゴシック、
LinuxはNoto CJKも)のうち、見つからないものをSHELLで入れる。

案内はインストールを確認なしで実行するので、起動のたびには実行しない(C++の項目1213)。実行するのは最初の起動と、
その次の起動で1回だけ(最初の起動で入らなかったもの、~/.usilic/install-offeredの「retry:名前」の行)。ほかの起動では、
見つからないものをモードラインに「見つかりません: …」と出すだけ(実行しない)。
"""
import os
import re
import subprocess
import sys

RETRY_PREFIX = 'retry:'

# {コマンド名, パッケージ名}
if sys.platform == 'darwin':
    # どのMacもMacPortsで入れる(C++の項目1266)。portの名前は7-Zipが7zip(コマンド名は7zz)。fc-list(^J^Fの一覧・IPAゴシックを
    # 探す)はMacPortsのSDL2では入らないので(C++の項目1246)
    TOOLS = [('groff', 'groff'), ('mg', 'mg'), ('info', 'texinfo'), ('7zz', '7zip'), ('w3m', 'w3m'),
             ('fc-list', 'fontconfig')]
elif sys.platform.startswith('freebsd'):
    # pkgの名前。unzipはベースシステムに入っている。python3(narou2epub・url2pdf)はFreeBSDには最初から無い
    TOOLS = [('groff', 'groff'), ('mg', 'mg'), ('info', 'texinfo'), ('7zz', '7-zip'), ('w3m', 'w3m'),
             ('python3', 'python3')]
else:
    # mpv(C++の2026-11-25): UbuntuのGNOMEの既定の動画プレイヤーはH.264のcodecが無いと再生できない
    TOOLS = [('groff', 'groff'), ('mg', 'mg'), ('info', 'info'), ('7z', 'p7zip-full'), ('w3m', 'w3m'),
             ('unzip', 'unzip'), ('mpv', 'mpv')]

# Linuxのパッケージ管理ごとの名前(Debian系の名前から、C++のlinuxPackageName()、項目1574)。Fedora・Archの7-Zipは7zip
# (コマンド名は7zz)、Archのinfoはtexinfoに入っている。フォントはNoto CJK・IPAゴシックの名前。
LINUX_NAMES = {
    'dnf': {'p7zip-full': '7zip', 'fonts-noto-cjk': 'google-noto-sans-cjk-fonts', 'fonts-ipafont': 'ipa-gothic-fonts'},
    'pacman': {'info': 'texinfo', 'p7zip-full': '7zip', 'fonts-noto-cjk': 'noto-fonts-cjk',
               'fonts-ipafont': 'otf-ipafont'},
    'zypper': {'p7zip-full': '7zip', 'fonts-noto-cjk': 'vlgothic-fonts', 'fonts-ipafont': 'ipa-gothic-fonts'},
    # texinfo・w3mは別の分類にも同じ名前があるので、分類から書く(項目1613)
    'emerge': {'info': 'sys-apps/texinfo', 'w3m': 'www-client/w3m', 'p7zip-full': '7zip', 'fonts-noto-cjk': 'noto-cjk',
               'fonts-ipafont': 'ja-ipafonts'},
}

# Noto CJKの置き場所(Debian・Ubuntu、Arch、Fedora、openSUSE)
NOTO_CJK_FILES = ('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
                  '/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc',
                  '/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc',
                  '/usr/share/fonts/google-noto-sans-cjk-fonts/NotoSansCJK-Regular.ttc',
                  '/usr/share/fonts/truetype/VL-PGothic-Regular.ttf')


def linux_packager():
    """Linuxのパッケージ管理: apt-getがあればapt(Debian・Ubuntu)、無くてdnfがあればdnf(Fedora)、pacmanがあればpacman
    (Arch)、zypperがあればzypper(openSUSE、項目1597)、emergeがあればemerge(Gentoo、項目1613)。どれも無ければapt(今まで通り)。"""
    for command, name in (('apt-get', 'apt'), ('dnf', 'dnf'), ('pacman', 'pacman'),
                          ('zypper', 'zypper'), ('emerge', 'emerge')):
        if find_executable(command, include_package_defaults=False):
            return name
    return 'apt'


def linux_package_name(debian_name, packager=None):
    return LINUX_NAMES.get(packager or linux_packager(), {}).get(debian_name, debian_name)


def find_executable(name, include_package_defaults=True):
    """C++のfindExecutableIn(): PATH(と、FinderからでもMacPorts・Homebrewの既定の場所)。"""
    dirs = [d for d in os.environ.get('PATH', '').split(':') if d]
    if include_package_defaults:
        dirs += ['/opt/local/bin', '/opt/homebrew/bin', '/usr/local/bin']
    for d in dirs:
        candidate = os.path.join(d, name)
        if os.access(candidate, os.X_OK) and not os.path.isdir(candidate):
            return candidate
    return ''


def ipa_gothic_font_path():
    home = os.path.expanduser('~')
    for name in ('ipag.ttc', 'ipag.ttf'):
        for d in (os.path.join(home, 'Library', 'Fonts'), '/Library/Fonts', '/usr/share/fonts/opentype/ipafont-gothic',
                  '/usr/share/fonts/truetype/ipafont-gothic'):
            if os.path.isfile(os.path.join(d, name)):
                return os.path.join(d, name)
    try:
        out = subprocess.run(['fc-list', '-f', '%{file}\n', ':family=IPAGothic'], capture_output=True,
                             text=True).stdout
    except OSError:
        return ''
    path = out.split('\n', 1)[0]
    return path if path and os.path.isfile(path) else ''


def groff_usable():
    """groffの-Kutf8(preconv)は1.20から。それより古いgroff(Big Sur付属の1.19.2等)はHELP.1を組めないので、無いのと同じに
    数える(C++の項目1248)。版が読めなければ使えるものとみなす。"""
    groff = find_executable('groff')
    if not groff:
        return False
    try:
        out = subprocess.run([groff, '--version'], capture_output=True, text=True).stdout
    except OSError:
        return True
    m = re.search(r'version (\d+)\.(\d+)', out)
    if not m:
        return True
    major, minor = int(m.group(1)), int(m.group(2))
    return major > 1 or (major == 1 and minor >= 20)


def missing_packages():
    missing = []
    linux = sys.platform != 'darwin' and not sys.platform.startswith('freebsd')
    packager = linux_packager() if linux else ''
    for command, package in TOOLS:
        if linux:
            package = linux_package_name(package, packager)
        found = groff_usable() if command == 'groff' else bool(find_executable(command))
        if command in ('7zz', '7z'):
            found = bool(find_executable('7z') or find_executable('7zz'))
        if not found:
            missing.append(package)
    if sys.platform == 'darwin':
        if not ipa_gothic_font_path():
            missing.append('font-ipafont')  # MacPortsにはportが無いので配布元から(install_command())
    elif not sys.platform.startswith('freebsd'):
        if not any(os.path.exists(p) for p in NOTO_CJK_FILES):
            missing.append(linux_package_name('fonts-noto-cjk', packager))
        if not ipa_gothic_font_path():  # -gの既定のIPAゴシックはLinuxでも先に使う(C++の2026-11-25)
            missing.append(linux_package_name('fonts-ipafont', packager))
    return missing


def install_command_for(packages):
    """パッケージを入れるコマンド(C++のinstallCommand())。#の注釈は付けない(zshは打ち込んだ行の#を注釈にしない、
    C++の項目1238)。"""
    if not packages:
        return ''
    if sys.platform == 'darwin':
        if not find_executable('port'):  # MacPortsが無ければそのページを開く(.pkgはSHELLの外で入れる)
            return 'open https://www.macports.org/install.php'
        command = ''
        rest = [p for p in packages if p != 'font-ipafont']
        if 'font-ipafont' in packages:  # IPAの配布元のzipを~/Library/Fontsへ(ユーザーごと、sudo不要)
            command = ('curl -fL -o /tmp/IPAfont00303.zip https://moji.or.jp/wp-content/ipafont/IPAfont/IPAfont00303.zip'
                       ' && unzip -o -q /tmp/IPAfont00303.zip -d /tmp && mkdir -p ~/Library/Fonts'
                       ' && cp /tmp/IPAfont00303/*.ttf ~/Library/Fonts/')
        if rest:
            # -N: 依存するportの「Continue? [Y/n]」を省く。2>&1 | cat: 端末でなくすと進み具合の行を上書きしない(C++の項目1235)
            command += ('; ' if command else '') + 'sudo port -N install ' + ' '.join(rest) + ' 2>&1 | cat'
        return command
    if sys.platform.startswith('freebsd'):
        if find_executable('sudo'):
            return 'sudo pkg install -y ' + ' '.join(packages)
        return "su -m root -c 'pkg install -y " + ' '.join(packages) + "'"
    packager = linux_packager()
    if packager == 'dnf':  # --skip-unavailable: 無い名前があっても残りは入れる(dnf5、Fedora 41から)
        return 'sudo dnf install -y --skip-unavailable ' + ' '.join(packages)
    if packager == 'pacman':  # --needed: 入っているものは入れ直さない。--noconfirm: 確認を省く
        return 'sudo pacman -S --needed --noconfirm ' + ' '.join(packages)
    if packager == 'zypper':
        return 'sudo zypper --non-interactive install ' + ' '.join(packages)
    if packager == 'emerge':  # --noreplace: 入っているものは入れ直さない。--getbinpkg: できるだけバイナリで
        return 'sudo emerge --noreplace --getbinpkg ' + ' '.join(packages)
    return 'sudo apt install -y ' + ' '.join(packages)


def plan(usilic_dir, first_start=False):
    """案内するなら(最初のコマンド, 続きのコマンドを返す関数かNone, 案内できた時に印を書く関数, 回数)、実行しないなら
    ('', None, None, 見つからないものの名前(「, 」でつなぐ、無ければ空))。"""
    marker = os.path.join(usilic_dir, 'install-offered')
    retry = set()
    try:
        with open(marker, encoding='utf-8') as f:
            retry = {line.strip()[len(RETRY_PREFIX):] for line in f if line.startswith(RETRY_PREFIX)}
    except OSError:
        pass
    missing_now = missing_packages()
    to_offer = [p for p in missing_now if first_start or p in retry]
    if not to_offer:
        try:  # 印は実行の前にしか役に立たないので消す(入った後で消したものが、後の起動で黙って実行されないように)
            os.remove(marker)
        except OSError:
            pass
        return '', None, None, ', '.join(missing_now)

    def install_command():
        return install_command_for([p for p in missing_packages() if p in to_offer])

    command = install_command()
    if not command:
        return '', None, None, ''

    def on_offered():
        """最初の起動で実行した分は、次の起動にもう一度の印を付ける(入れば見つからないものに出ないので実行されない)。
        もう一度の分は消す。"""
        try:
            os.makedirs(usilic_dir, exist_ok=True)
            with open(marker, 'w', encoding='utf-8') as f:
                if first_start:
                    for package in to_offer:
                        f.write(RETRY_PREFIX + package + '\n')
        except OSError:
            pass
    follow_up = None if command.startswith('open https://www.macports.org/') else install_command
    return command, follow_up, on_offered, 3 if first_start else 1
