"""LOCATEモード(C++のlocate_mode.cppのLocateMode)。

`locate <文字列>`の結果の一覧。macOSでは~/.usilic/locate.db(自分のホームの中を自分の権限で集めた
データベース、C++のsetUserLocateDatabasePath())も引き、結果をつなぐ。名前はNFC・NFDの両方で探す
(macOSのファイル名はNFD、C++のunicodeNormalizationCandidates())。
"""
import os
import shlex
import subprocess
import sys
import unicodedata

from .content_view import Line


def normalization_candidates(query):
    out = [query]
    for form in ('NFC', 'NFD'):
        variant = unicodedata.normalize(form, query)
        if variant not in out:
            out.append(variant)
    return out


def user_database_path():
    return os.path.join(os.path.expanduser('~'), '.usilic', 'locate.db')


def user_database_argv():
    """macOS・FreeBSDだけ: 個人用のデータベースを引くコマンド(FreeBSDもBSDのlocate.mklocatedbがある、C++の項目1243)。"""
    if not (sys.platform == 'darwin' or sys.platform.startswith('freebsd')):
        return None
    return ['locate', '-d', user_database_path()]


def user_database_build_argv(network=False):
    """macOS・FreeBSDだけ: find -s ~ 外付けのボリューム | locate.mklocatedb(C++のrebuildUserLocateCommands())。
    外付けのボリューム(macOSは/Volumes、FreeBSDは/media・/mnt)も(システムのデータベースは起動ディスクだけ、C++の
    項目1242)。ネットワークのボリューム(遅く、切れていると止まる)はusilicrcのLOCATE節がon(-a)の時だけ。Time Machine・
    各ボリュームの管理用のフォルダは除く。FreeBSDは並びが崩れうるので-presortを付けない。"""
    if not (sys.platform == 'darwin' or sys.platform.startswith('freebsd')):
        return None
    if sys.platform == 'darwin':
        roots, remote, presort = '"$HOME" /Volumes', \
            '-fstype smbfs -o -fstype afpfs -o -fstype nfs -o -fstype webdav -o ', ' -presort'
    else:
        roots, remote, presort = '"$HOME" /media /mnt', '-fstype smbfs -o -fstype nfs -o ', ''
    path = user_database_path()
    tmp = path + '.tmp'
    script = ('find -s %s \\( %s-name Backups.backupdb -o -name .Spotlight-V100 -o -name .fseventsd -o -name .Trashes'
              ' -o -name .DocumentRevisions-V100 \\) -prune -o -print 2>/dev/null | /usr/libexec/locate.mklocatedb%s'
              ' > %s && mv -f %s %s && chmod 600 %s' % (
                  roots, '' if network else remote, presort, shlex.quote(tmp), shlex.quote(tmp), shlex.quote(path),
                  shlex.quote(path)))
    return ['sh', '-c', script]


class LocateMode:
    def __init__(self, view, configuration):
        self.view = view
        self.configuration = configuration
        self.query = ''
        self.results = []
        self.byte_count = 0

    def _run(self, argv, query, quiet):
        out = []
        for candidate in normalization_candidates(query):
            try:
                result = subprocess.run(argv + [candidate], capture_output=True)
            except OSError:
                return out
            if result.returncode not in (0, 1):
                continue
            for line in result.stdout.decode('utf-8', 'surrogateescape').split('\n'):
                if line and line not in out:
                    out.append(line)
        return out

    def search(self, query):
        """LocateMode::search()。システムのデータベースの後に個人用の分をつなぐ(重複は除く)。"""
        if not query:
            return False
        results = self._run(self.configuration.command_for('Locate'), query, False)
        user = user_database_argv()
        if user and os.path.exists(user_database_path()):
            for path in self._run(user, query, True):
                if path not in results:
                    results.append(path)
        self.query, self.results = query, results
        lines = [Line(p, i + 1, ellipsis=True) for i, p in enumerate(results)]
        # 無ければ行は無く、行の無い時の1行目に「検索語: No results」(反転しない、C++のsetEmptyPlaceholder())
        self.view.empty_placeholder = None if results else \
            Line(query + ': No results', None, attributes=[(len(query) + 2, len(query) + 12, 'underline')])
        self.byte_count = sum(len(p.encode('utf-8', 'surrogateescape')) + 1 for p in results)
        self.view.set_lines(lines)
        self.view.cursor_index = self.view.top_index = 0
        return True

    def start_update_db(self):
        """LocateMode::startUpdateDb(): システムの分と個人用の分を、切り離して動かす。"""
        system = self.configuration.command_for('UpdateDb')
        user = user_database_build_argv(self.configuration.locate_network)
        argv = system if not user else ['sh', '-c', ' '.join(shlex.quote(a) for a in system) + ' ; ' +
                                        ' '.join(shlex.quote(a) for a in user)]
        try:
            subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
        except OSError:
            return False
        return True

    def selected_result(self):
        i = self.view.cursor_index
        return self.results[i] if 0 <= i < len(self.results) else None
