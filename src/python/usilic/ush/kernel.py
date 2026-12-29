"""-k(kernel_remake・_compile)と、-uが使うカーネル・RAMの土台(_update_base・_ram_entry・_correct_uuid・経過時間)。

カーネルはSTRAGEの$BUILD.img(ビルド用イメージ、ループで/opt/buildへ)の中でビルドする。ソースは/usr/srcへ(メモリが
あればtmpfs、4GB-baseではSTRAGEの$BUILD_SRC.img)。U.shと同じ手順。
"""
import re
import time

from .fs import fs


class Lap:
    """_lap_start・_lap: -uの区切りごとの経過時間を/opt/U_update.logへ(マニュアルの目安用、動きには関わらない)。"""

    def __init__(self, env):
        self.env = env
        self.start = self.previous = None

    @staticmethod
    def hms(seconds):
        return '%d:%02d:%02d' % (seconds // 3600, seconds % 3600 // 60, seconds % 60)

    def begin(self, option):
        system, env = self.env.system, self.env
        self.start = self.previous = int(time.time())
        cpu = ''
        for line in (system.read_text('/proc/cpuinfo') or '').splitlines():
            if line.startswith('model name'):
                cpu = line.split(':', 1)[1].strip()
                break
        strage = system.output(['findmnt', '-no', 'SOURCE,FSTYPE', '--target', env.strage or env.mnt_debian])
        system.append_text('/opt/U_update.log', '\n=== U.sh %s %s %s (%s, %s threads, %dGB, BUILD_IMG_GB=%s, STRAGE=%s) ===\n'
                           'time      +lap     total    step\n'
                           % (option, time.strftime('%Y-%m-%d %H:%M:%S'), system.output(['uname', '-n']).strip(), cpu,
                              system.output(['nproc']).strip(), env.mem_total_gb, env.conf('BUILD_IMG_GB', ''),
                              (strage.splitlines() or [''])[0].strip()))

    def __call__(self, step, out):
        if self.start is None:
            return
        now = int(time.time())
        line = '%s  %s  %s  %s' % (time.strftime('%H:%M:%S'), self.hms(now - self.previous), self.hms(now - self.start), step)
        out(line)
        self.env.system.append_text('/opt/U_update.log', line + '\n')
        self.previous = now


def build_image(env):
    strage = env.strage or env.mnt_debian
    return '%s/%s.img' % (env.opt_dir(strage), env.conf('BUILD', env.ubuntu_build))


def mount_build_img(env, log, out):
    """_mount_build_img(): ビルド用イメージ(STRAGEにだけ置く)が無いかBUILD_IMG_GBより小さければ作り直し、/opt/buildへ。"""
    system = env.system
    strage = env.strage or env.mnt_debian
    fs(env, log, 'mount', strage)
    image = build_image(env)
    want_kb = int(env.conf('BUILD_IMG_GB', '7') or 7) * 1000 * 1000
    size_kb = 0
    listing = system.output(['ls', '-l', image]).split()
    if len(listing) > 4 and listing[4].isdigit():
        size_kb = int(listing[4]) // 1000
    if size_kb < want_kb:  # 無いか、BUILD_IMG_GBより小さい(壊れた、またはBUILD_IMG_GBを増やした)
        system.run(['rm', '-f', image])
        system.makedirs(image.rsplit('/', 1)[0])
        out('truncate -s %d %s' % (want_kb * 1000, image))
        system.run(['truncate', '-s', str(want_kb * 1000), image])
        out('mkfs.ext4 -q ' + image)
        system.run(['mkfs.ext4', '-q', image])
    opt_build = env.conf('OPT_BUILD', '/opt/build')
    fs(env, log, 'umount', opt_build)
    out('mount -o loop %s %s' % (image, opt_build))
    fs(env, log, 'mount', '-o', 'loop', image, opt_build)


def source_on_strage(env):
    """ソース(/usr/src)をtmpfsではなくSTRAGEのイメージに置くか。8GBより小さいRAMDISK(4GB-base)では、RAMDISKとソースのtmpfsで
    メモリ8GBのマシンの空きが1GB足らずになり、-j1でもcc1(ice_common.c、850MB)がOOMで落ちた(2026-12-15)。"""
    return bool(env.on_ramdisk) and env.ramdisk_gb < 8


def mount_source_img(env, log, out):
    """STRAGEの$BUILD_SRC.img(SRC_IMG_GB、3GB)を/usr/srcへ。中身(展開したソース)は次の-kでも使い回す。"""
    system = env.system
    image = build_image(env)[:-len('.img')] + '_SRC.img'
    want_kb = int(env.conf('SRC_IMG_GB', '3') or 3) * 1000 * 1000
    listing = system.output(['ls', '-l', image]).split()
    size_kb = int(listing[4]) // 1000 if len(listing) > 4 and listing[4].isdigit() else 0
    if size_kb < want_kb:
        system.run(['rm', '-f', image])
        out('truncate -s %d %s' % (want_kb * 1000, image))
        system.run(['truncate', '-s', str(want_kb * 1000), image])
        out('mkfs.ext4 -q ' + image)
        system.run(['mkfs.ext4', '-q', image])
    fs(env, log, 'umount', '/usr/src')  # 前の-kのtmpfs
    out('mount -o loop %s /usr/src' % image)
    fs(env, log, 'mount', '-o', 'loop', image, '/usr/src')


def make_jobs(system):
    """makeを同時に動かす数(9まで)。1つに約600MBとして、今の空きメモリ(MemAvailable)から決める。メモリ8GBの4GB-baseでは、
    RAMDISKとソースのtmpfsで空きが約1GBになり、-j9ではcc1がOOMで止められた(2026-12-15)。"""
    match = re.search(r'^MemAvailable:\s+(\d+)', system.read_text('/proc/meminfo') or '', re.M)
    return max(1, min(9, int(match.group(1)) // 600000)) if match else 9


def restore_gcc(env, out):
    """rescueだけの土台(4GB-base等)では、RESCUE_BASE_EXCLUDEで外したgccの中身(cc1等)を入れ直す。パッケージは「入っている」ことに
    なっていてbuild-depでは戻らず、-kの全部のmakeが「cannot execute 'cc1'」で失敗した(2026-12-15)。説明書は入れない。"""
    system = env.system
    if system.output(['gcc', '-print-prog-name=cc1']).strip() != 'cc1':  # あれば絶対パスが返る
        return
    _, text = system.shell("grep -lE '^(/usr)?/lib(exec)?/gcc/.' /var/lib/dpkg/info/*.list", cwd='/')
    names = [l.rsplit('/', 1)[-1][:-len('.list')] for l in text.split()]
    if names:
        command = ['apt-get', 'install', '-y', '--reinstall', '-o', 'Dpkg::Options::=--path-exclude=/usr/share/doc/*'] + names
        out(' '.join(command))
        system.stream(command, out)


def compile_kernel(env, log, option, args, out, lap):
    """_compile(): args[0]が「.」なら今のカーネルの設定でRAMDISK_GBの、「-」なら配布のカーネルの設定で(args[1]が名前の
    後ろ)、数字ならそのGBのRAMDISKのカーネルを作る。args[1]が「/」ならmake oldconfigの問いは既定で、menuconfigはしない。"""
    system = env.system
    how = args[0] if args else ''
    skip = args[1] if len(args) > 1 else ''
    version_name = env.conf('KERNEL_VERSION', '')
    source = env.conf('LINUX_SOURCE', 'linux-source-' + version_name)
    new_kb, new_config = None, ''
    if how == '.':
        new_kb = env.ramdisk_gb * 1000 * 1000
        new_config = 'config-' + env.uname
        local = '+%dgb' % env.ramdisk_gb
    elif how == '-':
        images = sorted((l.split()[1] for l in system.output(['dpkg', '-l']).splitlines()
                         if len(l.split()) > 1 and 'linux-image' in l.split()[1] and version_name in l.split()[1]
                         and 'amd64' in l.split()[1]), reverse=True)
        new_config = images[0].replace('linux-image', 'config', 1) if images else ''
        local = '-' + skip if skip else ('-generic' if env.on_ubuntu else '-amd64')
    elif how.isdigit():
        new_kb = int(how) * 1000 * 1000
        local = '+%sgb' % how
    else:
        log.add("%s: Please type '. U -k (.)(-)(??)'[Enter]" % option)
        return False
    fs(env, log, 'mount', env.mnt_debian)
    mount_build_img(env, log, out)
    system.stream(['apt-get', 'update'], out)
    errors = env.tmp + '/build-dep.err'
    system.makedirs(env.tmp)
    command = 'apt %s -y' % env.conf('BUILD_LIST', 'build-dep linux')
    out(command)  # 長い(ビルドに要るものを入れる)ので、出たものをその場で出す(エラーは後で見るのでファイルへ)
    system.stream(['sh', '-c', '%s 2>%s' % (command, errors)], out)
    restore_gcc(env, out)
    on_strage = source_on_strage(env)
    if on_strage:
        mount_source_img(env, log, out)
    src = '/usr/src/' + source
    # libncurses-devも見る: 4GB-baseではソースがSTRAGEに残るので、再起動の後は「ソースがある」のにmenuconfigに要る
    # libncurses-devが無かった(2026-12-15)
    if not system.exists(src) or any('ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', name])
                                     for name in ('make', 'libncurses-dev')):
        system.stream(['apt-get', 'update'], out)
        system.stream(['apt-get', 'install', '-y', 'fakeroot', 'libncurses-dev'], out)
        error_text = system.read_text(errors) or ''
        purge = env.conf('PURGE_LIST', '').split()
        if error_text.strip() and purge:
            message = '%s: %s' % (option, error_text.strip())
            out(message)
            log.add(message)
            system.stream(['dpkg', '--purge'] + purge, out)
        if not system.exists(src):
            if not on_strage:
                fs(env, log, 'umount', '/usr/src')
            installed = 'linux-source' in system.output(['dpkg', '-l'])
            if env.on_ubuntu:
                if env.mem_total_gb >= 8 and not on_strage:
                    out('mount -t tmpfs -o size=2200000K /dev/shm /usr/src')
                    fs(env, log, 'mount', '-t', 'tmpfs', '-o', 'size=2200000K', '/dev/shm', '/usr/src')
                if installed:
                    system.stream(['dpkg', '--purge', 'linux-source', source], out)
                system.stream(['apt-get', 'install', '-y', 'linux-source'], out)
                out('Extracting %s.tar.bz2 ...' % source)
                system.shell('mv %s/%s.tar.bz2 .. && tar xfj ../%s.tar.bz2 && rm ../%s.tar.bz2'
                             % (source, source, source, source), cwd='/usr/src')
            elif env.on_ramdisk or env.on_wsl or (env.on_none and env.mem_total_gb >= 8):
                if not on_strage:
                    out('mount -t tmpfs -o size=2200000K /dev/shm /usr/src')  # Debian 13(6.12)では1600000Kでは不足
                    fs(env, log, 'mount', '-t', 'tmpfs', '-o', 'size=2200000K', '/dev/shm', '/usr/src')
                if installed:
                    system.stream(['dpkg', '--purge', 'linux-source', source, 'linux-config-' + version_name], out)
                system.stream(['apt-get', 'install', '-y', 'linux-source'], out)
                config = env.conf('LINUX_CONFIG', 'linux-config-' + version_name)
                none = env.conf('CONFIG_NONE', 'config.amd64_none_amd64')
                out('Extracting %s.tar.xz ...' % source)
                system.shell('xzcat %s.tar.xz | tar xf - && xzcat %s/%s.xz > CONFIG_NONE && rm %s.tar.xz %s/%s.xz'
                             % (source, config, none, source, config, none), cwd='/usr/src')
        out(system.output(['df']).rstrip('\n'))
        lap('%s -> /usr/src' % source, out)
    if not system.exists(src):  # 展開に失敗(版の食い違い等)。make等を続けても全部失敗するだけなので止める(2026-11-25)
        message = '%s: %s: No such directory' % (option, src)
        out(message)
        log.add(message)
        return False
    if not system.exists(src + '/.config'):
        if new_config:
            out('cp %s/boot/%s .config' % (env.mnt_debian, new_config))
            system.run(['cp', '%s/boot/%s' % (env.mnt_debian, new_config), src + '/.config'])
        else:
            if env.on_ubuntu:
                system.run(['cp', '%s/boot/%s' % (env.mnt_debian, env.conf('LINUX_CONFIG', '')), src + '/.config'])
            else:
                out('cp ../CONFIG_NONE .config')
                system.run(['cp', '/usr/src/CONFIG_NONE', src + '/.config'])
            _edit_config(system, src + '/.config', [
                ('CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y', '# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT is not set')])
        if new_kb:  # 「.」で配布のカーネルの設定を元にした時も(項目1600からRAMDISKも配布のカーネル)
            _edit_config(system, src + '/.config', [('CONFIG_BLK_DEV_RAM=m', 'CONFIG_BLK_DEV_RAM=y'),
                                                    ('CONFIG_EXT4_FS=m', 'CONFIG_EXT4_FS=y')])
            text = system.read_text(src + '/.config') or ''
            system.write_text(src + '/.config', re.sub(r'^CONFIG_BLK_DEV_RAM_SIZE=.*$',
                                                       'CONFIG_BLK_DEV_RAM_SIZE=%d' % new_kb, text, flags=re.M))
        else:
            _edit_config(system, src + '/.config', [
                ('CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y', '# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT is not set')])
        if env.on_ubuntu:
            _edit_config(system, src + '/.config', [
                ('CONFIG_INPUT_EVBUG=m', 'CONFIG_INPUT_EVBUG=n'), ('debian/canonical-certs.pem', ''),
                ('debian/canonical-revoked-certs.pem', ''), ('CONFIG_DEBUG_INFO_BTF=y', 'CONFIG_DEBUG_INFO_BTF=n'),
                ('CONFIG_DEBUG_INFO_DWARF5=y', 'CONFIG_DEBUG_INFO_DWARF5=n')])
        if skip == '/':  # -uの途中: 新しい設定の問い(make oldconfig)は既定で、menuconfigはしない
            out('make oldconfig')
            system.shell('yes "" | make oldconfig', cwd=src)
        else:
            if how != '.':
                out('make oldconfig')
                system.interactive(['make', 'oldconfig'], cwd=src)
            out('make menuconfig')
            system.interactive(['make', 'menuconfig'], cwd=src)
        out('make mrproper')
        system.stream(['sh', '-c', 'cp .config .. && make mrproper && cp ../.config .'], out, cwd=src)
    opt_build = env.conf('OPT_BUILD', '/opt/build')
    out('ln -sf %s /usr/src' % opt_build)
    system.run(['ln', '-sf', opt_build, '/usr/src'])
    system.run(['mv', '-fv', src + '/.config', '/usr/src/build'])
    for cmd in (['scripts/config', '--file', '../build/.config', '--disable', 'DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT',
                 '--disable', 'DEBUG_INFO_DWARF4', '--disable', 'DEBUG_INFO_DWARF5', '--enable', 'DEBUG_INFO_NONE'],
                # モジュールを1つずつ署名しない(MODULE_SIG_ALL)。MODULE_SIG(署名の確かめ)は残す
                ['scripts/config', '--file', '../build/.config', '--disable', 'MODULE_SIG_ALL']):
        out(' '.join(cmd))
        system.run(cmd, cwd=src)
    disable = env.conf('KERNEL_DISABLE', '').split()
    if disable:  # 今では使われないもの等を外す(/lib/modulesを小さく)
        out('scripts/config --file ../build/.config --disable ' + ' '.join(disable))
        cmd = ['scripts/config', '--file', '../build/.config']
        for name in disable:
            cmd += ['--disable', name]
        system.run(cmd, cwd=src)
    enable = env.conf('KERNEL_ENABLE', '').split()
    if enable:  # 足すもの(LEGACY_PTYS: 旧C版のSHELLはBSD形式の擬似端末を使う)
        out('scripts/config --file ../build/.config --enable ' + ' '.join(enable))
        cmd = ['scripts/config', '--file', '../build/.config']
        for name in enable:
            cmd += ['--enable', name]
        system.run(cmd, cwd=src)
    if env.on_ubuntu:  # Ubuntuの署名鍵(debian/canonical-*.pem)はソースに含まれないので常に空に
        system.run(['scripts/config', '--file', '../build/.config', '--set-str', 'SYSTEM_TRUSTED_KEYS', '',
                    '--set-str', 'SYSTEM_REVOCATION_KEYS', ''], cwd=src)
    jobs = '-j%d' % make_jobs(system)
    for cmd in (['make', 'O=../build/', 'olddefconfig'], ['make', jobs, 'O=../build/', 'LOCALVERSION=' + local],
                ['make', 'modules', jobs, 'O=../build/', 'LOCALVERSION=' + local],
                ['make', 'bindeb-pkg', 'INSTALL_MOD_STRIP=1', 'DPKG_FLAGS=-d', 'O=../build/', 'LOCALVERSION=' + local]):
        out(' '.join(cmd))
        if system.stream(cmd, out, cwd=src) != 0:  # 続けても全部失敗し、.debが無いのに「できた」ことになっていた(2026-12-15)
            message = '%s: %s: failed' % (option, ' '.join(cmd))
            out(message)
            log.add(message)
            fs(env, log, 'umount', opt_build)
            fs(env, log, 'umount', env.mnt_debian)
            return False
    lap('linux-image-*%s .deb' % local, out)
    # .debはSTRAGEへ置く(2026-12-15、直接のユーザー依頼)。SSDの/optに置くと、-uが配布のカーネルの分と両方の土台を作り、
    # Ubuntuの/(14G)が99%になった。使う時はSSDの/optへ移すと、-uがその大きさの配布のカーネルの代わりに使う(base_targets)
    store = store_dir(env)
    if store != '/opt':
        # 今作ったものだけ(NONE-KERNELでは/optはSSDで、*.debだと入れ替えて使っている他の大きさのカーネルや
        # usilic_*.debまで移した、2026-12-15)
        debs = '/opt/linux-*%s_*.deb /opt/linux-libc-dev_*.deb /opt/linux-upstream_*' % local
        out('mv %s %s' % (debs, store))
        system.makedirs(store)
        system.shell('mv %s %s' % (debs, store))
    fs(env, log, 'umount', opt_build)
    fs(env, log, 'umount', env.mnt_debian)
    return True


def store_dir(env):
    """-kの.debを置く所: STRAGEの区画があればそのimg.*(BUILD_*.imgと同じ所)、無ければDEBIAN区画の/opt。"""
    if env.strage and env.strage != env.mnt_debian:
        return env.opt_dir(env.strage)
    return '/opt' if env.system.islink(env.mnt_debian) else env.mnt_debian + '/opt'


def _edit_config(system, path, pairs):
    text = system.read_text(path) or ''
    for old, new in pairs:
        text = text.replace(old, new)
    system.write_text(path, text)


def kernel_remake(env, log, option, args, out, lap=None):
    """kernel_remake()(-k)。"""
    from .parts import install_if_missing
    if (env.on_none or env.on_ramdisk) and (env.strage or env.mnt_debian) == env.mnt_debian:  # $BUILD.imgを置く所
        log.add("%s: Strage-area needed ('. U -a')." % option)
        return False
    if env.on_wsl and args[:1] == ['.']:
        log.add("%s: Please type '. U -k ??(GB)'[Enter]" % option)
        return False
    install_if_missing(env, 'openssl', out)
    if not compile_kernel(env, log, option, args, out, lap or (lambda step, out: None)):
        return False
    gb = args[0] if args and args[0].isdigit() else str(env.ramdisk_gb) if args[:1] == ['.'] else ''
    if gb:  # 印。-uは、印のある大きさの/opt/linux-image-*+?gb*.debだけ土台を作る(前の-uが組み立てたものは使わない)
        system = env.system
        marks = sorted(set(env.opt.get('KERNEL_K', '').split() + [gb]), key=int)
        paths = ['/opt/U.opt'] + ([env.mnt_debian + '/opt/U.opt'] if env.on_ramdisk else [])
        if env.on_ramdisk:
            fs(env, log, 'mount', env.mnt_debian)
        for path in paths:
            lines = [l for l in (system.read_text(path) or '').splitlines() if not l.startswith('KERNEL_K=')]
            system.write_text(path, ''.join(l + '\n' for l in lines + ['KERNEL_K="%s"' % ' '.join(marks)]))
        store = store_dir(env)
        if not (env.strage and env.strage != env.mnt_debian):
            out("To make 'RAM-*+%sgb-base' with this kernel: '. U -u' on the NONE-KERNEL." % gb)
        else:
            out("To use this kernel instead of the distribution's for %sGB: 'mv %s/linux-*+%sgb_*.deb /opt' "
                "on the NONE-KERNEL (SSD) and '. U -u'." % (gb, store, gb))
    return True


def correct_uuid(env, log, path, part_from, part_to, efi=None):
    """_correct_uuid(): ファイルpathの中の区画part_fromのUUIDをpart_toのUUIDへ。efiがあればpathをfstabとして/boot/efiの
    行を作り直す(STRAGE等の行は除く)。"""
    system = env.system
    uuid_from = system.output(['blkid', '-c', '/dev/null', '-s', 'UUID', '-o', 'value', part_from]).strip()
    uuid_to = system.output(['blkid', '-c', '/dev/null', '-s', 'UUID', '-o', 'value', part_to]).strip()
    if not uuid_from or not uuid_to:
        log.add('_correct_uuid: %s %s: UUID not found.' % (part_from, part_to))
        return False
    text = (system.read_text(path) or '').replace(uuid_from, uuid_to)
    if efi:
        # ArchはEFIの区画を/bootへ(カーネルもそこ、項目1587)
        point = '/boot' if getattr(env, 'on_arch', False) else '/boot/efi'
        lines = [l for l in text.splitlines()
                 if not any(m in l for m in ('/boot/efi', '/mnt/cifs', '/mnt/ext4', '/mnt/ntfs', '/mnt/exfat', '/mnt/zfs'))
                 and not (l.split()[1:2] == [point] and not l.lstrip().startswith('#'))]
        efi_uuid = system.output(['blkid', '-c', '/dev/null', '-s', 'UUID', '-o', 'value', efi]).strip()
        text = ''.join(l + '\n' for l in lines) + 'UUID=%s %s vfat umask=0077 0 1\n' % (efi_uuid, point)
    system.write_text(path, text)  # 中身だけ書き換える(40_customの実行権を残す)
    return True


NOUVEAU_CONF = '/etc/modprobe.d/U-nouveau.conf'
NOUVEAU_OFF = '# U.sh: NVIDIA の純正ドライバを使う（nouveau が先に GPU を取ると読み込めない）\nblacklist nouveau\noptions nouveau modeset=0\n' \
    'options nvidia-current-open-drm modeset=1 fbdev=1\n'  # 無いと*-baseのコンソールが大きな文字(Debianは名前を変えて入れる)
PCI_RESIZE_CALL = 'pci_resize_resource(pci_dev, NV_GPU_BAR1, requested_size);'


def nvidia_pci_resize(env, module, out):
    """_nvidia_pci_resize(): moduleのpci_resize_resourceが引数4つなら、nvidiaのnv-pci.c(3つで呼ぶ)を合わせる(2026-11-26)。
    Debian 13のlinux-source 6.12.118では4つ目(除くBAR)が増えていて(stableへ戻された変更)、trixieの550.163.01が
    組み立てられなかった。0は「除くBAR無し」(前と同じ動き)。dkmsは組み立てのたびに/usr/src/nvidia-*から写すので、そこを直す。"""
    system = env.system
    # 配布のカーネルのheadersは2つに分かれていて、pci.hはlinux-headers-*-commonの方(/lib/modules/〜/sourceがそこを指す)。
    # 宣言は「int __must_check pci_resize_resource(」(6.12.122+deb13)。「,」の数で引数を数える(2026-12-29、配布のカーネルにも
    # 4つ目が入り、ZFS_LISTのheadersを入れた時のdkmsのnvidiaの組み立てが失敗した。直接のユーザー報告)
    decl = ''
    for path in ('/lib/modules/%s/source/include/linux/pci.h' % module, '/lib/modules/%s/build/include/linux/pci.h' % module,
                 '/usr/src/linux-headers-%s/include/linux/pci.h' % module):
        header = system.read_text(path)
        if header is not None:
            m = re.search(r'^int .*pci_resize_resource\(struct pci_dev[^;]*;', header, re.M)
            decl = m.group(0) if m else ''
            break
    if decl.count(',') != 3:  # 4つでなければ(見つからない時も)何もしない
        return
    for name in system.listdir('/usr/src'):
        path = '/usr/src/%s/nvidia/nv-pci.c' % name
        if not name.startswith('nvidia-'):
            continue
        text = system.read_text(path) or ''
        if PCI_RESIZE_CALL in text:
            out('sed -i %s (pci_resize_resource: 4 args)' % path)
            system.write_text(path, text.replace(PCI_RESIZE_CALL, PCI_RESIZE_CALL[:-2] + ', 0);'))


def nvidia_configure(env, log, out):
    """_nvidia_configure(): 入れた時のdkmsの組み立てが失敗した: nv-pci.cを作ったカーネルに合わせてから、設定をやり直す
    (2026-11-27)。入れ直したnvidia-*(/usr/src/nvidia-*)は直す前の版で、入れる時(postinst)のdkmsの組み立てが6.12.118
    では通らない(2026-11-27の失敗そのものはgccが無かったため。U.shのNVIDIA_LISTにgcc等を足した)。"""
    system = env.system
    for module in sorted(system.listdir('/lib/modules')):  # 配布のカーネルにも(2026-12-29、6.12.122+deb13-amd64)
        nvidia_pci_resize(env, module, out)
    out('dpkg --configure -a')
    if system.stream(['dpkg', '--configure', '-a'], out) == 0:
        return True
    nvidia_make_log(env, log)
    return False


def nvidia_make_log(env, log):
    """_nvidia_make_log(): dkmsの組み立てが失敗した時のmake.logを/opt/dkms-make.logに残す(次の組み立てで上書きされるので)。"""
    system = env.system
    _, text = system.shell('ls /var/lib/dkms/nvidia*/*/build/make.log 2>/dev/null', cwd='/')
    for path in text.split():
        system.run(['cp', path, '/opt/dkms-make.log'])
        log.add('-u: %s -> /opt/dkms-make.log' % path)


def kernel_headers(env, module, out):
    """dkmsが要るmoduleのヘッダが無ければ入れる: -kのカーネルは/optの.deb、配布のカーネルはapt(項目1600)。"""
    system = env.system
    if system.exists('/lib/modules/%s/build' % module):  # existsは指す先を見る(tmpfsへ入って消えたheadersも入れ直す)
        return
    debs = [n for n in system.listdir('/opt') if n.startswith('linux-headers-%s_' % module) and n.endswith('.deb')]
    if debs:
        out('dpkg -i /opt/' + debs[0])
        system.run(['dpkg', '-i', '/opt/' + debs[0]])
    elif not re.search(r'\+[0-9]+gb$', module):
        out('apt-get install -y linux-headers-' + module)
        system.stream(['apt-get', 'install', '-y', 'linux-headers-' + module], out)


def zfs_module(env, log, module, out):
    """_zfs_module(): 作ったカーネル向けにdkmsでZFSのモジュールを組み立てる(2026-11-28。RAM-*-base.gzへ/lib/modulesごと写る)。"""
    import re
    system = env.system
    dkms_dir = '/lib/modules/%s/updates/dkms' % module
    if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', 'zfs-dkms']) or \
            any(n.startswith('zfs.ko') for n in system.listdir(dkms_dir) + system.listdir('/lib/modules/%s/kernel/zfs' % module)
                + system.listdir('/lib/modules/%s/ubuntu/dkms/zfs' % module)):  # Ubuntu 26.04の配布のカーネルに付いてくる分
        return
    if system.is_mountpoint('/usr/src'):  # nvidia_moduleと同じ(Linuxのソースのtmpfsがdkmsの元を隠す)
        out('umount /usr/src')
        fs(env, log, 'umount', '/usr/src')
    kernel_headers(env, module, out)
    versions = [n[len('zfs-'):] for n in system.listdir('/usr/src') if n.startswith('zfs-')]
    versions.sort(key=lambda v: [int(x) if x.isdigit() else x for x in re.split(r'[.-]', v)])
    version = versions[-1] if versions else ''
    out('dkms install -m zfs -v %s -k %s' % (version, module))
    system.stream(['dkms', 'install', '-m', 'zfs', '-v', version, '-k', module], out)
    if not any(n.startswith('zfs.ko') for n in system.listdir(dkms_dir)):
        log.add('-u: %s/zfs.ko: not built (dkms).' % dkms_dir)


