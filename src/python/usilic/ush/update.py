"""-u(update_base): NONE-KERNEL(SSDの配布のカーネル)の上で、RAMDISKのカーネル・RAMの土台(RAM-*-base.gz)・
?GB-rescue.img(usilicを含む)までを作る。U.shと同じ手順。

最初の一歩(/opt/BASE.uの状態、python3が無い)はU.sh(旧シェル版)の-uで。テンプレートの中のrc.local等はdata/に
ある(U.shに埋め込んであったものと同じ。rc.localは、Python版があればそれで-rを動かす)。
"""
import os
import re

from .desktop import netplan_ether, no_snap_ubuntu
from .fs import fs
from .kernel import Lap, compile_kernel, nvidia_configure, update_base_image
from .options import entry_titles
from .packages import output_u, purge_to
from .parts import install_if_missing
from .save import save_host, tmp_debian

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data')


def _installed_names(system):
    """入っているパッケージの名前の集まり(dpkg-queryで「ii」の物)。"""
    text = system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\\n']) or ''
    return set(f[1] for f in (line.split() for line in text.splitlines()) if len(f) == 2 and f[0] == 'ii')


def data(name):
    with open(os.path.join(DATA, name), encoding='utf-8') as f:
        return f.read()


def get_usilic_repo(env, out):
    """_get_usilic_repo(): usilicのリポジトリ(~/git/usilic)を取る・新しくする。"""
    system, user = env.system, env.user
    home = '/home/' + user
    install_if_missing(env, 'git', out)
    if not system.isdir(home + '/git/usilic'):
        out('git clone https://github.com/haa15030/usilic.git %s/git/usilic' % home)
        return system.stream(['su', user, '-c', 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'],
                             out) == 0
    out('git pull (%s/git/usilic)' % home)
    system.stream(['su', user, '-c', 'cd ~/git/usilic && git pull --ff-only'], out)
    return True


def install_usilic_py(env, log, out):
    """_install_usilic_py(): Python版のusilic(src/python)を/usr/local/lib/usilic-pyへ、usilic-pyで起動。RAM-*-base.gz
    を作る前に入れるので、どのホストにもある。"""
    system = env.system
    src = '/home/%s/git/usilic/src/python' % env.user
    install_if_missing(env, 'python3', out)
    if not system.exists(src + '/usilic.py'):
        log.add('-u: %s/usilic.py: not exist (usilic-py not installed).' % src)
        return
    if not system.exists(src + '/ush.py') or not system.exists(src + '/usilic/ush/data/rc.local'):
        # リポジトリ(GitHub)のものが古い(Python版のU.shがまだ無い)時は、入れ替えない(前は消してから写したので、
        # 今のもの・動いているこのush.pyのdata/も消え、-uが止まった)
        log.add('-u: %s: old (no ush.py), /usr/local/lib/usilic-py not replaced.' % src)
        return
    system.run(['rm', '-rf', '/usr/local/lib/usilic-py'])
    system.makedirs('/usr/local/lib/usilic-py')
    system.shell('tar cf - --exclude=__pycache__ usilic.py ush.py usilic | tar xf - -C /usr/local/lib/usilic-py', cwd=src)
    system.write_text('/usr/local/bin/usilic-py', '#!/bin/sh\nexec python3 /usr/local/lib/usilic-py/usilic.py "$@"\n',
                      0o755)
    out('usilic-py -> /usr/local/lib/usilic-py (RESCUE: ^J^R)')


def setup_usilic(env, out):
    """_setup_usilic(): usilicの環境(tools/setup-debian.sh)を作り、ビルドにだけ要るもの(RESCUE_DEV_PURGE)を外す。"""
    system = env.system
    home = '/home/' + env.user
    if not get_usilic_repo(env, out):
        return False
    if env.on_ubuntu:  # setup-debian.shが入れるfirefoxを、snapでなくMozillaのaptリポジトリから(snapのfirefoxは
        no_snap_ubuntu(env, out)  # snap storeから落とすので長く、RAMDISKにはsnapdも要る)
    if system.stream(['sh', home + '/git/usilic/tools/setup-debian.sh', env.user] +
                     env.conf('SETUP_OPT', '--gpu=none').split(), out) != 0:
        return False
    binary = home + '/.local/bin/usilic'
    purge = env.conf('RESCUE_DEV_PURGE', '').split()
    if purge and system.exists(binary):
        # usilicが使うライブラリ(libSDL2等)は、-devを外してもautoremoveで消えないよう手動で入れた扱いに
        libs = [l.split()[2] for l in system.output(['ldd', binary]).splitlines()
                if len(l.split()) > 2 and l.split()[1] == '=>' and l.split()[2].startswith('/')]
        packages = set()
        for lib in libs:
            found = system.output(['dpkg', '-S', lib]) or system.output(['dpkg', '-S', '/usr' + lib])
            for line in found.splitlines():
                if ':' in line:
                    packages.add(line.split(':')[0])
        out('apt-mark manual ' + ' '.join(sorted(packages)))
        system.run(['apt-mark', 'manual'] + sorted(packages))
        out('apt-get purge -y ' + ' '.join(purge))
        system.stream(['apt-get', 'purge', '-y'] + purge, out)
        system.stream(['apt-get', 'autoremove', '--purge', '-y'], out)
    return True


def toram_setup(env, log, option, out):
    """_toram_setup(): Ubuntu(dracut): GRUBの「TORAM」(起動オプションtoram)で起動した時だけ、ルートの区画をtmpfsへ
    コピーしてそこで動かす(dracutのモジュール99ramdisk-root)。"""
    system = env.system
    module = '/usr/lib/dracut/modules.d/99ramdisk-root'
    root_uuid = system.output(['findmnt', '-no', 'UUID', '/']).strip()
    if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', 'dracut']):
        log.add('%s: dracut is not installed (initramfs-tools?).' % option)
        return
    out('create ' + module)
    system.makedirs(module)
    system.write_text(module + '/module-setup.sh', data('module-setup.sh'), 0o755)
    system.write_text(module + '/ramdisk-root.service', data('ramdisk-root.service'), 0o644)
    system.write_text(module + '/ramdisk-root.sh', data('ramdisk-root.sh'), 0o755)
    if not system.exists('/etc/toram.skip'):
        system.write_text('/etc/toram.skip', 'swap.img\nlost+found\n')
    out('dracut --force --kver ' + env.uname)
    if system.stream(['dracut', '--force', '--kver', env.uname], out) != 0:
        return
    if "menuentry 'TORAM'" not in (system.read_text('/etc/grub.d/40_custom') or ''):
        system.append_text('/etc/grub.d/40_custom', (
            "menuentry 'TORAM' {{\n\tinsmod part_gpt\n\tinsmod part_msdos\n\tinsmod ext2\n"
            "\tsearch --no-floppy --fs-uuid --set=root {u}\n\techo\t'Loading vmlinuz (toram) ...'\n"
            "\tlinux\t/boot/vmlinuz root=UUID={u} ro toram\n\techo\t'Loading initial ramdisk ...'\n"
            "\tinitrd\t/boot/initrd.img\n}}\n").format(u=root_uuid))
        system.run(['chmod', '755', '/etc/grub.d/40_custom'])
    grub = system.read_text('/etc/default/grub') or ''
    if re.search(r'^GRUB_TIMEOUT_STYLE=hidden', grub, re.M):  # メニューを出す
        grub = re.sub(r'^GRUB_TIMEOUT_STYLE=hidden', 'GRUB_TIMEOUT_STYLE=menu', grub, flags=re.M)
        grub = re.sub(r'^GRUB_TIMEOUT=0$', 'GRUB_TIMEOUT=5', grub, flags=re.M)
        system.write_text('/etc/default/grub', grub)
    system.stream(['update-grub'], out)
    log.add("%s: Select 'TORAM' to run on tmpfs (from another GRUB: 'e' -> add 'toram' to the linux line -> Ctrl-x)."
            % option)


def _kernels(env, gb):
    """/optのlinux-image-*+gbgb*(新しい順)。"""
    system = env.system
    names = [n for n in system.listdir('/opt') if 'linux-image' in n and '+%dgb' % gb in n]
    return sorted(names, key=lambda n: system.mtime('/opt/' + n) or 0, reverse=True)


def _installed(env, deb):
    """/optの.deb(名前_版_arch.deb)と同じ版が入っているか(前は「+?gbのどれかが入っていれば」だったので、作り直した
    (KERNEL_DISABLE等)カーネルが入らず、RAM-*-base.gzは前のカーネルのモジュールのままだった)。"""
    parts = deb.split('_')
    if len(parts) < 3:
        return False
    status = env.system.output(['dpkg-query', '-W', '-f=${Status} ${Version}', parts[0]]).strip()
    return status.endswith(' ok installed ' + parts[1])


def no_swap_file(env, out):
    """_no_swap_file(): /etc/fstabのスワップファイル(Ubuntuのインストーラが作る/swap.img等)を止めて消す。-mはDEBIAN区画を
    USBへ写すので、何GBもの使わないファイルが乗る(USBのスワップは遅くて使えず、RAMDISKでも使わない)。スワップの区画は
    そのまま。"""
    system = env.system
    fstab = system.read_text('/etc/fstab') or ''
    keep = []
    for line in fstab.splitlines():
        f = line.split()
        if len(f) >= 3 and f[0].startswith('/') and not f[0].startswith('/dev/') and f[2] == 'swap':
            out('swapoff %s; rm -f %s (/etc/fstab)' % (f[0], f[0]))
            system.run(['swapoff', f[0]])
            system.run(['rm', '-f', f[0]])
            continue
        keep.append(line)
    if len(keep) != len(fstab.splitlines()):
        system.write_text('/etc/fstab', ''.join(l + '\n' for l in keep), 0o644)


def purge_ubuntu(env, out):
    """_purge_ubuntu(): Ubuntuで、BASE.uを記録する前にRAMDISKでは要らないもの(UBUNTU_PURGE_LIST、「*」も使える)を外す。
    ubuntu-server-minimal等のメタが一緒に外れると、それが入れた残すもの(netplan.io・chrony・sudo-rs等)までautoremoveで
    消えるので、今残っているものは手で入れた扱いに。"""
    system = env.system
    patterns = env.conf('UBUNTU_PURGE_LIST', '').split()
    if not env.on_ubuntu or not patterns:
        return
    packages = [l.split()[1] for l in system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\n']
                                                     + patterns).splitlines()
                if len(l.split()) == 2 and l.split()[0] == 'ii']
    if not packages:
        return
    out('apt-get purge -y ' + ' '.join(packages))
    system.stream(['apt-get', 'purge', '-y'] + packages, out)
    keep = [l.split()[1] for l in system.output(['apt-get', '-s', 'autoremove']).splitlines()
            if l.startswith('Remv ') and len(l.split()) > 1]
    if keep:
        out('apt-mark manual ' + ' '.join(keep))
        system.run(['apt-mark', 'manual'] + keep)


