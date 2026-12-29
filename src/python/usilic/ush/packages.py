"""-o(_output_u): 入っているパッケージの記録(/opt/名前.u)と、記録へ戻す(-p)・記録へ足す(-i)。

記録の形はU.shと同じ(dpkg --get-selectionsから、カーネル・GRUB・shim・python3等を除き、「\\tinstall」を消した行)。
U.shが作った記録(BASE.u・DEBIAN.u等)をそのまま使える。比べる時はパッケージ名(行の最初の語)で。

Arch(docs/CHANGES.md項目1578)はpacman: 記録は「pacman -Qqe」(自分で入れたもの、依存で入ったものは載せない)の1行1名前。
戻す(-p)は増えた分を依存として印を付け直し(-D --asdeps)、どこからも要らなくなったもの(-Qdt)を外すのを繰り返す。
足す(-i)は「pacman -S --needed」。

Fedora(項目1589)はdnf: 記録はDebianと同じく入っているもの全部(rpm -qaの名前)。戻す(-p)は記録に無いものを名指しで
dnf remove --no-autoremove。依存の印(dnf mark dependency)とautoremoveでは、弱い依存(Recommends・Supplements)で
つながったものが残り、402個のうち約220個が外れなかった。足す(-i)はdnf install --skip-unavailable(弱い依存は足さない)。

openSUSE(項目1597)はzypper: 記録・戻し方はFedoraと同じ。zypper removeは名指しのものだけを外す(--no-clean-deps)。
足す(-i)のzypper installは、無い名前が1つでもあると全体が止まるので、先に除く。
"""
import re

# 記録に載せないもの(U.shの_barのgrep -v。python3はRESCUEが使うので、-p・-e・-dで外さない)
# -i・-pで記録を読む時も同じものを除く(2026-11-25、直接のユーザー指摘: live環境でdpkg --get-selectionsした記録には
# linux-image・grub等があり、除かないと-iで入れてしまう)。casper・ubiquity・ubuntu-desktop-bootstrap・
# ubuntu-desktop-provisionはlive環境・インストーラのもの
EXCLUDE = [r'deinstall$', 'casper', 'ubiquity', 'ubuntu-desktop-bootstrap', 'ubuntu-desktop-provision', 'efibootmgr', 'grub', 'linux-headers', 'linux-image', 'linux-modules', 'mokutil',
           'os-prober', 'shim-helpers-amd64-signed', 'shim-signed', 'shim-unsigned', r'^python3', r'^libpython3']


# Archで記録に載せないもの(カーネル・GRUB等、Debianの上と同じ理由。pythonはRESCUEが使う)
EXCLUDE_ARCH = [r'^linux(-lts|-zen|-hardened|-rt)?$', r'^linux.*-headers$', r'^grub', r'^efibootmgr$', r'^os-prober$',
                r'^python$', r'^intel-ucode$', r'^amd-ucode$']


# Fedoraで記録に載せないもの(カーネル・GRUB等。python3-〜はデスクトップの一部なので、RESCUEが使う本体だけ。gpg-pubkeyは
# rpmの鍵でパッケージではない)。kernel-headers・kernel-develは普通のパッケージとして扱う
EXCLUDE_FEDORA = [r'^kernel(-core|-modules(-.*)?|-uki.*)?$', r'^grub2', r'^shim', r'^efibootmgr$', r'^os-prober$',
                  r'^python3$', r'^python3-libs$', r'^python-pip-wheel$', r'^gpg-pubkey$']
# openSUSEで記録に載せないもの。python3はpython313のように版が付き、curses(RESCUEの画面)は別のパッケージ
EXCLUDE_SUSE = [r'^kernel-default(-base|-extra|-optional)?$', r'^grub2', r'^shim$', r'^efibootmgr$', r'^os-prober$',
                r'^python3[0-9]*(-base|-curses)?$', r'^libpython3', r'^gpg-pubkey$']
EXCLUDES = {'': EXCLUDE, 'arch': EXCLUDE_ARCH, 'fedora': EXCLUDE_FEDORA, 'opensuse': EXCLUDE_SUSE}

# zypperのコマンドの頭。推奨(Recommends)は入れない(-dだけは入れる)
ZYPPER = ['zypper', '--non-interactive']
ZYPPER_INSTALL = ZYPPER + ['install', '--no-recommends', '--auto-agree-with-licenses']
ZYPPER_OK = (0, 100, 101, 102, 103)  # 100以上は知らせるだけのもの(102は「再起動が要る」)。104〜107は失敗