def nvidia_module(env, log, module, out):
    """_nvidia_module(): 作ったカーネル向けにdkmsで純正ドライバのモジュールを組み立てる(RAM-*-base.gzへ/lib/modulesごと写る)。"""
    system = env.system
    # dkmsではなくNVIDIA_LISTの先頭(nvidia-*dkms*)で見る: GPUが無い機械でも、ZFS(zfs-dkms)だけでdkmsは入る
    if not env.conf('NVIDIA_LIST', '') or getattr(env, 'nvidia_na', False) or 'ok installed' not in system.output(
            ['dpkg-query', '-W', '-f=${Status}', env.conf('NVIDIA_LIST', '').split()[0]]):
        return
    # Debianの?GB(rescue)のカーネルはnouveauのまま(2026-11-27、直接のユーザー判断。他は空きに余裕がある)。rescueには
    # 描画の側(nvidia-driver、約360MB)が入らず、nvidiaではXがmodesetting(glamorをMesaで加速できない)になって、ログインも
    # プログラムの起動も遅く、音も途切れた。dkmsがカーネルを入れた時に組み立てた分と、土台のnouveauを止める設定・GSPの
    # firmwareも外す
    if not env.on_ubuntu and module.endswith('+%dgb' % env.rescue_gb) and not env.conf('RESCUE_NVIDIA', ''):
        dkms_dir = '/lib/modules/%s/updates/dkms' % module
        if any(n.startswith('nvidia') for n in system.listdir(dkms_dir)):  # nvidiaだけ(ZFSは残す、2026-11-28)
            out('rm -f %s/nvidia*; depmod %s (%dGB: nouveau)' % (dkms_dir, module, env.rescue_gb))
            system.shell('rm -f %s/nvidia*' % dkms_dir, cwd='/')
            system.run(['depmod', module])
        return
    # カーネルを作った時の/usr/srcのtmpfs(Linuxのソース)を外す。付けたままだと、SSDの/usr/srcのdkmsの元(nvidia-*)が
    # 隠れて組み立てられず(dkms statusは「added」のまま)、headersもtmpfsへ入って再起動で消えた(2026-11-26)
    if system.is_mountpoint('/usr/src'):
        out('umount /usr/src')
        fs(env, log, 'umount', '/usr/src')
    kernel_headers(env, module, out)
    nvidia_pci_resize(env, module, out)
    out('dkms autoinstall -k ' + module)
    system.stream(['dkms', 'autoinstall', '-k', module], out)
    # Ubuntuはnvidia.ko.zst、Debianはnvidia-current-open.ko.xz(名前を変えて入れる)
    built = nvidia_built(system, module)
    if not built:
        # 配布のカーネル(brd、項目1600)では、nvidia_none_kernelがSSDのモジュールを消した後もdkmsは「installed」と覚えていて、
        # autoinstallは何もしない(2026-12-29、Debian 13の-uで「not built」になり、nouveauを止めた土台にnvidiaが無く
        # Xが出なかった)。--forceで入れ直す
        _, status = system.shell('dkms status -k %s 2>/dev/null' % module, cwd='/')
        for line in status.splitlines():
            m = re.match(r'^(nvidia[^/,\s]*)[/,]\s*([^,\s]+)', line)
            if m:
                out('dkms install --force %s/%s -k %s' % (m.group(1), m.group(2), module))
                system.stream(['dkms', 'install', '--force', '%s/%s' % (m.group(1), m.group(2)), '-k', module], out)
        built = nvidia_built(system, module)
    if not built:
        log.add('-u: /lib/modules/%s/updates/dkms/nvidia.ko: not built (dkms).' % module)
        nvidia_make_log(env, log)
        return
    # Debian: nouveauを止める(2026-11-26)。止める設定(nvidia-blacklists-nouveau.conf)はnvidia-driverが入れる「nvidia」の
    # alternativesにしか無く、-dの前のRAMDISK(*-base)ではnouveauが先にGPUを取って「NVRM: GPU 0000:01:00.0 is already
    # bound to nouveau.」になった。RAMDISKの土台へ(nvidia_base_files())。SSD(NONE-KERNEL)には置かない(2026-11-28)。NONE-KERNELの
    # カーネル(配布のもの)にはnvidiaを組み立てないので、置くとnouveauも止まって低解像度になった。前に置いた分は消し、
    # initramfs(中にmodprobe.dが入る)も作り直す
    if not env.on_ubuntu:
        if system.exists(NOUVEAU_CONF):
            release = system.output(['uname', '-r']).strip()
            out('rm -f %s; update-initramfs -u -k %s' % (NOUVEAU_CONF, release))
            system.run(['rm', '-f', NOUVEAU_CONF])
            system.stream(['update-initramfs', '-u', '-k', release], out)