def purge_ubuntu_tools(env, out):
    """_purge_ubuntu_tools(): Ubuntu: UBUNTU_TOOLS_PURGEと、それだけが要っていたもの(autoremoveの候補に新しく加わったもの、
    libclang等)を外し、/opt/BASE.uがあればその記録からも消す(2026-12-03、Ubuntuのrescueを4GBに)。"""
    system = env.system
    patterns = env.conf('UBUNTU_TOOLS_PURGE', '').split()
    if not env.on_ubuntu or not patterns:
        return

    def installed(args=()):
        return set(l.split()[1] for l in system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\n']
                                                        + list(args)).splitlines()
                   if len(l.split()) == 2 and l.split()[0] == 'ii')

    def autoremove():
        return set(l.split()[1] for l in system.output(['apt-get', '-s', 'autoremove']).splitlines()
                   if l.startswith('Remv ') and len(l.split()) > 1)
    packages = sorted(installed(patterns))
    if not packages:
        return
    keep = sorted(installed(env.conf('UBUNTU_TOOLS_KEEP', '').split()))
    if keep:  # UBUNTU_TOOLS_PURGEだけが要っていたものでも、rescueで使うので残す(lsusb・dmidecodeも外れた、2026-12-03)
        out('apt-mark manual %s (UBUNTU_TOOLS_KEEP)' % ' '.join(keep))
        system.run(['apt-mark', 'manual'] + keep)
    before, auto0 = installed(), autoremove()
    out('apt-get purge -y ' + ' '.join(packages))
    if system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y'] + packages, out) != 0:
        for p in packages:  # 一つでも外せない(他が要する。例: shim-signedのsbsigntool)とaptは全体を断るので、一つずつ
            out('apt-get purge -y ' + p)
            system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y', p], out)
    auto = sorted(autoremove() - auto0)
    if auto:
        out('apt-get purge -y %s (only for UBUNTU_TOOLS_PURGE)' % ' '.join(auto))
        system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y'] + auto, out)
    removed = before - installed()
    out('UBUNTU_TOOLS_PURGE: removed: ' + ' '.join(sorted(removed)))
    text = system.read_text('/opt/BASE.u')
    if removed and text is not None:
        out('BASE.u: -' + ' '.join(sorted(removed)))
        keep = [l for l in text.splitlines(True) if not l.split() or l.split()[0].split(':')[0] not in removed]
        system.run(['chmod', '644', '/opt/BASE.u'])
        system.write_text('/opt/BASE.u', ''.join(keep))
        system.run(['chmod', '444', '/opt/BASE.u'])


