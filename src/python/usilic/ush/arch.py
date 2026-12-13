"""Archの-u(項目1581): RAMDISKで起動する土台を作る。Debianと違い、カーネルは組み立てない。

Debianは?GB(CONFIG_BLK_DEV_RAM_SIZE)を決めたカーネル(linux-image-*+4gb)を組み立てるが、Archの配布のカーネルは
brdがモジュール(rd_sizeを渡せる)なので、そのまま使う:
- 土台(/opt/RAM-版+?gb-base.gz、中身はxz): BASE.uへ戻した今のルートを?GBのext4に写したもの(モジュールも)。
- 読み込み用のinitramfs(/opt/RAM-版+?gb-loader.img): mkinitcpioで、hook u-base(brdを?GBで読み込み、Debianと同じ
  u-base.shで土台を/dev/ram0へ展開)。root=/dev/ram0はその後でいつもどおりマウントされる。
- カーネル(/opt/RAM-版-vmlinuz): pacman -Syuで/boot/vmlinuz-linuxが新しくなっても、土台の中のモジュールと合うように写す。
- GRUBの項目(40_custom): 「RAM-版+?gb-base」(u_gb=・u_root=・u_base=)と「NONE-KERNEL」。grub-mkconfig。
RAMDISKで起動すると、土台の中のrc.local(rc-local.service)がush.py -rを動かす(Debianと同じ)。
"""
import re

from .fs import fs
from .packages import output_u, pacman_clean, purge_to
from .rescue import clean, display_manager, install_command, restore_ssd, setup_environment

U_BASE_DIR = '/etc/u-base'

# mkinitcpioのhook(/etc/initcpio/install/u-baseとhooks/u-base。U_BASE_DIRのmkinitcpio.confからだけ使う)
INSTALL_HOOK = '''#!/bin/bash
# U.sh -u が作る（Arch、/etc/initcpio/install/u-base）。RAM-*-loader.img にだけ入れる
build() {
    add_module brd
    add_module ext4
    add_binary xz
    add_binary lz4
    add_file /etc/u-base/u-base.sh /usr/bin/u-base.sh 755
    add_runscript
}
help() {
    echo "u-base: extract the RAM base (u_base=) to /dev/ram0 (brd, u_gb= GB)"
}
'''

RUN_HOOK = '''#!/usr/bin/ash
# U.sh -u が作る（Arch、/etc/initcpio/hooks/u-base）。root=/dev/ram0 をマウントする前に、brd を u_gb= GB で読み込み、
# 土台を展開する（u-base.sh は Debian と同じもの）
run_hook() {
    gb=$(sed -n 's/.*u_gb=\\([0-9]*\\).*/\\1/p' /proc/cmdline)
    [ -n "$gb" ] || return 0
    modprobe brd rd_nr=1 rd_size=$((gb * 1000000))
    /usr/bin/u-base.sh
}
'''

LOADER_CONF = '''# U.sh -u が作る（Arch、RAM-*-loader.img 用。autodetect は入れない: どの機械でも）
# brd は MODULES に書かない（hook より先に既定の 16MB で読み込まれ、u_gb= の大きさにならず、土台を展開できなかった）
MODULES=(ext4)
BINARIES=()
FILES=()
HOOKS=(base udev modconf block keyboard filesystems u-base)
COMPRESSION="zstd"
'''

RC_LOCAL_SERVICE = '''[Unit]
Description=U.sh rc.local (RAMDISK)
ConditionFileIsExecutable=/etc/rc.local
After=network.target

[Service]
Type=forking
ExecStart=/etc/rc.local start
TimeoutSec=0
RemainAfterExit=yes
GuessMainPID=no

[Install]
WantedBy=multi-user.target
'''

# 土台に写さないもの(/からの相対)。pacmanのダウンロード・ログ・ホームの大きなもの
TAR_EXCLUDE = ['home/*/git', 'home/*/.cache', 'var/cache/pacman/pkg/*', 'var/log/journal/*', 'var/tmp/*']


# ?GB-rescueに足すもの(DebianのRESCUE_LIST「gparted gdisk」・RESCUE_LIST_NOREC「emacs-nox」のArchの名前)
RESCUE_ARCH = ['gparted', 'gptfdisk', 'emacs-nox']