INITRD_CHECK = ('\tif [ "$?" != 0 ]; then echo "The initrd could not be loaded. Press Enter to reboot."; '
                'read; reboot; fi\n')


def add_initrd_check(text):
    """40_customのRAM-*-baseのinitrdの行の直後に、INITRD_CHECKが無ければ足す。"""
    lines = text.split('\n')
    check = INITRD_CHECK.rstrip('\n')
    out = []
    for i, line in enumerate(lines):
        out.append(line)
        if re.match(r'\t(initrd\t/opt/RAM-.*-base\.gz$|if \[ -f /opt/RAM-.*-base\.lz4 \])', line) and \
                (i + 1 >= len(lines) or lines[i + 1] != check):
            out.append(check)
    return '\n'.join(out)


U_BASE_DIR = '/etc/u-base'
DRACUT_U_BASE = '/usr/lib/dracut/modules.d/98u-base'
# 読み込み用のinitramfsに要らないdracutのモジュール(画面・ネットワーク等、大きくなるだけ)
DRACUT_U_BASE_OMIT = 'plymouth drm network nfs iscsi nbd lvm mdraid dmraid crypt multipath fcoe'


U_BRD = """#!/bin/sh
# U.sh -u が作る（dracut、RAM-*-loader.img の中の /usr/bin/u-brd.sh）。brd（/dev/ram0）を u_gb= GB で読み込む
gb=`sed -n 's/.*u_gb=\\([0-9]*\\).*/\\1/p' /proc/cmdline`
[ -n "$gb" ] || exit 0
modprobe brd rd_nr=1 rd_size=$((gb * 1000000))
udevadm settle --timeout=10
exit 0
"""