def apt_nvidia_components(env, out):
    """_apt_nvidia_components(): Debian: NVIDIAのGPUがあれば、純正ドライバのあるcontrib・non-freeをaptの取得元に(2026-11-26)。
    ZFSを使う時も(zfs-dkms・zfsutils-linuxはcontrib、2026-11-28)。"""
    system = env.system
    if (not env.conf('NVIDIA_LIST', '') or not nvidia_gpu(system)) and \
            (not env.conf('ZFS_LIST', '') or not zfs_wanted(env)):
        return
    path = '/etc/apt/sources.list.d/debian.sources'
    text = system.read_text(path)
    if text is not None:  # deb822の形(Components:行)
        new = re.sub(r'^(Components:(?!.* contrib( |$)).*)$', r'\1 contrib', text, flags=re.M)
        new = re.sub(r'^(Components:(?!.* non-free( |$)).*)$', r'\1 non-free', new, flags=re.M)
    else:
        path = '/etc/apt/sources.list'
        text = system.read_text(path) or ''
        new = re.sub(r'^(deb.*? main)(?!.* contrib( |$))', r'\1 contrib', text, flags=re.M)
        new = re.sub(r'^(deb.*? main)(?!.* non-free( |$))', r'\1 non-free', new, flags=re.M)
    if new != text:
        out('sed -i %s (contrib, non-free)' % path)
        system.write_text(path, new)
        system.stream(['apt-get', 'update', '-y'], out)


def zfs_wanted(env):
    """_zfs_wanted(): ZFSを使うか(STRAGEがZFS、またはZFSの区画がある)。"""
    return env.opt.get('STRAGE', '') == '/mnt/zfs' or \
        bool(env.system.output(['blkid', '-o', 'device', '-t', 'TYPE=zfs_member']).strip())


def _version_key(v):
    """sort -Vに近い並べ方(数字は数として)。"""
    return [(0, int(x), '') if x.isdigit() else (1, 0, x) for x in re.findall(r'[0-9]+|[^0-9]+', v)]


def distro_kernels(system):
    """_distro_kernels(): 入っている配布のカーネルの版(7.3.0-15-generic・6.12.43+deb13-amd64等)を古い順に。
    自前のもの(+4gb等)は入らない。"""
    vers = set()
    for line in system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\n', 'linux-image-*']).splitlines():
        f = line.split()
        if len(f) == 2 and f[0] == 'ii':
            m = re.match(r'^linux-image-(?:unsigned-)?([0-9].*-(?:generic|amd64))$', f[1])
            if m:
                vers.add(m.group(1))
    return sorted(vers, key=_version_key)


def purge_old_kernels(env, log, option, out):
    """_purge_old_kernels(): 配布のカーネルのうち、動いているものと一番新しいもの以外を(image・modules・headers等ごと)外す
    (2026-12-11、H67MのUbuntuで7.3.0-9と7.3.0-15が並び、zfs-dkmsが2つ分ビルドし、/の空きが足りなかった。autoremoveは
    1つ前のカーネルを残すので外れない)。動いているカーネルは外さない(新しい方で起動した後に外れる)。"""
    system = env.system
    vers = distro_kernels(system)
    if not vers:
        return
    new = vers[-1]
    names = [l.split()[1] for l in system.output(['dpkg-query', '-W', '-f=${db:Status-Abbrev} ${Package}\n',
                                                  'linux-*']).splitlines()
             if len(l.split()) == 2 and l.split()[0] in ('ii', 'rc')]
    pkgs = []
    for v in vers:
        if v in (new, env.uname):
            continue
        b = '-' + re.sub(r'-(generic|amd64)$', '', v)  # 7.3.0-9(linux-headers-7.3.0-9等も)
        pkgs += [n for n in names if re.search(re.escape(b) + r'(-|$)', n) and n not in pkgs]
    if pkgs:
        out('apt-get purge -y %s (old kernels)' % ' '.join(pkgs))
        system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y'] + pkgs, out)
    if new != env.uname and env.on_none:
        log.add("%s: Running %s, newest %s: reboot (into %s) before '. U -u'." % (option, env.uname, new, new))


def nvidia_none_kernel(env, out):
    """_nvidia_none_kernel(): Debianの配布のカーネル(NONE-KERNEL)のnvidiaのモジュールを外す(2026-12-01)。ZFSのために
    linux-headers-amd64を入れたので、dkmsが配布のカーネルにもnvidiaを組み立て、SSDにはnvidia-driverもnouveauを止める
    設定も無いので、NONE-KERNELが低い解像度の黒い画面になった。作ったカーネル(+?gb)のものは残す。"""
    system = env.system
    if env.on_ubuntu or not env.conf('NVIDIA_LIST', ''):
        return
    for k in sorted(system.listdir('/lib/modules')):
        if re.search(r'\+[0-9]+gb$', k):
            continue
        dkms_dir = '/lib/modules/%s/updates/dkms' % k
        if any(n.startswith('nvidia') for n in system.listdir(dkms_dir)):
            out('rm -f %s/nvidia*; depmod %s; update-initramfs -u -k %s (NONE-KERNEL: nouveau)' % (dkms_dir, k, k))
            system.shell('rm -f %s/nvidia*' % dkms_dir, cwd='/')
            system.run(['depmod', k])
            system.stream(['update-initramfs', '-u', '-k', k], out)


