"""ush.pyの入口: 引数(U.shと同じ)・問い(_ask)・ログ(/tmp/log.*の代わり、終わる時に/opt/U.log_日付へ)。"""
import datetime
import sys

from . import PORTED
from .env import Env
from .fs import MountError, fs
from .options import add_strage, change_root, file_system, next_host, page_with_usilic, verbose
from .packages import output_u
from .save import save
from .desktop import desktop_select, erase_base
from .kernel import kernel_remake
from .usb import make_usb
from .update import update_base
from .boot import rc_local_only
from .prepare import InChroot, prepare as prepare_system
from .system import System


class Ask:
    """_ask(): --ans=の答えを問いの順に。尽きたら既定(番号の問いは空=選ばない、Y/nはn・N)。前から答えを
    渡されていなければ端末(/dev/tty)から読む。"""

    def __init__(self, answers, batch, out):
        self.answers = list(answers)
        self.batch = batch
        self.out = out

    def __call__(self, question, default=''):
        if self.batch:
            value = self.answers.pop(0) if self.answers else default
            self.out(question + value)
            return value
        try:
            with open('/dev/tty') as tty:
                sys.stdout.write(question)
                sys.stdout.flush()
                return tty.readline().rstrip('\n')
        except OSError:
            return default


class Log:
    """U.shの/tmp/log.*(終わる時に出して、/opt/U.log_日付へ。RAMDISKならDEBIAN区画の/opt/U.log_日付へも)。"""

    def __init__(self):
        self.lines = []

    def add(self, text):
        self.lines.append(text)

    def save(self, env, out):
        if not self.lines:
            return
        text = ''.join(l + '\n' for l in self.lines)
        for line in self.lines:
            out(line)
        name = 'U.log_' + datetime.date.today().isoformat()
        system = env.system
        system.append_text('/opt/' + name, text)
        if env.on_ramdisk:
            mounted = system.is_mountpoint(env.mnt_debian)
            if mounted or fs(env, Log(), 'mount', env.mnt_debian, try_only=True, wait=0):
                system.append_text(env.mnt_debian + '/opt/' + name, text)
                if not mounted:
                    system.run(['umount', env.mnt_debian])


def parse(argv):
    """[オプション, 引数...]・答え・前から使うか(--list・--ans=・--batch)。"""
    words, answers, batch = [], [], False
    for a in argv:
        if a in ('--list', '--batch'):
            batch = True
        elif a.startswith('--ans='):
            batch = True
            answers.append(a[len('--ans='):])
        else:
            words.append(a)
    return words, answers, batch


def options_help(env):
    """オプションが無い時の一覧(U.shのmainと同じく、ホストに合わせて。名前の順)。"""
    gb = env.rescue_gb
    o = "  -o(utput_u) . or filename"
    ip_items = ['  -i(nstall_u) filename', '  -p(urge_u) filename']
    if env.on_wsl:
        items = ['  -k(ernel_remake) - or %d or ??' % gb, o] + ip_items
    elif env.on_ramdisk:
        items = ['  -c(hange_root) [/mnt/usb]', '  -f(ile_system) [-] : /mnt/No.',
                 '  -d(esktop) : on ??GB-* (8GB~, STRAGE; on a desktop host: from a text console)',
                 '  -k(ernel_remake) . or - or / or ?? (STRAGE)', '  -m(ake_usb) device [-]', '  -n(ext_host)', o, ip_items[0], ip_items[1],
                 '  -s(ave_host) name [.] or . (without STRAGE: %dGB-rescue only)' % gb, '  -a(dd_strage)']
    elif env.on_none:
        items = []
        if env.system.exists('/opt/BASE.u'):
            items = ['  -c(hange_root) [/mnt/usb]', '  -e(rase_base)',
                     '  -k(ernel_remake) . or - or / or %d or ??' % gb, '  -n(ext_host)', o] + ip_items
        items += ['  -f(ile_system) [-] : /mnt/No.', '  -u(pdate_base)', '  -a(dd_strage)']
    elif env.on_toram:
        items = [o] + ip_items
    else:
        items = ['  -f(ile_system) [-] : /mnt/No.', '  -k(ernel_remake) . or - or %d or ??' % gb, '  -n(ext_host)', o, ip_items[0], ip_items[1],
                 '  -u(pdate_base) : TORAM (dracut)', '  -a(dd_strage)']
    return sorted(items + ['  -v(ervose)'])