def dracut_u_base(system):
    """dracutのモジュール98u-base(u-base.shと、brdをu_gb=の大きさで読み込むu-brd.sh)を書く。Ubuntu・Fedora・openSUSEで共通。"""
    from .update import data
    system.makedirs(DRACUT_U_BASE)
    setup = data('u-base-module-setup.sh').replace(
        '    inst_simple "$moddir/u-base.sh" /usr/bin/u-base.sh\n',
        '    inst_simple "$moddir/u-base.sh" /usr/bin/u-base.sh\n'
        '    inst_multiple modprobe udevadm\n    inst_simple "$moddir/u-brd.sh" /usr/bin/u-brd.sh\n')
    service = data('u-base.service').replace('ExecStart=', 'ExecStartPre=/usr/bin/u-brd.sh\nExecStart=')
    system.write_text(DRACUT_U_BASE + '/module-setup.sh', setup, 0o755)
    system.write_text(DRACUT_U_BASE + '/u-base.service', service, 0o644)
    system.write_text(DRACUT_U_BASE + '/u-base.sh', data('u-base.sh'), 0o755)
    system.write_text(DRACUT_U_BASE + '/u-brd.sh', U_BRD, 0o755)


def ram_loader(env, log, module, out, label=None):
    """_ram_loader(): moduleのカーネルで、RAMの土台を/dev/ram0へ展開する小さなinitramfs(/opt/RAM-label-loader.img)を
    作る。作れればTrue。labelはmodule(-kのカーネル)か、配布のカーネル(brd、項目1600)なら「版+?gb」。
    2026-12-04、直接のユーザー報告・依頼: BIOSのH67M(i7-3770、Sandy Bridge)で、UbuntuのRAM-*-base(約670MiB)が
    「couldn't find suitable memory target」で読めなかった。BIOSのGRUB 2.12以降はinitrdを約896MiBより下のひと続きの
    空きに置くが、lsmmapでは512MiB(2MiB)と1GiB(4KiB)の所が予約されていて、一番大きな空きでも約480MiBだった
    (Sandy Bridgeの内蔵GPUのため)。GRUBにはこれ(数十MB)だけを読ませ、土台はinitramfsの中でカーネルが区画から読んで
    展開する(u-base.sh、起動オプションu_base=)。dracutがあればdracut(Ubuntu)、無ければinitramfs-tools(Debian)で。"""
    from .update import data
    system = env.system
    label = label or module
    img = '/opt/RAM-%s-loader.img' % label
    script = U_BASE_DIR + '/u-base.sh'
    system.makedirs(U_BASE_DIR)
    if system.read_text(script) != data('u-base.sh'):
        system.write_text(script, data('u-base.sh'), 0o755)
    newest = max(system.mtime('/boot/vmlinuz-' + module) or 0, system.mtime(script) or 0)
    if system.exists(img) and (system.mtime(img) or 0) > newest:
        return True
    from .parts import install_if_missing
    install_if_missing(env, 'lz4', out)  # 展開に使う lz4・xz を必ず入れる(Z390UD で lz4 が入っておらず「lz4: not found」になった。2026-12-05、直接のユーザー報告)
    install_if_missing(env, 'xz-utils', out)
    if 'ok installed' in system.output(['dpkg-query', '-W', '-f=${Status}', 'dracut']):
        dracut_u_base(system)
        argv = ['dracut', '--force', '--no-hostonly', '--add', 'u-base'] + (['--add-drivers', 'brd'] if label != module else []) + \
            ['--omit', DRACUT_U_BASE_OMIT, img, module]
    else:
        conf = U_BASE_DIR + '/initramfs-tools'  # ふだんの/etc/initramfs-toolsには足さない
        system.run(['rm', '-rf', conf])
        system.run(['cp', '-a', '/etc/initramfs-tools', conf])
        system.makedirs(conf + '/hooks')
        system.makedirs(conf + '/scripts/init-premount')
        system.write_text(conf + '/hooks/u-base', data('u-base-hook'), 0o755)
        system.write_text(conf + '/scripts/init-premount/u-base', data('u-base-premount'), 0o755)
        text = system.read_text(conf + '/initramfs.conf') or ''
        text = re.sub(r'^MODULES=.*$', 'MODULES=most', text, flags=re.M)  # どの機械でも(USB等)
        system.write_text(conf + '/initramfs.conf', text)
        argv = ['mkinitramfs', '-d', conf, '-o', img, module]
    out(' '.join(argv))
    if system.stream(argv, out) != 0 or not system.exists(img):
        system.run(['rm', '-f', img])
        log.add("-u: %s: not made (%s)." % (img, "'RAM-%s-base' can't boot" % label if label != module else
                                             "'RAM-%s-base' loads the base with GRUB" % module))
        return False
    return True


