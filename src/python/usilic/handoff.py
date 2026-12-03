"""SHELLで打った`usilic パス`・`… | usilic`・manの$PAGERを、そのSHELLを動かしている親のusilicへ渡す
(C++のmain.cppのtryHandoffToParentShell()と、Application::pollShellHandoff())。

待ち合わせの場所はC++と同じ/tmp/.usilic-shell/s.<uid>.<bashのpid>なので、Python版のSHELLで打ったC++版の
`usilic`も、C++版のSHELLで打った`usilic-py`も、同じ形で親へ渡る。
- パス: 子は絶対パスを1行に1つ書いたファイルを置き、親が拾って消すのを待つ(2秒待っても消えなければ自分で開く)。
- 標準入力: 子はUnixドメインのソケットで待ち、親がつないだら標準入力を流し込む(2秒つながらなければ自分で開く)。
"""
import os
import select
import socket
import stat
import sys
import time

DIRECTORY = '/tmp/.usilic-shell'


def rendezvous_path(pid):
    return os.path.join(DIRECTORY, 's.%d.%d' % (os.getuid(), pid))


def try_handoff_to_parent_shell(argv):
    """SHELLの中で起動された時(USILIC)、親へ渡せたらTrue(この起動はすぐ終わる)。argvは引数(プログラム名は除く)。"""
    if sys.platform == 'win32' or not os.environ.get('USILIC'):
        return False
    if any(a in ('-m', '-n', '-e', '-h') for a in argv):  # 画面を使わずに終わるものはその場で
        return False
    rendezvous = os.getppid()
    handoff = os.environ.pop('USILIC_HANDOFF', '')
    if handoff.isdigit():
        rendezvous = int(handoff)
    positional, i = [], 0
    while i < len(argv):
        a = argv[i]
        if a in ('-c', '-g'):
            pass
        elif a in ('-s', '-S', '-d', '-D'):
            while i + 1 < len(argv) and argv[i + 1].isdigit():
                i += 1
        elif len(a) == 2 and a[0] == '-' and a[1] in 'fFwWbBlLz':
            i += 1
        elif a == '--usilic-pager':  # manの$PAGER(SHELLの設定がbashのpidを付ける)
            if i + 1 < len(argv) and argv[i + 1].isdigit():
                rendezvous = int(argv[i + 1])
            i += 1
        else:
            positional.append(a)
        i += 1
    try:
        os.makedirs(DIRECTORY, mode=0o755, exist_ok=True)
    except OSError:
        return False
    path = rendezvous_path(rendezvous)
    if not positional and not sys.stdin.isatty():
        return _send_stdin(path)
    if positional:
        resolved = '\n'.join(os.path.normpath(os.path.abspath(a)) for a in positional)
    else:
        resolved = os.getcwd()
    temporary = '%s.tmp.%d' % (path, os.getpid())
    try:
        with open(temporary, 'w', encoding='utf-8', errors='surrogateescape') as f:
            f.write(resolved + '\n')
        os.replace(temporary, path)
    except OSError:
        return False
    for _ in range(100):  # 親が拾えば消える
        if not os.path.exists(path):
            return True
        time.sleep(0.02)
    try:  # 誰も拾わなかった: 後始末して自分で開く
        os.unlink(path)
    except OSError:
        pass
    return False


def _send_stdin(path):
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        try:
            os.unlink(path)
        except OSError:
            pass
        server.bind(path)
        server.listen(1)
    except OSError:
        server.close()
        return True
    if not select.select([server], [], [], 2.0)[0]:  # 親がつながない(manの$PAGERと奪い合って負けた等)
        server.close()
        return False
    client, _ = server.accept()
    server.close()
    try:
        os.unlink(path)
    except OSError:
        pass
    try:
        stdin = sys.stdin.buffer
        while True:
            data = stdin.read1(65536) if hasattr(stdin, 'read1') else stdin.read(65536)
            if not data:
                break
            client.sendall(data)
    except OSError:
        pass
    client.close()
    return True


def poll(shell_pid):
    """親の側: SHELLのbash(shell_pid)の待ち合わせの場所を見る。('stream', 読むファイル)・('path', 絶対パス)・None。"""
    path = rendezvous_path(shell_pid)
    try:
        st = os.stat(path)
    except OSError:
        return None
    if stat.S_ISSOCK(st.st_mode):
        client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            client.connect(path)
        except OSError:
            client.close()
            return None
        stream = client.makefile('rb')
        client.close()  # makefile()が持つ分は残る
        return 'stream', stream
    try:
        with open(path, encoding='utf-8', errors='surrogateescape') as f:
            resolved = f.readline().rstrip('\n')
        os.unlink(path)
    except OSError:
        return None
    return ('path', resolved) if resolved else None
