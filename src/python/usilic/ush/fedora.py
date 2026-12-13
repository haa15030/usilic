"""Fedoraの-u(項目1591): RAMDISKで起動する土台を作る。Arch(arch.py)と同じ考えで、配布のカーネルのまま。

- 土台(/opt/RAM-版+?gb-base.gz、中身はxz): BASE.uへ戻した今のルートを?GBのext4に写したもの(arch.base_image)。
- 読み込み用のinitramfs(/opt/RAM-版+?gb-loader.img): dracutで。Ubuntuと同じモジュール98u-base(u-base.shで土台を/dev/ram0へ
  展開)に、brd(モジュール)をu_gb=の大きさで読み込むu-brd.shを足す。
- カーネル(/opt/RAM-版-vmlinuz): dnfが古い版を外しても、土台の中のモジュールと合うように写す。
- GRUBの項目(40_custom): 「RAM-版+?gb-base」と「NONE-KERNEL」。版ごとの項目(/boot/loader/entries、BLS)は別に残る。
  NONE-KERNELは/boot/vmlinuz・/boot/initramfs.img(最新の版へのリンク。カーネルの更新のたびにkernel-installのhookが張り直す)。
- SELinux: 土台・イメージにはtarで写すのでラベルが付かない。有効のままでは起動できないので、RAMDISKの起動オプションに
  selinux=0(SSDは有効のまま)。
"""
import re

from .arch import RAM_CMDLINE, base_image, custom_entries, rescue_image
from .kernel import DRACUT_U_BASE, DRACUT_U_BASE_OMIT, U_BASE_DIR, Lap
from .packages import output_u, purge_to
from .rescue import display_manager, restore_ssd

# ?GB-rescueに足すもの(DebianのRESCUE_LIST「gparted gdisk」・RESCUE_LIST_NOREC「emacs-nox」のFedoraの名前)。弱い依存は
# 入れない(入れるとevolution・bluez・フォント等まで469個、3.2GBになり、4GBのRAMDISKがほぼ埋まった)
# gpartedはPolicyKit-authentication-agentを要し、無いとdnfがgnome-shell(とgdm)を選んだ(setup-debian.shがxfce-polkitを入れる)
RESCUE_FEDORA = ['gparted', 'gdisk', 'emacs-nw']

U_BRD = """#!/bin/sh
# U.sh -u が作る（Fedora、RAM-*-loader.img の中の /usr/bin/u-brd.sh）。brd（/dev/ram0）を u_gb= GB で読み込む
gb=`sed -n 's/.*u_gb=\\([0-9]*\\).*/\\1/p' /proc/cmdline`
[ -n "$gb" ] || exit 0
modprobe brd rd_nr=1 rd_size=$((gb * 1000000))
udevadm settle --timeout=10
exit 0
"""

KERNEL_INSTALL = """#!/bin/sh
# U.sh -u が作る（Fedora、/etc/kernel/install.d/99-U.install）。GRUB の NONE-KERNEL が使う /boot/vmlinuz・/boot/initramfs.img を、
# 一番新しい版へのリンクに（dnf でカーネルが入る・外れるたびに kernel-install が動かす）
cd /boot || exit 0
for v in `ls vmlinuz-*.x86_64 2>/dev/null | grep -v rescue | sed 's/^vmlinuz-//' | sort -rV`; do
    if [ -f initramfs-$v.img ]; then
        ln -sfn vmlinuz-$v vmlinuz
        ln -sfn initramfs-$v.img initramfs.img
        break
    fi
done
exit 0
"""
KERNEL_INSTALL_PATH = '/etc/kernel/install.d/99-U.install'


def _version_key(version):
    return [int(w) if w.isdigit() else 0 for w in re.split(r'[.-]', version)]


def kernel_version(system):
    """入っている配布のカーネルの一番新しい版(/usr/lib/modules/版/vmlinuz)。dnf upgradeの後は動いているものと違うことがある。"""
    found = [n for n in system.listdir('/usr/lib/modules') or [] if system.exists('/usr/lib/modules/%s/vmlinuz' % n)]
    return max(found, key=_version_key) if found else ''


def loader(env, log, version, img, out):
    """dracutで読み込み用のinitramfs(img)を作る。作れればTrue。"""
    from .update import data
    system = env.system
    system.makedirs(U_BASE_DIR)
    system.write_text(U_BASE_DIR + '/u-base.sh', data('u-base.sh'), 0o755)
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
    argv = ['dracut', '--force', '--no-hostonly', '--no-hostonly-cmdline', '--add', 'u-base', '--add-drivers', 'brd',
            '--omit', DRACUT_U_BASE_OMIT, img, version]
    out(' '.join(argv))
    if system.stream(argv, out) != 0 or not system.exists(img):
        system.run(['rm', '-f', img])
        log.add('-u: %s: not made.' % img)
        return False
    return True


def grub_entries(env, version, gb, base, out):
    """NONE-KERNELのリンクとhook、40_customの項目、GRUB_DEFAULT=savedにしてgrub2-mkconfig。"""
    system = env.system
    system.makedirs('/etc/kernel/install.d')
    system.write_text(KERNEL_INSTALL_PATH, KERNEL_INSTALL, 0o755)
    system.run([KERNEL_INSTALL_PATH])
    custom_entries(env, version, gb, base, kernel='vmlinuz', initrd='initramfs.img', options='ro',
                   ram_options=RAM_CMDLINE + ' selinux=0')
    out('grub2-mkconfig -o /boot/grub2/grub.cfg')
    system.stream(['grub2-mkconfig', '-o', '/boot/grub2/grub.cfg'], out)
    system.run(['grub2-editenv', '-', 'unset', 'menu_auto_hide'])  # 1つのOSだけだとメニューを隠す設定(Workstation)