def remove_entries(text, titles):
    """40_customから、名前がtitlesの起動項目(menuentry '名前' {から}まで)を除く。"""
    heads = set("menuentry '%s' {" % t for t in titles)
    out, skip = [], False
    for line in text.split('\n'):
        if line in heads:
            skip = True
        if not skip:
            out.append(line)
        elif line == '}':
            skip = False
    return '\n'.join(out)


def ram_entry(env, module, loader=False, label=None, gb=0):
    """_ram_entry(): RAM-module-baseの起動項目を40_customへ(u_root=はrc.localがDEBIAN区画として使う)。
    loader(/opt/RAM-module-loader.img、ram_loader())があれば、GRUBはそれだけを読み、土台はinitramfsの中で展開する
    (u_base=、.lz4が無ければ.gz)。「(xz)」は.gzを。GRUBが土台をinitrdとして読む前の形も「(GRUB)」として残す。
    loaderが無ければ前の形(「RAM-module-base」と「(xz)」)。作るたびに、この3つを除いてから書き直す。
    label(「版+?gb」)があれば配布のカーネル(brd、項目1600): u_gb=を足し、カーネルは/optに写したもの。RAMDISKはinitramfsの
    中で作るので、GRUBが土台を読む「(GRUB)」は無い。"""
    system = env.system
    brd = bool(label) and label != module
    label = label or module
    vmlinuz = '/opt/RAM-%s-vmlinuz' % module if brd else '/boot/vmlinuz-' + module
    before = system.read_text('/etc/grub.d/40_custom') or ''
    # initrdが読めなければEnterを待って再起動する(GRUBの「Press any key」は10秒で切れ、initrdの無いまま起動してpanicして
    # いた、2026-12-04の直接のユーザー報告・依頼、U.shと同じ)。前に作った項目にも足す
    custom = add_initrd_check(before)
    # UbuntuのGRUB(2.14、UEFI)は、読み込むファイルをTPMに記録するためにinitrdを丸ごともう一度読み込むので、
    # RAM-*-base.gz(600MB前後)で「out of memory」になった(DebianのGRUBでは読めた)。UEFIの時はtpmを外す。
    # 先にinsmodするのは、tpmの無いGRUB(-mのUSB、TPMの無い機械)で「no such module」と出さないため(項目1604)
    tpm = '\tif [ "$grub_platform" = efi ]; then insmod tpm; rmmod tpm; fi\n' if env.on_ubuntu else ''
    # .lz4(RAM_BASE_MORE)があればそちらを既定に、.gz(xz)を読む「(xz)」の項目も(2026-12-01、U.shと同じ)
    gz = '\tinitrd\t/opt/RAM-%s-base.gz\n' % label + INITRD_CHECK
    lz4 = ('\tif [ -f /opt/RAM-{m}-base.lz4 ]; then initrd /opt/RAM-{m}-base.lz4; '
           'else initrd /opt/RAM-{m}-base.gz; fi\n').format(m=label) + INITRD_CHECK
    uuid = env.debian_root_uuid

    def text(title, initrd, option=''):
        return ("menuentry '{n}' {{\n{t}\tinsmod part_gpt\n\tinsmod part_msdos\n\tinsmod ext2\n"
                "\tsearch --no-floppy --fs-uuid --set=root {u}\n\techo\t'Loading base:vmlinuz-{m} from {u} ...'\n"
                "\tlinux\t{k} root=/dev/ram0 ro{g} u_root={u}{o}\n\techo\t'Loading initial ramdisk ...'\n"
                "{i}\tsavedefault\n}}\n").format(n=title, m=module, u=uuid, t=tpm, i=initrd, o=option, k=vmlinuz,
                                              g=' u_gb=%d' % gb if brd else '')
    base = 'RAM-%s-base' % label
    xz, by_grub = base + ' (xz)', base + ' (GRUB)'
    have_gz = system.exists('/opt/%s.gz' % base)  # .lz4だけ(RAM_BASE_ONLY)なら「(xz)」は作らない(2026-12-05)
    if loader:
        load = '\tinitrd\t/opt/RAM-%s-loader.img\n' % label + INITRD_CHECK
        entries = (text(base, load, ' u_base=/opt/%s' % base) +
                   (text(xz, load, ' u_base=/opt/%s.gz' % base) if have_gz else '') +
                   ('' if brd else text(by_grub, lz4)))
    else:
        entries = text(base, lz4) + (text(xz, gz) if have_gz else '')
    custom = remove_entries(custom, (base, xz, by_grub))
    if custom and not custom.endswith('\n'):
        custom += '\n'
    if custom + entries != before:
        system.write_text('/etc/grub.d/40_custom', custom + entries)