def distro(system):
    """/etc/os-releaseのIDで、aptでないもの: 'arch'・'fedora'・'opensuse'。Debian・Ubuntu(apt)は空。"""
    for line in (system.read_text('/etc/os-release') or '').splitlines():
        if line in ('ID=arch', 'ID=fedora'):
            return line[3:]
        if re.match(r'^ID="?opensuse', line):  # opensuse-leap・opensuse-tumbleweed
            return 'opensuse'
    return ''


def current_lines(system):
    """今の記録の行(U.shの`echo $_bar | sh`。Archはpacman -Qqe、Fedora・openSUSEはrpm -qaの名前)。"""
    kind = distro(system)
    if kind == 'arch':
        return record_lines(system.output(['pacman', '-Qqe']), kind)
    if kind in ('fedora', 'opensuse'):  # 同じ名前(i686とx86_64等)は1行に
        return sorted(set(record_lines(system.output(['rpm', '-qa', '--qf', '%{NAME}\\n']), kind)))
    return record_lines(system.output(['dpkg', '--get-selections']))


def record_lines(text, kind=''):
    """記録に載せる行(EXCLUDEを除き、「\tinstall」を消す)。今の一覧にも、読んだ記録にも。"""
    out = []
    for line in text.splitlines():
        if not line.strip() or any(re.search(p, line if not kind else line.split()[0])
                                   for p in EXCLUDES[kind]):
            continue
        out.append(line.replace('\tinstall', '', 1).replace('\tpurge', '', 1))
    return out


def names(lines):
    return [l.split()[0] for l in lines if l.split()]


def added(record_lines, now_lines):
    """記録に無くて今あるもの(U.shの`diff -ru 記録 今 | grep ^+`、並びは今の順)。"""
    have = set(names(record_lines))
    return [n for n in names(now_lines) if n not in have]


def write_record(env, log, name, lines, out, option='-o'):
    """/opt/名前を書く(RAMDISKならDEBIAN区画の/optへも)。BASE.u・DEBIAN.uは無い時だけ作る。"""
    from .fs import fs
    system = env.system
    if name in ('BASE.u', 'DEBIAN.u') and system.exists('/opt/' + name):
        log.add('%s: /opt/%s: already exist.' % (option, name))
        return
    if name == '.':
        name = system.output(['uname', '-n']).strip() + '.u'
    elif not name.endswith('.u'):
        name += '.u'
    text = ''.join(l + '\n' for l in lines)
    system.write_text('/opt/' + name, text)
    out('-> /opt/' + name)
    if env.on_ramdisk:
        fs(env, log, 'mount', env.mnt_debian)
        system.write_text(env.mnt_debian + '/opt/' + name, text)
        out('-> %s/opt/%s' % (env.mnt_debian, name))


def _u_bak(env, log, name, out):
    """_u_bak(): DEBIAN区画の/opt(RAMDISKでなければ/opt)に同じ名前の記録があれば名前.u.bakへ写す(2026-11-25、「-o 名前.u -i」
    のつもりで-iを忘れ、よそで取った記録を今のホストの記録で上書きし、DEBIAN区画の控えまで上書きした。-i・-pは別のオプションに)。"""
    from .fs import fs
    system = env.system
    if name == '.':
        name = system.output(['uname', '-n']).strip() + '.u'
    elif not name.endswith('.u'):
        name += '.u'
    directory = '/opt'
    if env.on_ramdisk:
        fs(env, log, 'mount', env.mnt_debian)
        directory = env.mnt_debian + '/opt'
    path = directory + '/' + name
    if system.exists(path):
        system.run(['cp', '-p', path, path + '.bak'])
        message = '-o: %s: already exist -> %s.bak' % (path, path)
        out(message)
        log.add(message)


def purge_python_dev(env, out):
    """_purge_python_dev(): python3の開発用(*-dev)を外す(2026-12-02、記録はpython3を外さないように^python3を載せないので、
    rescue・カーネルのビルド等が入れたpython3-dev等がBASE.uへ戻しても外れず、gcc・libc6-dev・libexpat1-dev等も残った)。
    外した後のpurge_toで、それが要っていたものも外れる"""
    system = env.system
    dev = [l.split()[1] for l in system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\n']).splitlines()
           if len(l.split()) == 2 and l.split()[0] == 'ii' and re.match(r'^(lib)?python3(\.[0-9]+)?-dev$', l.split()[1])]
    if dev:
        out('apt-get purge -y ' + ' '.join(dev))
        system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y'] + dev, out)