def usb_command(version, disk, entry, uuid_from, uuid_to):
    """-m(項目1592): USB(/mnt/usb)へchrootして動かすもの。版ごとの起動項目(BLS)のUUIDをUSBのものに、どの機械でも起動できる
    initramfs(NONE-KERNEL用、ふだんのものは作った機械の分だけ)、BIOSとUEFIのGRUB、SELinuxのラベル(RAMDISKはselinux=0で、
    写した・作ったファイルに付かない。付けないとUSBのNONE-KERNELで起動できない)。
    device.mapはSSDのディスクを指すので消す。EFIのgrub2-installは--forceが要る(Secure Bootに対応しないため。DEBIANのUSBと同じ)。"""
    return (
        'set -e\n'
        'rpm -q grub2-efi-x64-modules grub2-pc-modules || dnf install -y grub2-efi-x64-modules grub2-pc-modules\n'
        'rm -f /boot/grub2/device.map\n'
        'for f in /boot/loader/entries/*.conf /etc/kernel/cmdline; do\n'
        '    if [ -f "$f" ]; then sed -i "s/{f}/{t}/g" "$f"; fi\n'
        'done\n'
        'dracut --force --no-hostonly --no-hostonly-cmdline /boot/initramfs-{v}.img {v}\n'
        '{h}\n'
        'grub2-install --target=i386-pc {d}\n'
        'grub2-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram --force\n'
        'GRUB_DISABLE_OS_PROBER=true grub2-mkconfig -o /boot/grub2/grub.cfg\n'
        "grub2-editenv /boot/grub2/grubenv set 'saved_entry={e}'\n"
        'if [ -f /etc/selinux/targeted/contexts/files/file_contexts ]; then\n'
        '    echo "setfiles (SELinux labels) ..."\n'
        '    setfiles -F -e /proc -e /sys -e /dev -e /run -e /tmp -e /boot/efi '
        '/etc/selinux/targeted/contexts/files/file_contexts /\n'
        'fi\n').format(v=version, d=disk, e=entry, f=uuid_from, t=uuid_to, h=KERNEL_INSTALL_PATH)


def upgrade_commands(system):
    """-uの、土台を作る前: 最新にして、読み込み用のinitramfs等が使うものを入れる。"""
    return [['dnf', 'upgrade', '-y', '--refresh'], ['dnf', 'install', '-y', 'xz', 'lz4', 'hostname']]


def update_base_rpm(env, log, option, ask, out):
    """Fedora・openSUSE(項目1597、違う所はsuse.py)の-u: SSD(NONE-KERNEL)の上で、BASE.uの状態の土台・読み込み用のinitramfs・GRUBの項目を作り、SSDは元へ戻す。"""
    from .packages import ZYPPER_OK
    if env.on_suse:
        from . import suse as own
        rescue, caches = own.RESCUE_SUSE, ['var/cache/zypp/*']
    else:
        from . import fedora as own
        rescue, caches = RESCUE_FEDORA, ['var/cache/libdnf5/*']
    system = env.system
    if not env.on_none:
        log.add('%s: Not on a NONE-KERNEL.' % option)
        return False
    if not system.exists('/opt/BASE.u'):
        log.add("%s: /opt/BASE.u: not exist ('. U -o BASE.u' first, right after the installation)." % option)
        return False
    from .desktop import has_desktop, text_screen
    from .save import rescue_exclude
    had_desktop, dm = has_desktop(env), display_manager(system)
    graphical = text_screen(env, log, option, out)
    if graphical is None:
        return False
    gb = env.rescue_gb
    lap = Lap(env)
    lap.begin(option)
    output_u(env, log, ['current.u'], out)  # 終わったら戻す(今のデスクトップ等)
    purge_to(env, log, 'BASE.u', out)
    for command in own.upgrade_commands(system):
        out(' '.join(command))
        if system.stream(command, out) not in (ZYPPER_OK if env.on_suse else (0,)):
            log.add('%s: %s: failed.' % (option, ' '.join(command)))
            return False
    system.run(['zypper', 'clean'] if env.on_suse else ['dnf', 'clean', 'packages'])
    version = kernel_version(system)
    if not version:
        log.add('%s: /usr/lib/modules/*/vmlinuz: not found.' % option)
        return False
    base = 'RAM-%s+%dgb-base' % (version, gb)
    for name in system.listdir('/opt') or []:  # 前の版のもの
        if name.startswith('RAM-') and not name.startswith(('RAM-%s+' % version, 'RAM-%s-' % version)):
            out('rm -f /opt/' + name)
            system.run(['rm', '-f', '/opt/' + name])
    system.run(['cp', '/usr/lib/modules/%s/vmlinuz' % version, '/opt/RAM-%s-vmlinuz' % version])
    old = ['usr/lib/modules/' + n for n in system.listdir('/usr/lib/modules') or [] if n != version]
    ok = base_image(env, log, gb, base, out, old + caches + list(rescue_exclude(env)))
    lap(base + '.gz', out)
    if ok:
        ok = loader(env, log, version, '/opt/RAM-%s+%dgb-loader.img' % (version, gb), out)
    if ok:
        own.grub_entries(env, version, gb, base, out)
        out("grub2-set-default '%s'" % base)
        system.run(['grub2-set-default', base])
        ok = rescue_image(env, log, option, gb, out, rescue)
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