def zfs_base(env, log, out):
    """_zfs_base(): ZFS_LISTをBASEに(2026-11-28)。BASE.uを作った後でも足す(BASE.uへ戻してから入れ、その状態をBASE.uに)。"""
    system = env.system
    packages = env.conf('ZFS_LIST', '').split()
    if not packages or not zfs_wanted(env):
        return
    base = system.read_text('/opt/BASE.u') or ''
    have = set(l.split()[0] for l in base.splitlines() if l.split())
    # linux-headersはBASE.uに載らない(output_uが除く)ので、足りない物にしない(2026-12-01、前はDebianで-uのたびにBASE.uへ
    # 戻してデスクトップまで外していた)
    if all(p in have or p.startswith('linux-headers') for p in packages):
        missing = [p for p in packages if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', p])]
        if missing:  # BASE.uにあるのに外れていたら
            system.stream(['apt-get', 'install', '-y'] + missing, out)
        return
    system.run(['chmod', '644', '/opt/BASE.u'])
    system.run(['cp', '-p', '/opt/BASE.u', '/opt/BASE.u.bak'])
    purge_to(env, log, 'BASE.u', out)
    out('apt-get install -y --no-install-recommends ' + ' '.join(packages))
    if system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'install', '-y', '--no-install-recommends'] + packages,
                     out) == 0:  # zfs-dkmsのライセンスの確認画面で止まらないように
        system.run(['rm', '-f', '/opt/BASE.u'])
        output_u(env, log, ['BASE.u'], out)
    else:
        log.add('-u: %s: not installed.' % ' '.join(packages))
    system.run(['chmod', '444', '/opt/BASE.u'])


def nvidia_gpu(system):
    """_nvidia_gpu(): NVIDIAのGPUがあるか(PCIのベンダー0x10de)。"""
    code, text = system.shell('cat /sys/bus/pci/devices/*/vendor 2>/dev/null')
    return '0x10de' in text.split()


def nvidia_off(env, log, out):
    """_nvidia_off(): NVIDIA_LISTが空(Debian): 前に入れた純正ドライバ(nvidia-*・dkms)とnouveauを止める設定を外す(2026-11-27)。
    Debianは安定版としてのセキュリティを取り、マルチメディアも含めたものはUbuntuで(4GB-rescueに描画の側が入らなかった)。"""
    from .kernel import NOUVEAU_CONF
    system = env.system
    if env.conf('NVIDIA_LIST', '') or env.on_ubuntu:
        return
    if system.exists(NOUVEAU_CONF):
        out('rm -f ' + NOUVEAU_CONF)
        system.run(['rm', '-f', NOUVEAU_CONF])
    base = system.read_text('/opt/BASE.u') or ''
    drop = re.compile(r'((lib)?nvidia-|dkms\s)')
    if not any(drop.match(l) for l in base.splitlines()):
        return
    # BASE.uから除いて戻し(外れる)、依存で入ったgcc等もautoremoveで外してから、その状態をBASE.uに
    system.run(['chmod', '644', '/opt/BASE.u'])
    system.run(['cp', '-p', '/opt/BASE.u', '/opt/BASE.u.bak'])
    system.write_text('/opt/BASE.u', ''.join(l + '\n' for l in base.splitlines() if not drop.match(l)))
    purge_to(env, log, 'BASE.u', out)
    system.stream(['apt-get', 'autoremove', '--purge', '-y'], out)
    system.run(['rm', '-f', '/opt/BASE.u'])
    output_u(env, log, ['BASE.u'], out)
    system.run(['chmod', '444', '/opt/BASE.u'])