def purge_to(env, log, record_name, out):
    """記録へ戻す(-p): 記録に無いものをdpkg --purge。dpkg --purgeは依存関係を解かないので、残す側が要しているものは
    「dependency problems」で外さずに残る。外すもの同士の順番の都合で残ったものは、もう一度やれば外れるので10回まで(依存が深いと3回では残った)
    (減らなくなったらやめる)。それでも残ったものは、dpkgの理由と一緒にログへ。外したかどうか(True)を返す。"""
    system = env.system
    record = system.read_text('/opt/' + record_name)
    if record is None:  # 記録が無い時に空として扱うと、今あるものを全部外してしまう(U.shの_output_uは「not exist」で止める)
        log.add('-o : /opt/%s: not exist.' % record_name)
        return False
    kind = distro(system)
    if kind:
        return (_purge_to_arch if kind == 'arch' else _purge_to_rpm)(env, log, record_name, record, out)
    if record_name == 'BASE.u':  # BASEへ戻す時はpython3の開発用も(記録に載らないので外れない。rescueの後でも残った、2026-12-03)
        purge_python_dev(env, out)
    record = record_lines(record)
    packages = added(record, current_lines(system))
    if not packages:
        return False
    if record_name == 'BASE.u':  # -u: SSDのrootのデスクトップ等が外れた(update_baseが?GB-rescue.imgを作り直して戻す、2026-12-01)
        env.base_purged = True
    previous, tries, reasons = None, 0, []
    while packages and packages != previous and tries < 10:
        out('dpkg --purge ' + ' '.join(packages))
        reasons = []  # 長い(数百のパッケージ)ので、出たものをその場で出しながら、ログ用に取っておく

        def show(line):
            reasons.append(line)
            out(line)
        system.stream(['env', 'LC_ALL=C', 'dpkg', '--purge'] + packages, show)
        previous = packages
        packages = added(record, current_lines(system))
        tries += 1
    if packages:
        # 記録に載せないもの(EXCLUDEのlinux-headers・python3等)や記録にあるものが要しているので残ったものは、残るのが正しい
        # (linux-headersが要するlinux-kbuild・pahole・libdw1t64等)。それが要するものも同じ。ログには、それ以外の残ったものだけ
        # (2026-12-29、直接のユーザー依頼: Debian 13の-uで毎回「not purged」が出て紛らわしい)
        needed = _needed_by_kept(packages, reasons)
        if needed:
            out('-o %s -p: kept (needed by others): %s' % (record_name, ' '.join(p for p in packages if p in needed)))
        left = [p for p in packages if p not in needed]
        if left:
            log.add('-o %s -p: not purged: %s' % (record_name, ' '.join(left)))
            for line in sorted(set(l for l in reasons if ' depends on ' in l or 'error processing' in l))[:20]:
                log.add(line)
    return True


def _needed_by_kept(packages, reasons):
    """dpkg --purgeの「 X depends on Y」から、packages(残ったもの)のうち、外さないもの(packagesに無いX)が要するY、
    さらにそのYが要するもの(packagesの名前の集合)。名前の「:amd64」は除いて比べる。"""
    def bare(name):
        return name.split(':')[0]
    left = set(bare(p) for p in packages)
    edges = []
    for line in reasons:
        m = re.match(r'^\s*(\S+) depends on (.+?)\.?$', line)
        if m:
            for alt in m.group(2).split('|'):
                edges.append((bare(m.group(1)), bare(alt.strip().split()[0])))
    needed = set()
    changed = True
    while changed:
        changed = False
        for user, dep in edges:
            if dep in left and dep not in needed and (user not in left or user in needed):
                needed.add(dep)
                changed = True
    return set(p for p in packages if bare(p) in needed)


def pacman_clean(system):
    """pacmanのダウンロードしたパッケージ(/var/cache/pacman/pkg)を消す。「pacman -Scc --noconfirm」は「全部消すか [y/N]」の
    既定のNを選んで何も消さなかった(仮想マシンのUSBに1.5GB残っていた、項目1588)。"""
    system.shell('rm -f /var/cache/pacman/pkg/*')