def rescue_image(env, log, option, gb, out, packages):
    """?GB-rescue.img(Debianと同じsave_host、DEBIAN区画の/optへ): BASE.uの状態に、tools/setup-debian.shの環境
    (rescue.py、項目1593)とpackagesを足して保存し、
    U.optのNEXT?=をrescueに(RAMDISKで起動すると-rが土台の上に展開する)。できればTrue。"""
    from .save import save_host
    system = env.system
    rescue = '%dGB-rescue' % gb
    if not setup_environment(env, log, option, out):
        return False
    install = install_command(env) + packages
    out(' '.join(install))
    if system.stream(install, out) != 0:
        log.add('%s: %s: failed.' % (option, ' '.join(install)))
    clean(env)
    output_u(env, log, [rescue + '.u'], out)  # 何が入っているかの記録
    if not save_host(env, log, option, ['rescue'], out):
        return False
    lines = [l for l in (system.read_text('/opt/U.opt') or '').splitlines() if not l.startswith('NEXT%d=' % gb)]
    system.write_text('/opt/U.opt', ''.join(l + '\n' for l in lines + ['NEXT%d=%s' % (gb, rescue)]))
    return True


def kernel_version(system):
    """入っている配布のカーネル(pkgbaseがlinux)の版(/usr/lib/modules/版)。pacman -Syuの後は動いているものと違うことがある。"""
    found = []
    for name in system.listdir('/usr/lib/modules') or []:
        if (system.read_text('/usr/lib/modules/%s/pkgbase' % name) or '').strip() == 'linux' and \
                system.exists('/usr/lib/modules/%s/vmlinuz' % name):
            found.append(name)
    return sorted(found)[-1] if found else ''


def loader(env, log, version, img, out):
    """mkinitcpioで読み込み用のinitramfs(img)を作る。作れればTrue。"""
    from .update import data
    system = env.system
    system.makedirs(U_BASE_DIR)
    system.write_text(U_BASE_DIR + '/u-base.sh', data('u-base.sh'), 0o755)
    system.write_text(U_BASE_DIR + '/mkinitcpio.conf', LOADER_CONF)
    system.makedirs('/etc/initcpio/install')
    system.makedirs('/etc/initcpio/hooks')
    system.write_text('/etc/initcpio/install/u-base', INSTALL_HOOK, 0o644)
    system.write_text('/etc/initcpio/hooks/u-base', RUN_HOOK, 0o644)
    argv = ['mkinitcpio', '-c', U_BASE_DIR + '/mkinitcpio.conf', '-k', version, '-g', img]
    out(' '.join(argv))
    if system.stream(argv, out) != 0 or not system.exists(img):
        system.run(['rm', '-f', img])
        log.add('-u: %s: not made.' % img)
        return False
    return True


def base_image(env, log, gb, base, out, exclude=()):
    """今のルートを?GBのext4(/opt/IMG0.img)に写し、RAMDISKの設定を足して/opt/base.gz(xz)へ。できればTrue。"""
    from .save import OTHER_EXCLUDE, tmp_debian
    from .update import data
    system = env.system
    img0, loop0 = '/opt/IMG0.img', env.tmp + '/loop0'
    system.run(['rm', '-f', img0])
    out('truncate -s %d %s' % (gb * 1000 * 1000 * 1000, img0))
    system.run(['truncate', '-s', str(gb * 1000 * 1000 * 1000), img0])
    system.run(['mkfs.ext4', '-q', img0])
    fs(env, log, 'umount', loop0)
    fs(env, log, 'mount', '-o', 'loop', img0, loop0)
    # /bin・/lib・/sbin等はusrへのリンク(骨組みが作る)。/opt・/boot・/mnt・/proc等は写さない
    command = ('tar cf - ' + ' '.join("--exclude='%s'" % x for x in TAR_EXCLUDE + list(OTHER_EXCLUDE) + list(exclude)) +
               ' etc home root srv usr var | tar xfp - -C ' + loop0)
    out(command)
    errors = env.tmp + '/tar.err'
    system.makedirs(env.tmp)
    system.shell(command + ' 2>' + errors, cwd='/')
    error_text = (system.read_text(errors) or '').strip()
    if error_text:  # 動いているもの(ソケット等)の警告は止めない
        out(error_text)
    from .kernel import trim_base
    trim_base(env, gb, loop0, out)  # rescueに要らないもの(gcc・nvidiaのfirmware・説明書等、Debianと同じ。項目1593)
    skeleton = tmp_debian(env, out)  # dev・proc・run・tmp・mnt/arch・/bin等のリンク・etc/fstab(/dev/ram)
    system.shell('tar cf - * | tar xfp - -C ' + loop0, cwd=skeleton)
    system.write_text(loop0 + '/etc/rc.local', data('rc.local').replace('@MNT_DEBIAN@', env.mnt_debian), 0o755)
    system.write_text(loop0 + '/etc/systemd/system/rc-local.service', RC_LOCAL_SERVICE)
    system.makedirs(loop0 + '/etc/systemd/system/multi-user.target.wants')
    system.run(['ln', '-sf', '../rc-local.service', loop0 + '/etc/systemd/system/multi-user.target.wants/rc-local.service'])
    system.makedirs(loop0 + '/etc/systemd/journald.conf.d')
    system.write_text(loop0 + '/etc/systemd/journald.conf.d/U-ram.conf', '[Journal]\nStorage=volatile\n')
    system.write_text(loop0 + '/etc/hostname', '%dGB-base\n' % gb)
    system.run(['rm', '-f', loop0 + '/opt/BASE.u'])  # rc.localの-rは、/opt/BASE.uがあると(SSDとみて)何もしない
    out(system.output(['df', '-h', loop0]).rstrip('\n'))
    fs(env, log, 'umount', loop0)
    out('xz -T0 --check=crc32 -c %s > /opt/%s.gz' % (img0, base))
    code = system.shell('xz -T0 --check=crc32 -c %s > /opt/%s.gz' % (img0, base))[0]
    system.run(['rm', '-f', img0])
    if code != 0:
        system.run(['rm', '-f', '/opt/%s.gz' % base])
        log.add('-u: /opt/%s.gz: not made.' % base)
        return False
    return True