def nvidia_base(env, log, out):
    """_nvidia_base(): NVIDIA_LIST(純正ドライバのカーネル側)をBASEに。BASE.uを作った後でも足す。BASE.uへ戻してから入れ、
    nouveau用のfirmware(NVIDIA_NOUVEAU_FW)を外し、その状態をBASE.uに(前のBASE.uはBASE.u.bakに)。"""
    system = env.system
    packages = env.conf('NVIDIA_LIST', '').split()
    if not packages or not nvidia_gpu(system):
        return
    base = system.read_text('/opt/BASE.u') or ''
    have = set(l.split()[0] for l in base.splitlines() if l.split())
    if all(p in have for p in packages):
        missing = [p for p in packages if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', p])]
        if missing:  # BASE.uにあるのに外れていたら
            system.stream(['apt-get', 'install', '-y'] + missing, out)
        return
    # 前の版のnvidia-*・libnvidia-*はBASE.uから除いてから戻す(外れる)
    system.run(['chmod', '644', '/opt/BASE.u'])
    system.run(['cp', '-p', '/opt/BASE.u', '/opt/BASE.u.bak'])
    system.write_text('/opt/BASE.u', ''.join(l + '\n' for l in base.splitlines() if not re.match(r'(lib)?nvidia-', l)))
    purge_to(env, log, 'BASE.u', out)
    out('apt-get install -y --no-install-recommends ' + ' '.join(packages))
    if (system.stream(['apt-get', 'install', '-y', '--no-install-recommends'] + packages, out) != 0
            and not nvidia_configure(env, log, out)):
        log.add('-u: %s: not installed.' % ' '.join(packages))
        return
    fw = env.conf('NVIDIA_NOUVEAU_FW', '')
    if fw and 'ok installed' in system.output(['dpkg-query', '-W', '-f=${Status}', fw]):
        out('apt-get purge -y ' + fw)
        system.stream(['apt-get', 'purge', '-y', fw], out)
        keep = [l.split()[1] for l in system.output(['apt-get', '-s', 'autoremove']).splitlines()
                if l.startswith('Remv ') and len(l.split()) > 1]
        if keep:  # linux-firmware等のメタが一緒に外れても残す
            out('apt-mark manual ' + ' '.join(keep))
            system.run(['apt-mark', 'manual'] + keep)
    system.run(['rm', '-f', '/opt/BASE.u'])
    output_u(env, log, ['BASE.u'], out)
    system.run(['chmod', '444', '/opt/BASE.u'])


def bios_initrd_max(header):
    """_bios_initrd_max(): bzImageの頭(0x200から)で、BIOSのGRUB 2.12以降が読めるinitrdの大きさ(バイト)。分からなければNone
    (2026-12-03。2.12はaddr_max = min(initrd_addr_max, 0x37FFFFFF) - 0x10000を超えると「bigger than addr_max」、
    上から詰めてカーネル(pref_addressか1MiB)+page_align(init_size)より下へはみ出すと「too big」。2.06は桁あふれで読めていた)"""
    import struct
    if len(header) < 0x68 or header[2:6] != b'HdrS':
        return None
    version = struct.unpack_from('<H', header, 0x06)[0]
    if version < 0x020a:
        return None
    addr_max = min(struct.unpack_from('<I', header, 0x2c)[0], 0x37FFFFFF)
    target = struct.unpack_from('<Q', header, 0x58)[0] if header[0x34] else 0x100000
    init = (struct.unpack_from('<I', header, 0x60)[0] + 4095) // 4096 * 4096
    return (addr_max - 0x10000) // 4096 * 4096 - target - init


def bios_initrd_check(env, log, out):
    """_bios_initrd_check(): -u: /optのRAMの土台(とSTRAGEへ逃がした.gz)が、BIOSのGRUB 2.12以降で読める大きさか
    (超えていればログに)。"""
    system = env.system
    paths = ['/opt/' + n for c in ('gz', 'bz2', 'zst', 'lz4') for n in system.listdir('/opt')
             if re.match(r'^RAM-.*-base\.%s$' % c, n)]
    if env.strage and env.strage != env.mnt_debian:  # STRAGEへ逃がした.gz(項目1491)も(2026-12-03)
        sopt = env.opt_dir(env.strage)
        paths += ['%s/%s' % (sopt, n) for n in system.listdir(sopt) if re.match(r'^RAM-.*-base\.gz$', n)]
    for path in paths:
        m = re.match(r'^RAM-(.*)-base\.[a-z0-9]+$', path.rsplit('/', 1)[1])
        if system.exists('/opt/RAM-%s-loader.img' % m.group(1)):  # GRUBは読み込み用のinitramfsだけを読む(2026-12-11)
            continue
        text = system.output(['od', '-An', '-tu1', '-j512', '-N104', '/boot/vmlinuz-' + m.group(1)])
        limit = bios_initrd_max(bytes(int(x) for x in text.split()))
        if limit is None:
            continue
        size = int((system.output(['stat', '-c', '%s', path]).split() or ['0'])[0])
        out('%s: %dB (BIOS GRUB 2.12-: <= %dB)' % (path, size, limit))
        if size > limit:
            log.add("-u: %s: %dB > %dB: BIOS (GRUB 2.12-) can't load it." % (path, size, limit))


def make_template(env, log, option, out, lap):
    """RAMDISKの土台のテンプレート(/opt/TEMPLATE-*-base.gz、BASEの状態のルート、カーネルのモジュールは除く)。"""
    system = env.system
    purge_ubuntu_tools(env, out)  # 前に作ったBASE.uにあっても(2026-12-03)
    purge_to(env, log, 'BASE.u', out)
    out(system.output(['free']).rstrip('\n'))
    loop1, shm0 = env.tmp + '/loop1', env.tmp + '/shm0'
    template_kb = int(env.conf('TEMPLATE_MB', '2000') or 2000) * 1000
    fs(env, log, 'umount', shm0)
    out('mount -t tmpfs -o size=%dK /dev/shm %s' % (template_kb, shm0))
    fs(env, log, 'mount', '-t', 'tmpfs', '-o', 'size=%dK' % template_kb, '/dev/shm', shm0)
    system.run(['truncate', '-s', str(template_kb * 1000), shm0 + '/IMG1.img'])
    system.run(['mkfs.ext4', '-q', shm0 + '/IMG1.img'])
    fs(env, log, 'umount', loop1)
    fs(env, log, 'mount', '-o', 'loop', shm0 + '/IMG1.img', loop1)
    system.run(['apt-get', 'clean'])
    # カーネルのモジュールとヘッダはtarで外す(/tmpへmvすると、tmpfsなので途中で止まった時にSSDから消える)
    # ホームのgit(-uがcloneしたusilic)・.local(前のrescueで作ったusilic)・.cacheはRAMの土台に要らない(167MBあった)
    # usr/src/nvidia-*・zfs-*: dkmsが組み立てる元(約30MB)。組み立てはSSDでするので、RAMDISKには要らない
    # TEMPLATE_EXCLUDE: var/lib/kdump・dkmsのbuild・古いログ(2026-12-02)
    command = ("tar cf - --exclude='usr/lib/modules/*' --exclude='usr/src/linux-headers*' --exclude='usr/src/nvidia-*' --exclude='usr/src/zfs-*' --exclude='home/*/git' --exclude='home/*/.local' --exclude='home/*/.cache' "
               + ' '.join("'%s'" % x for x in env.conf('TEMPLATE_EXCLUDE', '').split()) + " [e-h]* root srv usr var "
               "| tar xfp - -C " + loop1)
    out(command)
    errors = env.tmp + '/tar.err'
    system.shell(command + ' 2>' + errors, cwd='/')
    error_text = (system.read_text(errors) or '').strip()
    if error_text:
        out('%s: %s' % (option, error_text))
        log.add('%s: %s' % (option, error_text))
        fs(env, log, 'umount', loop1)
        fs(env, log, 'umount', shm0)
        return False
    system.run(['rm', '-rf', loop1 + '/var/log/journal'])
    skeleton = tmp_debian(env, out)
    system.shell('tar cf - * | tar xfp - -C ' + loop1, cwd=skeleton)
    # rc.local(RAMDISKで動かす)。起動オプションu_root=のUUIDを$MNT_DEBIANの区画としてfstabへ書く
    out('create %s/etc/rc.local' % loop1)
    system.write_text(loop1 + '/etc/rc.local', data('rc.local').replace('@MNT_DEBIAN@', env.mnt_debian), 0o755)
    # RAMDISKのログはメモリ(/runの下、/runの10%まで)に。/varはSHM_LISTでtmpfsなのでどちらもメモリだが、apt等が使う
    # /varのtmpfsと取り合わない。drop-inなので、journald.confの書き方が変わっても効く
    system.makedirs(loop1 + '/etc/systemd/journald.conf.d')
    system.write_text(loop1 + '/etc/systemd/journald.conf.d/U-ram.conf', '[Journal]\nStorage=volatile\n')
    if env.on_ubuntu:  # rc.localを動かすユニット(systemdのrc.localの互換(generator)より優先される)
        system.write_text(loop1 + '/etc/systemd/system/rc-local.service', data('rc-local.service'))
        system.makedirs(loop1 + '/etc/systemd/system/multi-user.target.wants')
        system.run(['ln', '-sf', '../rc-local.service',
                    loop1 + '/etc/systemd/system/multi-user.target.wants/rc-local.service'])
    fs(env, log, 'umount', loop1)
    template = '%s/%s.gz' % (env.template_dir(), env.conf('TEMPLATE_BASE', ''))
    # xzで(2026-12-02、直接のユーザー指摘「TEMPLATEがでかすぎる」。gzipではUbuntuで724MB。名前は.gzのまま)
    from .parts import install_if_missing
    install_if_missing(env, 'xz-utils', out)
    out('xz -T0 -c %s/IMG1.img > %s' % (shm0, template))
    system.shell('xz -T0 -c %s/IMG1.img > %s' % (shm0, template))
    lap(os.path.basename(template), out)
    fs(env, log, 'umount', shm0)
    out(system.output(['df']).rstrip('\n'))
    return True


def update_strage(env, log, option, ask, out):
    """_update_strage(): -u: STRAGEを決めてマウントし、空きを確かめる(2026-12-03)。TEMPLATE(項目1484からSTRAGE)・カーネルの
    ビルド用イメージ・IMG0.img・?GB-rescue.imgを作る場所なので、-uには要る。まだ決めていなければ、その場で-a。"""
    from .options import add_strage
    from .kernel import free_kb_of
    system = env.system
    if not env.strage or env.strage == env.mnt_debian:
        out('%s: STRAGE is not set -> -a' % option)
        add_strage(env, log, ask, out)
        if not env.strage or env.strage == env.mnt_debian:
            log.add("%s: STRAGE needed ('. U -a')." % option)
            return False
    fs(env, log, 'mount', env.strage)
    if not system.is_mountpoint(env.strage):  # 前に、マウントしていない/mnt/zfsへ書いて/が埋まった
        log.add('%s: %s: not mounted.' % (option, env.strage))
        return False
    opt = env.opt_dir(env.strage)
    system.makedirs(opt)
    # 一度に一番多く置くのは?GB-rescue.imgを作る間。ビルド用イメージ・TEMPLATE(約1GB)がまだ無ければ、その分も
    need_kb = env.rescue_gb * 1000 * 1000
    if not system.exists('%s/%s.img' % (opt, env.conf('BUILD', env.ubuntu_build))):
        need_kb += int(env.conf('BUILD_IMG_GB', '7') or 7) * 1000 * 1000
    if not system.exists('%s/%s.gz' % (env.template_dir(), env.conf('TEMPLATE_BASE', ''))):
        need_kb += 1000 * 1000
    free_kb = free_kb_of(system, opt)
    out('STRAGE(%s): %dKB free (need %dKB)' % (opt, free_kb, need_kb))
    if free_kb < need_kb:
        log.add('%s: STRAGE(%s): %dKB free < %dKB.' % (option, opt, free_kb, need_kb))
        return False
    return True


def update_base(env, log, option, ask, out):
    system = env.system
    if env.on_arch:  # 項目1581: カーネルを組み立てず、mkinitcpioの読み込み用initramfsで
        from .arch import update_base_arch
        return update_base_arch(env, log, option, ask, out)
    if env.on_fedora or env.on_suse:  # 項目1591・1597: 同じくカーネルを組み立てず、dracutで
        from .fedora import update_base_rpm
        return update_base_rpm(env, log, option, ask, out)
    if not env.on_none:
        log.add('%s: Not on a NONE-KERNEL.' % option)
        return False
    if not update_strage(env, log, option, ask, out):
        return False
    os.environ['DEBIAN_FRONTEND'] = 'noninteractive'
    lap = Lap(env)
    lap.begin(option)
    no_swap_file(env, out)
    purge_old_kernels(env, log, option, out)  # zfs-dkms等が古いカーネルの分もビルドしないよう、先に(2026-12-11)
    rescue_gb = env.rescue_gb
    strage = env.strage or env.mnt_debian
    if not system.exists('/opt/BASE.u'):
        purge_to(env, log, 'DEBIAN.u', out)
        purge_ubuntu(env, out)
        purge_ubuntu_tools(env, out)
        system.stream(['apt-get', 'install', '-y'] + env.conf('BASE_LIST', '').split(), out)  # 要るパッケージを足す
        output_u(env, log, ['BASE.u'], out)
        system.run(['chmod', '444', '/opt/BASE.u'])
    env.base_purged = False
    nvidia_off(env, log, out)
    nvidia_base(env, log, out)
    zfs_base(env, log, out)
    nvidia_none_kernel(env, out)
    # Python版のusilic(RESCUE)とpython3を、RAM-*-base.gzを作る前に(取れなくても止めない)
    get_usilic_repo(env, out)
    install_usilic_py(env, log, out)
    system.stream(['apt-get', 'autoremove', '-y'], out)
    output_u(env, log, ['current.u'], out)
    head = ''.join((system.read_text('/etc/grub.d/40_custom') or '').splitlines(True)[:5])
    custom = env.conf('GRUB_CUSTOM', '')
    system.write_text('/etc/grub.d/40_custom', head + (custom + '\n' if custom else ''), 0o755)
    # journald: SSD(NONE-KERNEL)は既定(/var/log/journal、前の起動の記録が残る)のまま。RAMDISKは土台の中の
    # journald.conf.d/U-ram.confでメモリ(volatile)に。前にSSDのjournald.confをvolatileにしていたら戻す
    journald = system.read_text('/etc/systemd/journald.conf')
    if journald and re.search(r'^Storage=volatile', journald, re.M):
        out('sed -i /etc/systemd/journald.conf -e s/^Storage=volatile/#Storage=auto/')
        system.write_text('/etc/systemd/journald.conf', re.sub(r'^Storage=volatile', '#Storage=auto', journald, flags=re.M))
    if not system.exists('/opt/grub.ORG'):
        out('cp /etc/default/grub /opt/grub.ORG')
        system.run(['cp', '/etc/default/grub', '/opt/grub.ORG'])
    # 起動する項目は名前で選ぶ(GRUB_DEFAULT=saved、-nと-mはgrubenvのsaved_entryを書き換える)
    grub = system.read_text('/etc/default/grub') or ''
    if not re.search(r'^GRUB_DEFAULT=saved', grub, re.M):
        grub = re.sub(r'^GRUB_DEFAULT=.*$', 'GRUB_DEFAULT=saved\nGRUB_SAVEDEFAULT=true', grub, flags=re.M)
        grub = grub.replace('GRUB_DISABLE_OS_PROBER=false', 'GRUB_DISABLE_OS_PROBER=true')
        grub = grub.replace('#GRUB_DISABLE_OS_PROBER=', 'GRUB_DISABLE_OS_PROBER=')
        grub = grub.replace('#GRUB_TERMINAL=console', 'GRUB_TERMINAL=console')
        system.write_text('/etc/default/grub', grub)
        uefi = system.read_text('/etc/grub.d/30_uefi-firmware')
        if uefi is not None:
            system.write_text('/etc/grub.d/30_uefi-firmware', uefi.replace('OS_INDICATIONS=', '#OS_INDICATIONS='), 0o755)
    # Ubuntu: どの有線でもDHCPで(NETPLAN_ETHER)。インストーラのnetplanは、インストールの時に有った有線の名前だけなので、
    # 後から挿したUSBの有線LAN等が上がらない。前は-rのRAMDISKとnet_restartでしか置いていなかった
    # 2026-12-07、直接のユーザー報告「=IMG_2168.jpg」(H67MのSSDのUbuntu: /etc/netplanはインストーラの00-installer-config.yaml(enp4s0・enp5s0)だけで、USBの有線LAN enx8cae4cfddadd は networkd が unmanaged、DOWN のまま)
    netplan = env.conf('NETPLAN_ETHER', '/etc/netplan/91-U-ethernet.yaml') or '/etc/netplan/91-U-ethernet.yaml'
    if env.on_ubuntu and not system.exists(netplan) and system.isdir('/etc/netplan'):
        netplan_ether(env, out)
        if system.exists(netplan):
            out('netplan apply')
            system.run(['netplan', 'apply'])
    # Ubuntuはos-proberを使う(MBR・UEFIのGRUBはUbuntuのもので、同じSSDのDebianをメニューに出す)
    # 2026-12-07、直接のユーザー依頼:「ubuntuの/etc/default/grubでは`GRUB_DISABLE_OS_PROBER=true`なのでfalseでよろしく。」
    grub = system.read_text('/etc/default/grub')
    if env.on_ubuntu and grub is not None and not re.search(r'^GRUB_DISABLE_OS_PROBER=false', grub, re.M):
        out('/etc/default/grub: GRUB_DISABLE_OS_PROBER=false')
        grub = re.sub(r'^#*GRUB_DISABLE_OS_PROBER=.*\n?', '', grub, flags=re.M)
        if grub and not grub.endswith('\n'):
            grub += '\n'
        system.write_text('/etc/default/grub', grub + 'GRUB_DISABLE_OS_PROBER=false\n')
    fs(env, log, 'umount', '/usr/src')
    fs(env, log, 'mount', strage)
    if 'NONE-KERNEL' not in (system.read_text('/etc/grub.d/40_custom') or ''):
        uuid, name = env.debian_root_uuid, env.uname
        system.append_text('/etc/grub.d/40_custom', (
            "menuentry 'NONE-KERNEL' {{\n\tinsmod part_gpt\n\tinsmod part_msdos\n\tinsmod ext2\n"
            "\tsearch --no-floppy --fs-uuid --set=root {u}\n\techo\t'Loading base:vmlinuz-{k} from {u} ...'\n"
            "\tlinux\t/boot/vmlinuz-{k} root=UUID={u} ro\n\techo\t'Loading initial ramdisk ...'\n"
            "\tinitrd\t/boot/initrd.img-{k}\n\tsavedefault\n}}\n").format(u=uuid, k=name))
    if env.on_ubuntu:  # TORAM(dracutの時だけ。update-grubもする)
        toram_setup(env, log, option, out)
    if system.islink('/usr/src/build'):
        version = env.conf('KERNEL_VERSION', '')
        system.run(['rm', '-rf', '/usr/src/build', '/usr/src/CONFIG_NONE', '/usr/src/linux-source-' + version,
                    '/usr/src/linux-config-' + version])
    template = '%s/%s.gz' % (env.template_dir(), env.conf('TEMPLATE_BASE', ''))
    old = '/opt/%s.gz' % env.conf('TEMPLATE_BASE', '')
    if template != old and system.exists(old):  # TEMPLATEはSTRAGEへ(2026-12-02)。前に/optに作ったものは移す
        out('mv %s %s' % (old, env.template_dir()))
        system.makedirs(env.template_dir())
        system.run(['mv', old, template])
    if system.exists(template) and system.run(['xz', '-l', template])[0] != 0:  # 前にgzipで作ったもの(2026-12-02)
        from .parts import install_if_missing
        install_if_missing(env, 'xz-utils', out)
        out('zcat %s | xz -T0 -c > %s.xz.tmp (gzip -> xz)' % (template, template))
        if system.shell('zcat %s | xz -T0 -c > %s.xz.tmp' % (template, template))[0] == 0:
            system.run(['mv', template + '.xz.tmp', template])
        else:
            system.run(['rm', '-f', template + '.xz.tmp'])
    if not system.exists(template):
        if not make_template(env, log, option, out, lap):
            return False
    # RAMDISK(RESCUE_GB)用のカーネル
    if not _kernels(env, rescue_gb):
        if strage == env.mnt_debian:  # $BUILD.imgはSTRAGEにだけ置く
            log.add("%s: To build linux-image-*+%dgb, Strage-area needed ('. U -a')." % (option, rescue_gb))
            return False
        compile_kernel(env, log, option, [str(rescue_gb), '/'], out, lap)
        if not _kernels(env, rescue_gb):
            log.add('%s: linux-image-*+%dgb: build failed.' % (option, rescue_gb))
            return False
    extra = env.conf('EXTRA_GB', '')
    if extra.isdigit() and int(extra) != rescue_gb and not _kernels(env, int(extra)):
        if strage == env.mnt_debian:
            log.add("%s: To build linux-image-*+%sgb, Strage-area needed ('. U -a')." % (option, extra))
        else:
            compile_kernel(env, log, option, [extra, '/'], out, lap)
            if not _kernels(env, int(extra)):
                log.add('%s: linux-image-*+%sgb: build failed.' % (option, extra))
                return False
    if not _installed(env, _kernels(env, rescue_gb)[0]):
        out('dpkg -i ' + '/opt/' + _kernels(env, rescue_gb)[0])
        system.stream(['dpkg', '-i', '/opt/' + _kernels(env, rescue_gb)[0]], out)
    # /boot/initrd*+?gb*(.debを入れた時にできる)は消さない(2026-11-30、直接のユーザー依頼。前は「RAMの土台をinitrdとして
    # 使うので要らない」と消していたが、GRUBの既定の「Ubuntu」等は一番新しい+?gbをinitrd無しで起動し、外付けSSD
    # (usb-storage・uasはモジュール)が見つからず「Unable to mount root fs on unknown-block(0,0)」)
    # RAM_BASE_MOREの形(.lz4)は?GB-rescue.imgを作った後で(2026-12-02、Ubuntuの5GB-rescueで、先に作った.lz4で/optの
    # 空きが足りずimgを作れなかった)
    later = []
    update_base_image(env, log, rescue_gb, out, lap, later)
    for name in sorted(system.listdir('/opt')):
        m = re.match(r'^linux-image.*\+([0-9]+)gb_', name)
        if not m or int(m.group(1)) == rescue_gb:
            continue
        gb = int(m.group(1))
        if strage == env.mnt_debian:
            log.add("%s: To update 'RAM-*+%dgb-base.gz', please setup strage-area." % (option, gb))
            continue
        if not _installed(env, name):
            out('dpkg -i ' + '/opt/' + name)
            system.stream(['dpkg', '-i', '/opt/' + name], out)
        update_base_image(env, log, gb, out, lap, later)
    rescue = '%dGB-rescue' % rescue_gb
    # この-uでBASE.uへ戻した(nvidia_base・zfs_base・テンプレートを作る時等)なら、SSDのrootからデスクトップ等が外れている。
    # 下のsetup-debian.shはimgが無い時だけなので、作り直して戻す(2026-12-01、imgを残したまま-uしたら、NONE-KERNELが
    # lightdmもxfce4も無いまま残った)
    if getattr(env, 'base_purged', False) and system.exists('/opt/%s.img' % rescue):
        out('rm -f /opt/%s.img (BASE.u -p: rebuild)' % rescue)
        system.run(['rm', '-f', '/opt/%s.img' % rescue])
    # ?GB-rescue: tools/setup-debian.shとRESCUE_LISTで作った環境(ビルドにだけ要るものは外す)を保存する。DEBIAN区画は
    # この環境のまま残す。止まらずにrescueとusilicまで作る(rescue-USBを作るのが本分)
    if not system.exists('/opt/%s.img' % rescue):
        out(system.output(['sh', '-c', 'ls -l /opt/RAM-* /opt/linux-image-*']).rstrip('\n'))
        if 'ok installed' in system.output(['dpkg-query', '-W', '-f=${Status}', 'libelf-dev']):
            purge_to(env, log, 'BASE.u', out)  # カーネルのビルドに使ったもの(build-dep等)が残っていれば外す
            system.stream(['apt-get', 'autoremove', '--purge', '-y'], out)
        system.stream(['apt-get', 'update', '-y'], out)
        system.stream(['apt-get', 'upgrade', '-y'], out)
        if not setup_usilic(env, out):
            log.add('%s: tools/setup-debian.sh failed.' % option)
            lap('(stopped) tools/setup-debian.sh failed', out)
            return False
        lap('usilic (tools/setup-debian.sh)', out)
        system.stream(['apt-get', 'install', '-y'] + env.conf('RESCUE_LIST', '').split(), out)
        norec = env.conf('RESCUE_LIST_NOREC', '').split()
        if norec:
            system.stream(['apt-get', 'install', '-y', '--no-install-recommends'] + norec, out)
        build_list = env.conf('BUILD_LIST', 'build-dep linux').split()
        if env.conf('RESCUE_KERNEL_DEV', '') and build_list:  # カーネルを組み立てる環境も(rescueの上でネット無しでも-k)
            out('apt-get %s -y; apt-get install -y fakeroot libncurses-dev openssl' % ' '.join(build_list))
            system.stream(['apt-get'] + build_list + ['-y'], out)
            system.stream(['apt-get', 'install', '-y', 'fakeroot', 'libncurses-dev', 'openssl'], out)
        img_only = env.conf('RESCUE_IMG_ONLY', '').split()
        img_new = []
        if img_only:  # イメージを作る間だけ入れる(下で外す。RESCUE_NVIDIAのnvidia-driver)
            # 下で外すのは、ここで新しく入った物だけ(2026-12-01、autoremoveだと前からの物まで外れた)
            before = _installed_names(system)
            system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'install', '-y', '--no-install-recommends']
                          + img_only, out)
            img_new = sorted(_installed_names(system) - before)
        img_purge = env.conf('RESCUE_IMG_PURGE', '').split()
        if img_purge:  # イメージを作る間だけ外す(下で戻す)
            system.stream(['apt-get', 'purge', '-y'] + img_purge, out)
        output_u(env, log, [rescue + '.u'], out)  # 何が入っているかの記録
        save_host(env, log, option, ['rescue'], out)
        lap(rescue + '.img', out)
        purge = env.conf('RESCUE_DEV_PURGE', '').split()
        if purge:  # SSDのrootでは、またusilicをビルドできるように戻す
            system.stream(['apt-get', 'install', '-y'] + purge, out)
        if img_purge:
            system.stream(['apt-get', 'install', '-y'] + img_purge, out)
        if img_new:
            system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'purge', '-y'] + img_new, out)
        if not system.exists('%s/opt/%s.img' % (env.mnt_debian, rescue)):
            log.add('%s: %s.img: not created.' % (option, rescue))
            return False
    from .kernel import base_more, base_only_move, BASE_MORE_CMD, free_kb_of
    # 土台を/optへ移す前に、古い配布のカーネルとダウンロードしたパッケージを消して空きを作る(2026-12-11)
    purge_old_kernels(env, log, option, out)
    system.stream(['apt-get', 'clean'], out)
    # 全部を.gzと並べる空きが無ければ、どれも置き換える(2026-12-02)
    need_kb = 0
    for base in later:
        gz = '/opt/%s.gz' % base
        if not system.exists(gz):
            continue
        for c in env.conf('RAM_BASE_MORE', '').split():
            path = '/opt/%s.%s' % (base, c)
            if c in BASE_MORE_CMD and (not system.exists(path) or (system.mtime(path) or 0) < (system.mtime(gz) or 0)):
                need_kb += int((system.output(['du', '-k', gz]).split() or ['0'])[0]) * 2
    replace = free_kb_of(system, '/opt') < need_kb
    if env.conf('RAM_BASE_ONLY', ''):  # 2026-12-05
        base_only_move(env, log, later, out)
    else:
        for base in later:
            base_more(env, log, base, out, lap, replace)
    bios_initrd_check(env, log, out)
    nvidia_none_kernel(env, out)
    system.run(['rm', '-f', '/opt/current.u'])
    system.stream(['update-grub'], out)
    lap('done', out)
    entries = [t for t in entry_titles(system, '/') if re.match(r'^RAM-.*\+%dgb-base$' % rescue_gb, t)]
    rescue_entry = entries[-1] if entries else ''
    if rescue_entry:
        out("grub-set-default '%s'" % rescue_entry)
        system.run(['grub-set-default', rescue_entry])
    lines = [l for l in (system.read_text('/opt/U.opt') or '').splitlines() if not l.startswith('NEXT%d=' % rescue_gb)]
    system.write_text('/opt/U.opt', ''.join(l + '\n' for l in lines + ['NEXT%d=%s' % (rescue_gb, rescue)]))
    out(system.output(['ls', '-l', '/opt']).rstrip('\n'))
    # 再起動するかは尋ねずプロンプトへ戻る(2026-11-30、直接のユーザー依頼。終わった後に色々確かめる・timeで計るのに、
    # 毎回nと答えるのが不便)
    if rescue_entry:
        out("To boot %s, type 'reboot'." % rescue_entry)
    return True