def _purge_to_arch(env, log, record_name, record, out):
    """Archの-p: 記録に無くて自分で入れたものを、依存の印に付け直し(pacman -D --asdeps)、どこからも要らなくなったもの
    (pacman -Qqdtt)を外す(-Rns)。減らなくなるまで10回。記録にあるものが要しているものは、依存として残る(dpkgの
    「dependency problems」で残るのと同じ)。外したかどうか。
    -Qqdt(tが1つ)は、他のものの任意の依存(optdepends)を要るものとして残す(項目1580、仮想マシンでXfceからLXQtへ
    替えた時、lightdmの任意のlightdm-gtk-greeter・open-vm-toolsの任意のgtkmm3が残り、それが要するlightdm・thunar等も
    残った)ので、tを2つにして任意の依存でしかないものも外す(DebianのBASE.uへ戻すと推奨も外れるのと同じ)。"""
    system = env.system
    record = record_lines(record, 'arch')
    packages = added(record, current_lines(system))
    if not packages:
        return False
    if record_name == 'BASE.u':
        env.base_purged = True
    out('pacman -D --asdeps ' + ' '.join(packages))
    system.stream(['pacman', '-D', '--asdeps'] + packages, out)
    previous = None
    for _ in range(10):
        orphans = system.output(['pacman', '-Qqdtt']).split()
        if not orphans or orphans == previous:
            break
        out('pacman -Rns --noconfirm ' + ' '.join(orphans))
        system.stream(['pacman', '-Rns', '--noconfirm'] + orphans, out)
        previous = orphans
    return True


def _install_from_arch(env, log, record_name, record, out):
    """Archの-i: 記録にあって今無いものをpacman -S --needed(リポジトリに無い名前は先に除く。1つでもあると全体が止まる)。
    全体で止まったら1つずつ。"""
    system = env.system
    record = record_lines(record, 'arch')
    packages = added(current_lines(system), record)
    if not packages:
        return False
    known = set(system.output(['pacman', '-Slq']).split())
    none = [p for p in packages if p not in known]
    if none:
        log.add('-o %s -i: no candidate: %s' % (record_name, ' '.join(none)))
        out('no candidate: ' + ' '.join(none))
        packages = [p for p in packages if p not in none]
    if not packages:
        return False
    pacman = ['pacman', '-S', '--needed', '--noconfirm']
    out('pacman -S --needed --noconfirm ' + ' '.join(packages))
    if system.stream(pacman + packages, out) != 0:
        for p in packages:
            out('pacman -S --needed --noconfirm ' + p)
            if system.run(pacman + [p])[0] != 0:
                log.add('%s: not installed.' % p)
    return True


def _rpm_blockers(system, packages):
    """packagesをまとめて外すと困るもの({packagesの中の名前: それを要する残る側})。rpm -e --test(試すだけ)の
    「<能力> is needed by (installed) <残る側>」の能力を、rpm -q --whatprovidesで名前にする。"""
    _, text = system.run(['env', 'LC_ALL=C', 'rpm', '-e', '--test'] + packages)
    have, blockers = set(packages), {}
    for line in text.splitlines():
        m = re.match(r'^\s+(.+) is needed by \(installed\) (\S+)', line)
        if m:
            for name in system.output(['rpm', '-q', '--whatprovides', m.group(1), '--qf', '%{NAME}\\n']).split():
                if name in have:
                    blockers.setdefault(name, m.group(2))
    return blockers


def _purge_to_rpm(env, log, record_name, record, out):
    """Fedora・openSUSEの-p: 記録に無いものを全部、名指しで外す(dnf remove --no-autoremove・zypper remove --no-clean-deps)。どちらも、外すものを要する側も一緒に
    外すので、記録にあるもの(残す側)が要しているものは先に除く(dpkgの「dependency problems」で残るのと同じ)。"""
    system = env.system
    kind = distro(system)
    packages = added(record_lines(record, kind), current_lines(system))
    if not packages:
        return False
    if record_name == 'BASE.u':
        env.base_purged = True
    kept = {}
    while packages:  # 残すものが増えると、それが要するものも残すことになるので、無くなるまで
        blockers = _rpm_blockers(system, packages)
        if not blockers:
            break
        kept.update(blockers)
        packages = [p for p in packages if p not in blockers]
    if kept:
        log.add('-o %s -p: not purged: %s' % (record_name, ' '.join(sorted(kept))))
        for name, by in sorted(kept.items())[:20]:
            log.add('%s is needed by %s' % (name, by))
    if not packages:
        return False
    command = ZYPPER + ['remove', '--no-clean-deps'] if kind == 'opensuse' else ['dnf', 'remove', '-y', '--no-autoremove']
    out(' '.join(command + packages))
    if system.stream(command + packages, out) not in ZYPPER_OK:
        log.add('-o %s -p: %s remove failed.' % (record_name, command[0]))
    return True