def run(argv, system=None, uname=None, out=None, prepare=True):
    system = system or System()
    if out is None:
        def out(text):
            print(text, flush=True)
    words, answers, batch = parse(argv)
    if not words:  # オプションが無ければ一覧(前から使う時はそれだけ)、端末なら選んでもらう
        env = Env(system, uname)
        for line in options_help(env):
            out(line)
        if batch:
            return 0
        chosen = Ask([], False, out)('Option: -').split()
        if not chosen:
            return 0
        words = ['-' + chosen[0]] + chosen[1:]
    if words[0] not in PORTED:
        out('ush: %s: not in the Python version yet (use /opt/U.sh). Ported: %s'
            % (words[0] if words else '(none)', ' '.join(PORTED)))
        return 2
    if system.euid() != 0:
        out('ush: run as root (sudo).')
        return 1
    env = Env(system, uname)
    log = Log()
    ask = Ask(answers, batch, out)
    option, args = words[0], words[1:]
    code = 0
    again = False  # -vのusilicを^J^Rで終えた: 終わった後に「. U」と同じ一覧を出し直す
    try:
        if prepare and option not in ('-o', '-i', '-p'):  # U.shのmainの始め(-o・-i・-pはその前に動く)
            prepare_system(env, log, option, out)
        if option == '-v':
            again = verbose(env, log, ask, out, lambda text: page_with_usilic(env, text))
        elif option == '-f':
            file_system(env, log, args, ask, out)
        elif option == '-a':
            add_strage(env, log, ask, out)
        elif option == '-n':
            next_host(env, log, ask, out)
        elif option == '-o':
            output_u(env, log, args, out, backup=True)
        elif option in ('-i', '-p'):  # もとの「-o 名前 -i」「-o 名前 -p」
            if not args or args[0] == '.':
                log.add("%s: Please type '. U %s filename'[Enter]" % (option, option))
            else:
                output_u(env, log, [args[0], option], out)
        elif option == '-c':
            change_root(env, log, args, out)
        elif option == '-s':
            save(env, log, option, args, out)
        elif option == '-d':
            desktop_select(env, log, option, ask, out)
        elif option == '-e':
            erase_base(env, log, option, ask, out)
        elif option == '-k':
            kernel_remake(env, log, option, args, out)
        elif option == '-m':
            make_usb(env, log, option, args, ask, out)
        elif option == '-u':
            update_base(env, log, option, ask, out)
        elif option == '-r':
            rc_local_only(env, log, option, out)
    except MountError:
        code = 1
    except InChroot:
        return 1
    finish(env, log)  # 終える時にアンマウントしない(2026-12-03、全部外すのは「-f -」)
    log.save(env, out)
    if again:  # シェルの側(「. U」の画面)へ戻る
        return run([], system=system, uname=uname, out=out, prepare=prepare)
    return code


def unmount_all(env, log):
    """「-f -」: 「. U」が終える時に外さなくなったもの(2026-12-03): ビルド用イメージ・STRAGE・(RAMDISKなら)/boot/efi・DEBIAN区画。"""
    from .fs import is_mounted
    system = env.system
    dirs = ['/opt/build']
    if env.strage and env.strage != env.mnt_debian:
        dirs.append(env.strage)
    if env.on_ramdisk:
        dirs += ['/boot/efi', env.mnt_debian]
    try:
        for d in dirs:
            if is_mounted(system, d):
                fs(env, log, 'umount', d, wait=0)
    except MountError:
        pass


def finish(env, log):
    system = env.system
    if system.isdir(env.tmp) and not any(m.startswith(env.tmp + '/') for _, m, _, _ in system.mounts()):
        system.run(['rm', '-rf', env.tmp])


def main():
    sys.exit(run(sys.argv[1:]))
