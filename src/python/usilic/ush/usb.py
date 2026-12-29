"""-m(make_usb): DEBIAN区画をUSB(/dev/sd?)へ写して、BIOSとUEFIの両方で起動できるrescue-USBを作る。

U.shと同じ手順: EFI(100MiB)・BIOS boot(1MiB)・ルート(ROOT_GB、DEBIAN区画より小さくしない)・STRAGE(残り、512MiBに満たな
ければ作らない)。ルートは区画ごとddで写す。先頭の4MiB(ext4のスーパーブロック=UUID)は最後に書き、すぐUUIDを変える
(途中で止まっても、USB側に同じUUIDのext4が無いので、SSDのGRUBがUSBの書きかけを選ばない)。
"""
import re

from .fs import cwd_in, fs, is_mounted
from .kernel import correct_uuid
from .options import change_root, entry_titles, ram_title
from .parts import install_if_missing


def _size(system, device):
    text = system.output(['blockdev', '--getsize64', device]).strip()
    return int(text) if text.isdigit() else 0


def usb_interfaces(env, path, out):
    """_usb_interfaces(): USBのroot(NONE-KERNEL)のifupdownを、どの機械でもen*の有線LANをDHCPに(2026-12-02、別の機械で
    eno1にアドレスが無かった)。NetworkManagerに任せている(#allow-hotplug)時はそのまま。"""
    system = env.system
    text = system.read_text(path)
    if env.on_ubuntu or not text or not re.search(r'^(allow-hotplug|auto)\s+[^l\s]', text, re.M):
        return
    out('%s: allow-hotplug /en*=en, iface en inet dhcp' % path)
    lines, skip = [], False
    for line in text.splitlines():
        f = line.split()
        if f and f[0] in ('allow-hotplug', 'auto') and len(f) > 1 and f[1] != 'lo':
            continue
        if f and f[0] == 'iface' and len(f) > 1 and f[1] != 'lo':
            skip = True
            continue
        if line[:1] and not line[:1].isspace():
            skip = False
        if skip:
            continue
        lines.append(line)
    lines += ['', '# U.sh -m: どの機械でも、名前が en で始まる有線 LAN を DHCP で', 'allow-hotplug /en*=en', 'iface en inet dhcp']
    system.write_text(path, '\n'.join(lines) + '\n')


def unmount_disk(env, log, disk):
    """_unmount_part(): diskの区画でマウントしているものを外す。"""
    for dev, point, _, _ in env.system.mounts():
        if dev.startswith(disk):
            fs(env, log, 'umount', point)


def dd_root(env, log, option, root, root_part, out):
    """DEBIAN区画rootを区画ごとroot_partへdd(先頭の4MiBは最後に書き、すぐUUIDを変える)。できればTrue。"""
    system = env.system
    out('dd if=/dev/zero of=%s bs=4M count=1 conv=fsync' % root_part)  # 前に途中で止まった時の残り
    system.run(['dd', 'if=/dev/zero', 'of=' + root_part, 'bs=4M', 'count=1', 'conv=fsync'])
    out('dd if=%s of=%s bs=4M skip=1 seek=1 conv=fsync status=progress' % (root, root_part))
    error = ''
    # status=progressは\rで同じ行を書き換えるので、1行ずつ読むstreamでは終わるまで出ない。端末へそのまま(2026-12-01)
    if system.interactive(['dd', 'if=' + root, 'of=' + root_part, 'bs=4M', 'skip=1', 'seek=1', 'conv=fsync',
                           'status=progress']) != 0:
        error = 'dd failed.'
    else:
        out('dd if=%s of=%s bs=4M count=1 conv=fsync; tune2fs -U random %s' % (root, root_part, root_part))
        if system.run(['dd', 'if=' + root, 'of=' + root_part, 'bs=4M', 'count=1', 'conv=fsync'])[0] == 0:
            system.shell('echo y | tune2fs -U random ' + root_part)  # 確かめ(e2fsck)は後
            system.stream(['e2fsck', '-f', '-p', root_part], out)
            out('resize2fs ' + root_part)
            system.stream(['resize2fs', root_part], out)
        else:
            error = 'dd failed (first 4MiB).'
    if error:
        out('%s: %s' % (option, error))
        log.add('%s: %s' % (option, error))
        return False
    return True