def _install_from_fedora(env, log, record_name, record, out):
    """Fedoraの-i: 記録にあって今無いものをdnf installで。無い名前は飛ばし(--skip-unavailable)、弱い依存(Recommends)は
    足さない(記録は入っていたもの全部なので、要るものは記録にある)。入らなかったものはログへ。"""
    system = env.system
    record = record_lines(record, 'fedora')
    packages = added(current_lines(system), record)
    if not packages:
        return False
    out('dnf install -y --skip-unavailable --setopt=install_weak_deps=False ' + ' '.join(packages))
    system.stream(['dnf', 'install', '-y', '--skip-unavailable', '--setopt=install_weak_deps=False'] + packages, out)
    none = added(current_lines(system), packages)
    if none:
        log.add('-o %s -i: not installed: %s' % (record_name, ' '.join(none)))
        out('not installed: ' + ' '.join(none))
    return len(none) < len(packages)


def _install_from_suse(env, log, record_name, record, out):
    """openSUSEの-i: 記録にあって今無いものをzypper installで(推奨は足さない)。リポジトリに無い名前は先に除く(1つでもあると
    全体が止まる)。ID=installedでないものも含む全部の名前はzypper searchで。"""
    system = env.system
    packages = added(current_lines(system), record_lines(record, 'opensuse'))
    if not packages:
        return False
    known = set()
    for line in system.output(['env', 'LC_ALL=C'] + ZYPPER + ['--quiet', 'search', '--type', 'package']).splitlines():
        f = [c.strip() for c in line.split('|')]
        if len(f) >= 2:
            known.add(f[1])
    none = [p for p in packages if p not in known]
    if none:
        log.add('-o %s -i: no candidate: %s' % (record_name, ' '.join(none)))
        out('no candidate: ' + ' '.join(none))
        packages = [p for p in packages if p in known]
    if not packages:
        return False
    out(' '.join(ZYPPER_INSTALL + packages))
    if system.stream(ZYPPER_INSTALL + packages, out) not in ZYPPER_OK:
        # 入っているものとぶつかると(rescueのmpvが入れたlibjack0と、記録のpipewire-jack)、どちらを残すかを聞いて全体を
        # やめる。記録の方を優先して、ぶつかるものを外させる
        out(' '.join(ZYPPER_INSTALL + ['--force-resolution'] + packages))
        system.stream(ZYPPER_INSTALL + ['--force-resolution'] + packages, out)
    none = added(current_lines(system), packages)
    if none:
        log.add('-o %s -i: not installed: %s' % (record_name, ' '.join(none)))
        out('not installed: ' + ' '.join(none))
    return len(none) < len(packages)