def trim_base(env, gb, loop0, out):
    """rescueだけの土台(loop0にマウントした?GBのイメージ)から、RESCUE_BASE_EXCLUDE(gcc・nvidia・amdgpuのfirmware・説明書)を
    外す(RESCUE_BASE_KEEPは残す)。Arch・Fedoraの土台(arch.base_image)でも。"""
    system = env.system
    # rescueだけの土台(EXTRA_GBと同じ大きさの土台はデスクトップの純正nvidiaも使うので外さない、2026-11-30)
    if gb == env.rescue_gb and str(gb) != env.conf('EXTRA_GB', ''):
        for x in env.conf('RESCUE_BASE_EXCLUDE', '').split():
            if env.conf('RESCUE_NVIDIA', '') and x == 'usr/lib/firmware/nvidia':  # GSP(nvidia-openが使う、2026-12-01)
                continue
            keep = [k for k in env.conf('RESCUE_BASE_KEEP', '').split() if k.startswith(x + '/')]  # 2026-12-02(polaris*)
            if keep:
                out('rm -rf %s/%s (except %s)' % (loop0, x, ' '.join(keep)))
                tar = '%s/keep.tar' % env.tmp
                system.shell('tar cf - %s 2>/dev/null > %s' % (' '.join(keep), tar), cwd=loop0)
                system.run(['rm', '-rf', '%s/%s' % (loop0, x)])
                system.run(['tar', 'xpf', tar, '-C', loop0])
                system.run(['rm', '-f', tar])
            else:
                out('rm -rf %s/%s' % (loop0, x))
                system.run(['rm', '-rf', '%s/%s' % (loop0, x)])


def nvidia_built(system, module, root=''):
    """moduleのnvidiaのモジュール(Ubuntuはnvidia.ko.zst、Debianはnvidia-current-open.ko.xz)。"""
    return [n for n in system.listdir('%s/lib/modules/%s/updates/dkms' % (root, module))
            if n.startswith('nvidia.ko') or n.startswith('nvidia-current')]