# RAMの土台の起動オプション({u}はDEBIAN区画のUUID、{g}は?GB、{b}は土台の名前)
RAM_CMDLINE = 'root=/dev/ram0 ro u_gb={g} u_root={u} u_base=/opt/{b}'


def custom_entries(env, version, gb, base, kernel='vmlinuz-linux', initrd='initramfs-linux.img', options='rw',
                   ram_options=RAM_CMDLINE):
    """40_customにRAMの土台とNONE-KERNEL(/bootのkernel・initrd)の項目を(前の同じ名前の項目は除いて)。GRUB_DEFAULT=savedに。"""
    from .kernel import INITRD_CHECK, remove_entries
    system = env.system
    uuid = env.debian_root_uuid
    custom = system.read_text('/etc/grub.d/40_custom') or '#!/bin/sh\nexec tail -n +3 $0\n'
    head = "menuentry '{n}' {{\n\tinsmod part_gpt\n\tinsmod part_msdos\n\tinsmod ext2\n" \
           "\tsearch --no-floppy --fs-uuid --set=root {u}\n"
    ram = (head + "\techo\t'Loading {b} from {u} ...'\n"
           "\tlinux\t/opt/RAM-{v}-vmlinuz " + ram_options + "\n"
           "\tinitrd\t/opt/RAM-{v}+{g}gb-loader.img\n" + INITRD_CHECK + "\tsavedefault\n}}\n").format(
        n=base, u=uuid, v=version, g=gb, b=base)
    # archinstallはEFIの区画を/bootへ(カーネルはその直下)。前はルートの区画の/boot/vmlinuz-linuxを読もうとして、
    # NONE-KERNELで起動できなかった(項目1582)。/bootが別の区画なら、その区画のUUIDと直下のパスで
    if system.run(['mountpoint', '-q', '/boot'])[0] == 0:
        boot_uuid, prefix = system.output(['findmnt', '-no', 'UUID', '/boot']).strip(), ''
    else:
        boot_uuid, prefix = uuid, '/boot'
    none = ("menuentry 'NONE-KERNEL' {{\n\tinsmod part_gpt\n\tinsmod part_msdos\n\tinsmod ext2\n\tinsmod fat\n"
            "\tsearch --no-floppy --fs-uuid --set=root {b}\n"
            "\tlinux\t{p}/{k} root=UUID={u} {o}\n"
            "\tinitrd\t{p}/{i}\n\tsavedefault\n}}\n").format(
        u=uuid, b=boot_uuid, p=prefix, k=kernel, i=initrd, o=options)
    titles = [base, 'NONE-KERNEL'] + [t for t in re.findall(r"^menuentry '(RAM-[^']*-base)'", custom, re.M)]
    custom = remove_entries(custom, titles)
    if not custom.endswith('\n'):
        custom += '\n'
    system.write_text('/etc/grub.d/40_custom', custom + none + ram, 0o755)
    grub = system.read_text('/etc/default/grub') or ''
    if grub and not ('GRUB_DEFAULT=saved' in grub.splitlines() and 'GRUB_SAVEDEFAULT=true' in grub.splitlines()):
        if not system.exists('/opt/grub.ORG'):
            system.run(['cp', '/etc/default/grub', '/opt/grub.ORG'])
        grub = re.sub(r'^GRUB_DEFAULT=.*$', 'GRUB_DEFAULT=saved', grub, flags=re.M)
        grub = re.sub(r'^#?GRUB_SAVEDEFAULT=.*$', 'GRUB_SAVEDEFAULT=true', grub, flags=re.M)
        if 'GRUB_SAVEDEFAULT=true' not in grub:
            grub += 'GRUB_SAVEDEFAULT=true\n'
        system.write_text('/etc/default/grub', grub)