def install_from(env, log, record_name, out):
    """記録へ足す(-i): 記録にあって今無いものをapt-get install(全体で止まったら1つずつ)。足したかどうか。"""
    system = env.system
    record = system.read_text('/opt/' + record_name)
    if record is None:
        log.add('-o : /opt/%s: not exist.' % record_name)
        return False
    kind = distro(system)
    if kind:
        return {'arch': _install_from_arch, 'fedora': _install_from_fedora, 'opensuse': _install_from_suse}[kind](
            env, log, record_name, record, out)
    record = record_lines(record)
    packages = added(current_lines(system), record)
    if not packages:
        return False
    # 入れられないもの(インストール候補が無い: 別の版の記録にしか無い、snapdのようにPinで止めている等)は先に除く。
    # 1つでもあるとapt-getが全体で止まり、1つずつ入れ直すことになって何百回もかかる
    ok = with_candidate(system, packages)
    if ok:
        # apt-cache policyはbind9-libs:amd64を「bind9-libs:」と答える(2026-11-25、:amd64付きを全部「候補無し」とし、
        # それに依存するgdm3・firefox等も「unsatisfiable」で外れて、liveの記録の577件が入らなかった)
        none = [p for p in packages if p not in ok and p + ':amd64' not in ok and p.split(':')[0] not in ok]
        if none:
            log.add('-o %s -i: no candidate: %s' % (record_name, ' '.join(none)))
            out('no candidate: ' + ' '.join(none))
        packages = [p for p in packages if p not in none]
    # 候補はあっても依存を満たせないもの(thunderbirdのようなsnapへ移る移行用debはsnapdを要する)も除く。apt-get -s
    # (試すだけ)の「 名前 : Depends: 〜」の名前を外して、満たせるまで(記録に無いものが原因なら諦めて1つずつへ)
    for _ in range(10):
        if not packages:
            break
        text = system.run(['env', 'LC_ALL=C', 'apt-get', 'install', '-s', '-y'] + packages)[1]
        bad = sorted(set(m.group(1) for m in re.finditer(r'^ (\S+) : ', text, re.M)))
        left = [p for p in packages if p not in bad]
        if not bad or left == packages:
            break
        log.add('-o %s -i: unsatisfiable: %s' % (record_name, ' '.join(bad)))
        out('unsatisfiable: ' + ' '.join(bad))
        packages = left
    if not packages:
        return False
    # 設定の問い(debconf)は出さずに既定で答える。ダイアログが無いのでReadlineの問いになり、プロンプトも出ずに止まって
    # 見える(2026-11-25、liveの記録のkdump-toolsの「既定で有効にするか」)。kdump-toolsは既定が有効(起動時に
    # crashkernel=でメモリを予約する)なので、先に無効と答えておく
    system.run(['sh', '-c', 'echo "kdump-tools kdump-tools/use_kdump boolean false" | debconf-set-selections'])
    apt = ['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'install', '-y']
    out('apt-get install -y ' + ' '.join(packages))
    code = system.stream(apt + packages, out)
    if code != 0:  # それでも全体が止まったら、1つずつ
        for p in packages:
            out('apt-get install -y ' + p)
            if system.run(apt + [p])[0] != 0:
                log.add('%s: not installed.' % p)
    return True


def with_candidate(system, packages):
    """apt-cache policyでインストール候補のあるもの(名前の集合)。分からなければ空。"""
    ok = set()
    name = None
    for line in system.run(['env', 'LC_ALL=C', 'apt-cache', 'policy'] + packages)[1].splitlines():
        if line and not line[0].isspace():
            name = line.rstrip().rstrip(':')
        elif name and line.strip().startswith('Candidate:') and line.split()[1:2] != ['(none)']:
            ok.add(name)
    return ok


def base_u(env, log, option, out):
    """Arch・Fedora・openSUSEの-u: BASE.uが無ければ、入れたばかりの状態の記録(DEBIAN.u、最初の実行が書く)をBASE.uにする。
    Debianの-uがDEBIAN.uへ戻してからBASE.uを作るのと同じ(前は「. U -o BASE.u」を手で先にしないと止まった、項目1610)。"""
    system = env.system
    if system.exists('/opt/BASE.u'):
        return True
    text = system.read_text('/opt/DEBIAN.u')
    if not text:
        log.add("%s: /opt/BASE.u: not exist ('. U -o BASE.u' first, right after the installation)." % option)
        return False
    out('cp /opt/DEBIAN.u /opt/BASE.u')
    system.write_text('/opt/BASE.u', text, 0o444)
    return True


def output_u(env, log, args, out, backup=False):
    """_output_u(): 「-o 名前」記録を書く(「.」はホスト名.u)、「-o 名前 -p」(-p 名前)戻す、「-o 名前 -i」(-i 名前)足す。
    戻した・足した後は、その後の記録をcurrent.uに。backup(利用者の-o)なら、DEBIAN区画の/optの同じ名前を名前.u.bakへ。"""
    system = env.system
    first = args[0] if args else ''
    second = args[1] if len(args) > 1 else ''
    if not first or first in ('-p', '-i') or (first == '.' and second in ('-p', '-i')):
        log.add("Please type '. U -o . or filename'[Enter]")
        return
    if second and not system.exists('/opt/' + first):
        log.add('-o : /opt/%s: not exist.' % first)
        return
    name = first
    if second == '-p':
        name = 'current.u' if purge_to(env, log, first, out) else '.'
    elif second == '-i':
        name = 'current.u' if install_from(env, log, first, out) else '.'
    elif second:
        log.add("%s: Please type '. U -o . or filename [-i)nstall or -p)urge]'[Enter]" % second)
        return
    elif backup:
        _u_bak(env, log, name, out)
    write_record(env, log, name, current_lines(system), out)