def nvidia_base_files(env, gb, module, root, out):
    """Debianで純正nvidiaを使う時の、土台(root)の側: rescueの大きさはnouveauで描くのでnvidiaのモジュールとGSPを外し、
    それ以外はnouveauを止める(nvidia_module()の説明)。"""
    system = env.system
    if env.on_ubuntu or not env.conf('NVIDIA_LIST', ''):
        return
    if gb == env.rescue_gb and not env.conf('RESCUE_NVIDIA', ''):
        system.shell('rm -f %s/usr/lib/modules/%s/updates/dkms/nvidia* %s/usr/lib/firmware/nvidia/*/gsp_*'
                     % (root, module, root), cwd='/')
        system.run(['depmod', '-b', root, module])
    elif nvidia_built(system, module, root + '/usr'):
        system.makedirs(root + '/etc/modprobe.d')
        system.write_text(root + NOUVEAU_CONF, NOUVEAU_OFF)
    else:  # nvidiaが組み立てられなかった: nouveauを止めると何も描けない(2026-12-29)
        out('%s: no nvidia module, nouveau' % module)


def base_path(env, label):
    """RAMの土台(/opt/RAM-label-base.形)。"""
    return '/opt/RAM-%s-base.%s' % (label, env.conf('RAM_BASE_ONLY', '') or 'gz')


def base_fresh(env, module, label):
    """RAMの土台が、カーネルとBASE.u(最小構成の記録)より新しければTrue(作り直さない)。"""
    system = env.system
    path = base_path(env, label)
    if not system.exists(path):
        return False
    made = system.mtime(path) or 0
    return all((system.mtime(p) or 0) <= made for p in ('/boot/vmlinuz-' + module, '/opt/BASE.u'))


def update_base_image(env, log, gb, module, label, out, lap, later=None):
    """_update_base(): moduleのカーネルの、gbのRAMの土台(/opt/RAM-label-base.形)を、BASE.uの状態の今のルートから直に作り、
    起動項目を足す(項目1600。前はカーネルごとにモジュールを足し替えるため、モジュールを除いたルートをTEMPLATE-*-base.gzに
    取っておいた)。新しい土台があれば作り直さない。laterがあれば、RAM_BASE_MOREの形は作らずにlaterへ足す(-uは
    ?GB-rescue.imgの後で作る)。作れれば(あれば)True。"""
    from .save import tmp_debian
    from .update import base_files
    system = env.system
    brd = label != module  # 配布のカーネル(-kのカーネルはmoduleの名前が「版+?gb」)
    base = 'RAM-%s-base' % label
    only = env.conf('RAM_BASE_ONLY', '')

    def entry():
        if brd:  # 配布のカーネルを更新・削除しても、土台の中のモジュールと合うように
            copy = '/opt/RAM-%s-vmlinuz' % module
            if not system.exists(copy):
                system.run(['cp', '/boot/vmlinuz-' + module, copy])
        loader = ram_loader(env, log, module, out, label)
        if brd and not loader:
            return False
        ram_entry(env, module, loader, label, gb)
        return True
    if base_fresh(env, module, label):
        if only:
            base_only_clean(env, base, out)
        elif later is None:
            base_more(env, log, base, out, lap)
        else:
            _later(env, base, out, later)
        return entry()
    nvidia_module(env, log, module, out)
    zfs_module(env, log, module, out)
    system.run(['apt-get', 'clean'])
    strage = env.strage or env.mnt_debian
    loop0 = env.tmp + '/loop0'
    img0 = env.opt_dir(strage) + '/IMG0.img'
    system.makedirs(env.opt_dir(strage))
    system.run(['rm', '-f', img0])
    out('truncate -s %d %s' % (gb * 1000 * 1000 * 1000, img0))
    system.run(['truncate', '-s', str(gb * 1000 * 1000 * 1000), img0])
    system.run(['mkfs.ext4', '-q', img0])
    fs(env, log, 'umount', loop0)
    fs(env, log, 'mount', '-o', 'loop', img0, loop0)
    # モジュールはこのカーネルのものだけ。カーネルのヘッダ・dkmsが組み立てる元は要らない(モジュールはここまでに組み立てた)
    # ホームのgit(-uがcloneしたusilic)・.local(前のrescueで作ったusilic)・.cacheはRAMの土台に要らない(167MBあった)
    # TEMPLATE_EXCLUDE: var/lib/kdump・dkmsのbuild・古いログ(2026-12-02)
    others = ['usr/lib/modules/' + n for n in sorted(system.listdir('/lib/modules')) if n != module]
    skip = others + ['usr/src/linux-headers*', 'usr/src/nvidia-*', 'usr/src/zfs-*', 'home/*/git', 'home/*/.local', 'home/*/.cache']
    command = ('tar cf - ' + ' '.join("--exclude='%s'" % x for x in skip) + ' '
               + ' '.join("'%s'" % x for x in env.conf('TEMPLATE_EXCLUDE', '').split())
               + ' [e-h]* root srv usr var | tar xfp - --warning=no-timestamp -C ' + loop0)
    out(command)
    errors = env.tmp + '/tar.err'
    system.makedirs(env.tmp)
    system.shell(command + ' 2>' + errors, cwd='/')
    error_text = (system.read_text(errors) or '').strip()
    if error_text:
        out('-u: ' + error_text)
        log.add('-u: %s: %s' % (base, error_text))
        fs(env, log, 'umount', loop0)
        system.run(['rm', '-f', img0])
        return False
    nvidia_base_files(env, gb, module, loop0, out)
    trim_base(env, gb, loop0, out)
    skeleton = tmp_debian(env, out)
    system.shell('tar cf - * | tar xfp - -C ' + loop0, cwd=skeleton)
    base_files(env, loop0, out)
    system.write_text(loop0 + '/etc/hostname', '%dGB-base\n' % gb)
    hosts = system.read_text(loop0 + '/etc/hosts') or ''
    system.write_text(loop0 + '/etc/hosts', hosts.replace(env.debian, '%dGB-base' % gb, 1))
    out(system.output(['df', loop0]).rstrip('\n'))
    fs(env, log, 'umount', loop0)
    if only:  # .lz4だけ(2026-12-05)
        base_only(env, log, base, img0, out, lap, later)
    else:  # xz。カーネルのxzはCRC64を確かめられないので--check=crc32。名前は.gzのまま
        from .parts import install_if_missing
        install_if_missing(env, 'xz-utils', out)
        out('xz -T0 --check=crc32 -c %s > /opt/%s.gz' % (img0, base))
        system.shell('xz -T0 --check=crc32 -c %s > /opt/%s.gz' % (img0, base))
        lap(base + '.gz', out)
        if later is None:
            base_more(env, log, base, out, lap)
        else:
            _later(env, base, out, later)
    system.run(['rm', '-f', img0])
    out(system.output(['df', '/']).rstrip('\n'))
    return entry()


def strage_apart(env):
    """_strage_apart(): STRAGEがDEBIAN区画とは別の区画としてマウントされていればTrue。"""
    return bool(env.strage and env.strage != env.mnt_debian and env.system.run(['mountpoint', '-q', env.strage])[0] == 0)


def base_only(env, log, base, img0, out, lap, later=None):
    """_base_only(): img0をRAM_BASE_ONLYの形で/opt/base.形に(2026-12-05、直接のユーザー判断: BIOSのGRUBが大きなinitrdを
    読めない件は読み込み用のinitramfsで無くなったので、.lz4だけで。xzで縮めてから.lz4に直すのに時間がかかっていた)。
    -uで?GB-rescue.imgをこれから作る時(later)は、STRAGEに置いてimgの後で/optへ(base_only_move())。"""
    from .parts import install_if_missing
    system = env.system
    only = env.conf('RAM_BASE_ONLY', '')
    if only not in BASE_MORE_CMD:
        log.add('-u: RAM_BASE_ONLY: %s: unknown.' % only)
        return
    package, cmd = BASE_MORE_CMD[only]
    install_if_missing(env, package, out)
    dst = '/opt'
    if later is not None and strage_apart(env):
        dst = env.opt_dir(env.strage)
        later.append(base)
    path = '%s/%s.%s' % (dst, base, only)
    system.run(['rm', '-f', '/opt/%s.%s' % (base, only), path])
    out('%s %s > %s' % (cmd, img0, path))
    if system.shell('%s %s > %s' % (cmd, img0, path))[0] != 0 or not system.exists(path):
        log.add('-u: %s: failed.' % path)
        system.run(['rm', '-f', path])
        return
    lap(base + '.' + only, out)
    base_only_clean(env, base, out)