def grub_entries(env, version, gb, base, out):
    """Arch: 40_customの項目を書いて、grub-mkconfig。"""
    custom_entries(env, version, gb, base)
    out('grub-mkconfig -o /boot/grub/grub.cfg')
    env.system.stream(['grub-mkconfig', '-o', '/boot/grub/grub.cfg'], out)


def update_base_arch(env, log, option, ask, out):
    """Archの-u: SSD(NONE-KERNEL)の上で、BASE.uの状態の土台・読み込み用のinitramfs・GRUBの項目を作り、SSDは元へ戻す。"""
    from .kernel import Lap
    system = env.system
    if not env.on_none:
        log.add('%s: Not on a NONE-KERNEL.' % option)
        return False
    if not system.exists('/opt/BASE.u'):
        log.add("%s: /opt/BASE.u: not exist ('. U -o BASE.u' first, right after the installation)." % option)
        return False
    from .desktop import has_desktop, text_screen
    had_desktop, dm = has_desktop(env), display_manager(system)
    graphical = text_screen(env, log, option, out)
    if graphical is None:
        return False
    gb = env.rescue_gb
    lap = Lap(env)
    lap.begin(option)
    output_u(env, log, ['current.u'], out)  # 終わったら戻す(今のデスクトップ等)
    purge_to(env, log, 'BASE.u', out)
    # 土台の中で要るもの(-rのpython、hostname(inetutils、-u・-r等が使う))と、読み込み用のinitramfsに入れるもの(xz・lz4)。最新にしてから
    out('pacman -Syu --needed --noconfirm python xz lz4 grub inetutils')
    if system.stream(['pacman', '-Syu', '--needed', '--noconfirm', 'python', 'xz', 'lz4', 'grub', 'inetutils'], out) != 0:
        log.add('%s: pacman -Syu: failed.' % option)
        return False
    pacman_clean(system)
    version = kernel_version(system)
    if not version:
        log.add('%s: /usr/lib/modules/*/pkgbase (linux): not found.' % option)
        return False
    base = 'RAM-%s+%dgb-base' % (version, gb)
    for name in system.listdir('/opt') or []:  # 前の版のもの
        if name.startswith('RAM-') and not name.startswith(('RAM-%s+' % version, 'RAM-%s-' % version)):
            out('rm -f /opt/' + name)
            system.run(['rm', '-f', '/opt/' + name])
    system.run(['cp', '/usr/lib/modules/%s/vmlinuz' % version, '/opt/RAM-%s-vmlinuz' % version])
    ok = base_image(env, log, gb, base, out)
    lap(base + '.gz', out)
    if ok:
        ok = loader(env, log, version, '/opt/RAM-%s+%dgb-loader.img' % (version, gb), out)
    if ok:
        grub_entries(env, version, gb, base, out)
        out("grub-set-default '%s'" % base)
        system.run(['grub-set-default', base])
        ok = rescue_image(env, log, option, gb, out, RESCUE_ARCH)
        lap('%dGB-rescue.img' % gb, out)
    restore_ssd(env, log, had_desktop, dm, out)
    lap('done', out)
    if graphical or (ok and not had_desktop):
        out('systemctl isolate graphical.target')
        system.run(['systemctl', 'isolate', 'graphical.target'])
    out(system.output(['ls', '-l', '/opt']).rstrip('\n'))
    if ok:
        out("To boot %s, type 'reboot'." % base)
    return ok