def copy_root_files(env, log, option, src, root_part, out):
    """srcにroでマウントしたDEBIAN区画を、mkfs.ext4したroot_partへファイルごと(tar、ACL・拡張属性も)。?GB-*.BAK.*は
    写さない。srcは外す。できればTrue(項目1588)。"""
    system = env.system
    dst = env.tmp + '/dst'
    out('mkfs.ext4 -q -F ' + root_part)
    system.run(['mkfs.ext4', '-q', '-F', root_part])
    system.makedirs(dst)
    if not fs(env, log, 'mount', root_part, dst):
        fs(env, log, 'umount', src)
        return False
    # --xattrs-include: 無いとuser.*だけで、ファイルの権限(security.capability、newuidmap等)が落ちる(項目1592)
    command = ("tar -C %s --xattrs --xattrs-include='*' --acls --numeric-owner --exclude='./opt/*.BAK.*' "
               "--exclude='./lost+found' -cf - . "
               "| tar -C %s --xattrs --xattrs-include='*' --acls --numeric-owner -xpf -" % (src, dst))
    out(command)
    errors = env.tmp + '/tar.err'
    code = system.shell(command + ' 2>' + errors)[0]
    error_text = (system.read_text(errors) or '').strip()
    out(system.output(['df', '-h', dst]).rstrip('\n'))
    fs(env, log, 'umount', dst)
    fs(env, log, 'umount', src)
    if code != 0:
        message = '%s: tar %s -> %s failed. %s' % (option, src, root_part, error_text)
        out(message)
        log.add(message)
        return False
    return True


def _used_kb(system, path):
    """pathの区画の使用量(KB、df)。"""
    try:
        return int(system.output(['df', '-k', path]).splitlines()[1].split()[2])
    except (IndexError, ValueError):
        return 0


def _du_glob_kb(system, pattern):
    """patternに合うものの合計(KB、du)。無ければ0。"""
    _, text = system.shell('du -skc %s 2>/dev/null | tail -n1 | cut -f1' % pattern)
    words = text.split()
    return int(words[-1]) if words and words[-1].isdigit() else 0