def base_only_clean(env, base, out):
    """_base_only_clean(): RAM_BASE_ONLYの時、/optとSTRAGEのbaseの他の形(前に作った.gz・.lz4等)を消す。"""
    system = env.system
    only = env.conf('RAM_BASE_ONLY', '')
    dirs = ['/opt']
    if env.strage and env.opt_dir(env.strage) != '/opt':
        dirs.append(env.opt_dir(env.strage))
    for c in ('gz',) + tuple(BASE_MORE_CMD):
        if c == only:
            continue
        paths = ['%s/%s.%s' % (d, base, c) for d in dirs]
        if any(system.exists(p) for p in paths):
            out('rm -f %s (RAM_BASE_ONLY=%s)' % (' '.join(paths), only))
            system.run(['rm', '-f'] + paths)


def base_only_move(env, log, later, out):
    """_base_only_move(): -u: ?GB-rescue.imgの後で、STRAGEで作った土台(base_only())を/optへ。"""
    system = env.system
    only = env.conf('RAM_BASE_ONLY', '')
    if not env.strage:
        return
    sopt = env.opt_dir(env.strage)
    if sopt == '/opt':
        return
    for base in later:
        path = '%s/%s.%s' % (sopt, base, only)
        if not system.exists(path):
            continue
        need_kb = _du_kb(system, path)
        free_kb = free_kb_of(system, '/opt')
        if free_kb < need_kb + 50000:  # RAMDISK_MARGIN_KB
            log.add('-u: %s: not moved to /opt (%dKB free < %dKB).' % (path, free_kb, need_kb))
            continue
        out('mv %s /opt' % path)
        system.run(['mv', path, '/opt/%s.%s' % (base, only)])


def _later(env, base, out, later):
    """-u: RAM_BASE_MOREの形は?GB-rescue.imgの後で。これからimgを作るなら前の分も消して空ける(2026-12-02)。"""
    later.append(base)
    system = env.system
    if not system.exists('/opt/%dGB-rescue.img' % env.rescue_gb) or getattr(env, 'base_purged', False):
        for c in BASE_MORE_CMD:
            path = '/opt/%s.%s' % (base, c)
            if system.exists(path) and system.exists('/opt/%s.gz' % base):  # .gzを消して置いたものは消さない
                out('rm -f %s (after %dGB-rescue.img)' % (path, env.rescue_gb))
                system.run(['rm', '-f', path])


def _du_kb(system, path):
    return int((system.output(['du', '-k', path]).split() or ['0'])[0])


def free_kb_of(system, path):
    """df -kの空き(KB)。"""
    lines = system.output(['df', '-k', path]).splitlines()
    return int(lines[1].split()[3]) if len(lines) > 1 and len(lines[1].split()) > 3 else 0


# RAM_BASE_MOREの形と、展開するコマンド(lz4はカーネルが読める古い形の-l)
BASE_MORE_CMD = {'bz2': ('bzip2', 'bzip2 -9 -c'), 'zst': ('zstd', 'zstd -T0 -19 -q -c'), 'lz4': ('lz4', 'lz4 -9 -l -q -c')}


def base_more(env, log, base, out, lap, replace=False):
    """_base_more(): /opt/base.gz(RAMの土台、xz)と同じ中身を、RAM_BASE_MOREの形でも(無いか.gzより古ければ)。GRUBの項目でe
    を押し、initrdの行の.gzを書き換えて選ぶ(2026-11-30、遅い古い機械ではxzの展開が重い)。/optの空きが.gzの2倍より少なければ、最初の形をSTRAGEで作ってから.gzを消し、その形だけを/optに置く(2026-12-02、
    Ubuntuの14Gの区画で、.gzと.lz4を並べられなかった)。replaceなら並べる空きを見ずに置き換える(-uの後でまとめて作る時)。"""
    from .parts import install_if_missing
    system = env.system
    gz = '/opt/%s.gz' % base
    more = env.conf('RAM_BASE_MORE', '').split()
    for c in BASE_MORE_CMD:  # RAM_BASE_MOREに無い形は消す(2026-12-01)
        if c not in more and system.exists('/opt/%s.%s' % (base, c)):
            out('rm -f /opt/%s.%s (not in RAM_BASE_MORE)' % (base, c))
            system.run(['rm', '-f', '/opt/%s.%s' % (base, c)])
    for c in more:
        path = '/opt/%s.%s' % (base, c)
        if system.exists(path) and (system.mtime(path) or 0) >= (system.mtime(gz) or 0):
            continue
        if not system.exists(gz):  # 前の形で置き換えた
            continue
        system.run(['rm', '-f', path])
        if c not in BASE_MORE_CMD:
            log.add('-u: RAM_BASE_MORE: %s: unknown.' % c)
            continue
        package, cmd = BASE_MORE_CMD[c]
        install_if_missing(env, package, out)
        gz_kb = _du_kb(system, gz)
        need_kb = gz_kb * 2
        free_kb = free_kb_of(system, '/opt')
        if replace or free_kb < need_kb:
            replace = False
            if not env.strage or env.strage == env.mnt_debian or system.run(['mountpoint', '-q', env.strage])[0] != 0:
                log.add('-u: %s: not created (%dKB free < %dKB).' % (path, free_kb, need_kb))
                continue
            sopt = env.opt_dir(env.strage)
            tmp = '%s/%s.%s' % (sopt, base, c)
            kept = system.exists(tmp) and (system.mtime(tmp) or 0) >= (system.mtime(gz) or 0)  # 前に逃がしたもの
            out(('%s (replace .gz)' % tmp) if kept else ('xz -dc %s | %s > %s (replace .gz)' % (gz, cmd, tmp)))
            if not kept and (system.shell('xz -dc %s | %s > %s' % (gz, cmd, tmp))[0] != 0 or not system.exists(tmp)):
                log.add('-u: %s: failed.' % path)
                system.run(['rm', '-f', tmp])
                continue
            new_kb = _du_kb(system, tmp)
            if free_kb + gz_kb < new_kb + 50000:  # RAMDISK_MARGIN_KB
                log.add('-u: %s: not created (%dKB free + .gz %dKB < %dKB).' % (path, free_kb, gz_kb, new_kb))
                system.run(['rm', '-f', tmp])
                continue
            # .gzは消さずにSTRAGEへ(2026-12-03、BIOS(GRUB 2.12以降)の機械では大きな.lz4を読めないことがある。入れ替えて「(xz)」で)。
            # もう/optに無い土台の、前に逃がした.gzは消す
            names = system.listdir('/opt')
            for name in system.listdir(sopt):
                m = re.match(r'^(RAM-.*-base)\.gz$', name)
                if m and m.group(1) != base and not any(n.startswith(m.group(1) + '.') for n in names):
                    out('rm -f %s/%s (old)' % (sopt, name))
                    system.run(['rm', '-f', '%s/%s' % (sopt, name)])
            out('mv %s %s; mv %s /opt' % (gz, sopt, tmp))
            if system.run(['mv', gz, '%s/%s.gz' % (sopt, base)])[0] != 0:
                system.run(['rm', '-f', '%s/%s.gz' % (sopt, base), gz])
            system.run(['mv', tmp, path])
            log.add("-u: %s -> %s, %s (no room for both). For 'RAM-*-base (xz)': mv %s %s; mv %s/%s.gz /opt"
                    % (gz, sopt, path, path, sopt, sopt, base))
            lap(base + '.' + c, out)
            continue
        out('xz -dc %s | %s > %s' % (gz, cmd, path))
        if system.shell('xz -dc %s | %s > %s' % (gz, cmd, path))[0] != 0 or not system.exists(path):
            log.add('-u: %s: failed.' % path)
            system.run(['rm', '-f', path])
            continue
        lap(base + '.' + c, out)
