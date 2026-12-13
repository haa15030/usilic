"""openSUSEの-u・-mの、Fedora(fedora.py)と違う所(項目1597)。土台・読み込み用のinitramfs・rescueの作り方は同じ。

- NONE-KERNELは/boot/vmlinuz・/boot/initrd(カーネルのパッケージが最新の版へリンクを張り直すので、hookは要らない)。
  SELinuxは「security=selinux」で有効になるので、SSDの項目には付け、RAMDISKはselinux=0だけ。
- パッケージはzypper。
"""
from .arch import RAM_CMDLINE, custom_entries
from .packages import ZYPPER_INSTALL
from .prepare import suse_upgrade

# ?GB-rescueに足すもの(DebianのRESCUE_LIST「gparted gdisk」・RESCUE_LIST_NOREC「emacs-nox」のopenSUSEの名前)
RESCUE_SUSE = ['gparted', 'gptfdisk', 'emacs-nox']
NONE_OPTIONS = 'ro security=selinux'


def upgrade_commands(system):
    """-uの、土台を作る前: 最新にして、読み込み用のinitramfs等が使うものを入れる。"""
    return [suse_upgrade(system), ZYPPER_INSTALL + ['xz', 'lz4', 'hostname']]


def grub_entries(env, version, gb, base, out):
    """40_customの項目、GRUB_DEFAULT=savedにしてgrub2-mkconfig。"""
    custom_entries(env, version, gb, base, kernel='vmlinuz', initrd='initrd', options=NONE_OPTIONS,
                   ram_options=RAM_CMDLINE + ' selinux=0')
    out('grub2-mkconfig -o /boot/grub2/grub.cfg')
    env.system.stream(['grub2-mkconfig', '-o', '/boot/grub2/grub.cfg'], out)


def usb_command(version, disk, entry):
    """-m: USB(/mnt/usb)へchrootして動かすもの。fedora.usb_commandと同じ考えで、BLSの項目の書き換えが無い。
    grub_installdevice(GRUBを入れ直す時の先)は作った機械のディスクを指すので消す。
    /etc/default/grubがGRUB_DISABLE_OS_PROBER=falseなので、環境変数では止まらず、作った機械のSSDの項目がUSBに入った。"""
    return (
        'set -e\n'
        'rpm -q grub2-x86_64-efi grub2-i386-pc || {i} grub2-x86_64-efi grub2-i386-pc\n'
        'rm -f /boot/grub2/device.map /etc/default/grub_installdevice\n'
        'dracut --force --no-hostonly --no-hostonly-cmdline /boot/initrd-{v} {v}\n'
        'grub2-install --target=i386-pc {d}\n'
        'grub2-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram --force\n'
        'sed -i "s/^GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=true/" /etc/default/grub\n'
        'grub2-mkconfig -o /boot/grub2/grub.cfg\n'
        "grub2-editenv /boot/grub2/grubenv set 'saved_entry={e}'\n"
        'if [ -f /etc/selinux/targeted/contexts/files/file_contexts ]; then\n'
        '    echo "setfiles (SELinux labels) ..."\n'
        '    setfiles -F -e /proc -e /sys -e /dev -e /run -e /tmp -e /boot/efi '
        '/etc/selinux/targeted/contexts/files/file_contexts /\n'
        'fi\n').format(v=version, d=disk, e=entry, i=' '.join(ZYPPER_INSTALL))