def make_usb(env, log, option, args, ask, out):
    system = env.system
    if not env.on_ramdisk:
        log.add('%s: Not on a RAMDISK.' % option)
        return False
    if not args or (len(args) > 1 and args[1] != '-'):
        log.add("%s: Please type '. U -m devicename'[Enter]" % option)
        return False
    if not re.match(r'^sd[a-z]+$', args[0]):
        log.add('%s: %s: sd? only.' % (option, args[0]))
        return False
    disk = '/dev/' + args[0]
    if not system.isblock(disk):
        log.add('%s: %s: No such device.' % (option, disk))
        return False
    root = env.debian_root_part
    source_disk = '/dev/' + (system.output(['lsblk', '-no', 'pkname', root]).splitlines() or [''])[0].strip()
    if source_disk == disk:
        log.add('%s: %s: %s is on it.' % (option, disk, root))
        return False
    efi_part, root_part, strage_part = disk + '1', disk + '3', disk + '4'
    fs(env, log, 'umount', env.mnt_debian)
    unmount_disk(env, log, source_disk)
    unmount_disk(env, log, disk)
    if system.is_mountpoint(env.mnt_debian) or any(d.startswith(disk) for d, _, _, _ in system.mounts()):
        log.add('%s: %s or %s: Busy.' % (option, env.mnt_debian, disk))
        # 写す前に外せない時、mnt_debianの中にいるもの(2026-11-26、直接のユーザー依頼: -vの後に/mnt/ubuntuで
        # シェルを開いてマウントを保っていると、ここで止まる)
        inside = cwd_in(env.mnt_debian) if system.is_mountpoint(env.mnt_debian) else []
        if inside:
            log.add("%s: in %s: %s -> 'cd', then '. U -m %s'" % (option, env.mnt_debian, ' '.join(inside), disk[len('/dev/'):]))
        return False
    root_kb = int(env.conf('ROOT_GB', '14') or 14) * 1024 * 1024
    source_kb = _size(system, root) // 1024
    disk_size = _size(system, disk)
    # EFIの区画: Debianは100MiB。Archはカーネル・initramfs(どの機械でも起動できるautodetect無しは100MB超)・grubが
    # 入るので1GiB(archinstallと同じ。100MiBでは「No space left on device」、項目1587)
    efi_mib = 1024 if env.on_arch else 100
    avail_kb = disk_size // 1024 - (efi_mib + 3) * 1024  # EFI・BIOS boot・GPTの分を除いた残り
    # DEBIAN区画がROOT_GBより大きければ、区画ごとddではなくファイルごと(tar)写す。中身が入ればいい(2026-12-12、直接の
    # ユーザー指摘「16G-USBメモリには収まりそうに無い？」: archinstallでディスク全体を使ったArchのルートは19GBで、
    # ddでは16GBのUSBメモリ(14.4〜14.9GiB)に入らなかった。項目1588)。?GB-*.BAK.*(-uの前のrescueの控え)は写さない
    copy_files = source_kb > root_kb
    src = env.tmp + '/src'
    if copy_files:
        system.makedirs(src)
        if not fs(env, log, 'mount', '-o', 'ro', root, src):
            return False
        used_kb = _used_kb(system, src) - _du_glob_kb(system, src + '/opt/*.BAK.*')
        need_kb = used_kb * 11 // 10 + 256 * 1024  # ext4の管理の分と余裕
        out('%s: %dMiB, used %dMiB (without *.BAK.*) -> copy files (tar)'
            % (root, source_kb // 1024, used_kb // 1024))
        if need_kb > avail_kb:  # 足りなければ、消す前にやめる
            fs(env, log, 'umount', src)
            log.add('%s: %s: too small for %s (used %dMiB).' % (option, disk, root, used_kb // 1024))
            return False
        root_kb = max(min(root_kb, avail_kb), need_kb) // 1024 * 1024
    elif disk_size < (source_kb + (efi_mib + 3) * 1024) * 1024:  # 足りなければ、消す前にやめる
        log.add('%s: %s: too small for %s (%dMiB).' % (option, disk, root, source_kb // 1024))
        return False
    if disk_size < (root_kb + (efi_mib + 1 + 512) * 1024) * 1024:
        root_end, strage_part = '0', ''
    else:
        root_end = '+%dK' % root_kb
    fs_kind = env.conf('DST_STRAGE_FS', 'ext4') or 'ext4'
    out(system.output(['lsblk', '-o', 'NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL', disk]).rstrip('\n'))
    if strage_part:
        out('-> %s1:EFI(%dMiB) %s2:BIOS boot(1MiB) %s:/(%dMiB) %s:STRAGE(%s)'
            % (disk, efi_mib, disk, root_part, root_kb // 1024, strage_part, fs_kind))
    else:
        out('-> %s1:EFI(%dMiB) %s2:BIOS boot(1MiB) %s:/(rest)' % (disk, efi_mib, disk, root_part))
    if ask('Erase %s and copy %s? (Y/N): ' % (disk, root), 'N').strip() not in ('Y', 'y'):
        if copy_files:
            fs(env, log, 'umount', src)
        return False
    install_if_missing(env, 'gdisk', out)
    install_if_missing(env, 'dosfstools', out)
    out('sgdisk -Z ' + disk)
    system.run(['sgdisk', '-Z', disk])
    code = '8300' if fs_kind == 'ext4' else '0700'
    layout = ['-n', '1:0:+%dM' % efi_mib, '-t', '1:ef00', '-n', '2:0:+1M', '-t', '2:ef02', '-n', '3:0:' + root_end, '-t', '3:8300']
    if strage_part:
        layout += ['-n', '4:0:0', '-t', '4:' + code]
    out('sgdisk %s %s' % (' '.join(layout), disk))
    if system.run(['sgdisk'] + layout + [disk])[0] != 0:
        log.add('%s: %s: sgdisk failed.' % (option, disk))
        return False
    system.run(['udevadm', 'settle'])
    system.sleep(2)
    if not copy_files and _size(system, root) > _size(system, root_part):
        log.add('%s: %s is smaller than %s.' % (option, root_part, root))
        return False
    if copy_files:
        if not copy_root_files(env, log, option, src, root_part, out):
            return False
    elif not dd_root(env, log, option, root, root_part, out):
        return False
    system.stream(['e2fsck', '-f', '-p', root_part], out)
    out('mkfs.vfat -F 32 -n EFI ' + efi_part)
    system.run(['mkfs.vfat', '-F', '32', '-n', 'EFI', efi_part])
    if strage_part:
        out('mkfs(%s) %s' % (fs_kind, strage_part))
        if fs_kind == 'ext4':
            system.run(['mkfs.ext4', '-q', '-F', '-L', 'STRAGE', strage_part])
        elif fs_kind == 'vfat':
            system.run(['mkfs.vfat', '-F', '32', '-n', 'STRAGE', strage_part])
        elif fs_kind == 'exfat':
            install_if_missing(env, 'exfatprogs', out)
            system.run(['mkfs.exfat', '-n', 'STRAGE', strage_part])
        elif fs_kind == 'ntfs':
            install_if_missing(env, 'ntfs-3g', out)
            system.run(['mkfs.ntfs', '-Q', '-L', 'STRAGE', strage_part])
        else:
            system.run(['wipefs', '-a', strage_part])
    system.run(['udevadm', 'settle'])
    fs(env, log, 'mount', root_part, '/mnt/usb')
    boot = '/mnt/usb/boot' if env.on_arch else '/mnt/usb/boot/efi'  # ArchはEFIの区画を/bootへ(項目1587)
    system.makedirs(boot)
    old_efi_uuid = ''
    for line in (system.read_text('/mnt/usb/etc/fstab') or '').splitlines():
        f = line.split()
        if len(f) >= 2 and f[1] == '/boot' and f[0].startswith('UUID='):
            old_efi_uuid = f[0][len('UUID='):]
    if not correct_uuid(env, log, '/mnt/usb/etc/fstab', root, root_part, efi_part):
        return False
    fstab = system.read_text('/mnt/usb/etc/fstab') or ''  # SSDのスワップはUSBには無い
    system.write_text('/mnt/usb/etc/fstab', re.sub(r'^([^#].*\sswap\s)', r'#\1', fstab, flags=re.M))
    usb_interfaces(env, '/mnt/usb/etc/network/interfaces', out)
    if not correct_uuid(env, log, '/mnt/usb/etc/grub.d/40_custom', root, root_part):
        return False
    system.run(['rm', '-f', '/mnt/usb/opt/U.opt', '/mnt/usb/opt/U.diff'])  # U.diffは以前の版が残したもの
    # FSTAB_ADD(boot.fstab_add、複数行のこともある)は引き継ぐ(2026-12-29)
    m = re.search(r'^FSTAB_ADD="[^"]*"\n?', system.read_text('/opt/U.opt') or '', re.M)
    system.write_text('/mnt/usb/opt/U.opt', 'STRAGE=""\nNEXT%d=%dGB-rescue\nSH=%s\n%s'
                      % (env.rescue_gb, env.rescue_gb, env.opt.get('SH', 'bash'),
                         m.group(0).rstrip('\n') + '\n' if m else ''))
    new_efi_uuid = system.output(['blkid', '-c', '/dev/null', '-s', 'UUID', '-o', 'value', efi_part]).strip()
    if env.on_arch and old_efi_uuid and new_efi_uuid:
        text = system.read_text('/mnt/usb/etc/grub.d/40_custom') or ''
        system.write_text('/mnt/usb/etc/grub.d/40_custom', text.replace(old_efi_uuid, new_efi_uuid))
    fs(env, log, 'mount', efi_part, boot)
    rescue_entry = ram_title(entry_titles(system, '/mnt/usb'), env.rescue_gb)
    # BIOS(MBR+BIOS boot区画)とUEFI(EFI/BOOT/BOOTX64.EFI)の両方。--no-nvramで今の機械の起動設定には触らない
    if env.on_arch:
        from .arch import kernel_version
        version = kernel_version(system)  # RAMDISKの土台のモジュール(SSDと同じ版)
        ok = change_root(env, log, ['/mnt/usb'], out, option=option, command=(
            'set -e\n'
            'cp /usr/lib/modules/{v}/vmlinuz /boot/vmlinuz-linux\n'
            'mkinitcpio -k {v} -S autodetect -g /boot/initramfs-linux.img\n'
            'grub-install --target=i386-pc {d}\n'
            'grub-install --target=x86_64-efi --efi-directory=/boot --removable --no-nvram\n'
            'grub-mkconfig -o /boot/grub/grub.cfg\n'  # grub-installが/boot/grubを作った後で(新しいEFIの区画には無い)
            "grub-editenv /boot/grub/grubenv set 'saved_entry={e}'\n").format(v=version, d=disk, e=rescue_entry))
        if not ok:
            log.add('%s: %s: arch-chroot (mkinitcpio, grub-install) failed.' % (option, disk))
            return False
        out('-> %s (BIOS/UEFI, %s)' % (disk, rescue_entry))
        return True
    if env.on_fedora:  # 項目1592
        from .fedora import kernel_version, usb_command
        uuids = [system.output(['blkid', '-c', '/dev/null', '-s', 'UUID', '-o', 'value', d]).strip() for d in (root, root_part)]
        if not change_root(env, log, ['/mnt/usb'], out, option=option,
                           command=usb_command(kernel_version(system), disk, rescue_entry, uuids[0], uuids[1])):
            log.add('%s: %s: arch-chroot (dracut, grub2-install) failed.' % (option, disk))
            return False
        out('-> %s (BIOS/UEFI, %s)' % (disk, rescue_entry))
        return True
    if env.on_suse:  # 項目1597
        from .fedora import kernel_version
        from .suse import usb_command
        if not change_root(env, log, ['/mnt/usb'], out, option=option,
                           command=usb_command(kernel_version(system), disk, rescue_entry)):
            log.add('%s: %s: arch-chroot (dracut, grub2-install) failed.' % (option, disk))
            return False
        out('-> %s (BIOS/UEFI, %s)' % (disk, rescue_entry))
        return True
    change_root(env, log, ['/mnt/usb'], out, option=option, command=(
        'dpkg -s grub-pc-bin > /dev/null 2>&1 || apt-get install -y grub-pc-bin\n'
        'dpkg -s grub-efi-amd64-bin > /dev/null 2>&1 || apt-get install -y grub-efi-amd64-bin\n'
        # 作った機械のSSDの項目をUSBのメニューに入れない(Ubuntuの/etc/default/grubは-uがfalseにする、項目1602)
        'sed -i "/^#*GRUB_DISABLE_OS_PROBER=/d" /etc/default/grub; echo GRUB_DISABLE_OS_PROBER=true >> /etc/default/grub\n'
        'update-grub 2> /dev/null\n'
        'grub-install --target=i386-pc %s\n'
        'grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram --no-uefi-secure-boot\n'
        "grub-editenv /boot/grub/grubenv set 'saved_entry=%s'\n" % (disk, rescue_entry)))
    out('-> %s (BIOS/UEFI, %s)' % (disk, rescue_entry))
    return True
