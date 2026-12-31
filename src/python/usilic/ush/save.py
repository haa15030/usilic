"""-s(save_host・_save_host): 今のホスト(RAMDISKの中身)を?GB-名前.imgに保存する。-d・-uも使う。

U.shと同じ手順: イメージの大きさを決め、保存先(rescueはDEBIAN区画、他はSTRAGE)と作る場所(rescueでSTRAGEがあれば
STRAGE)に空きがあるか見る。rescueの上書きは今のイメージを控えてから(失敗したら控えから戻す)。中身の無いファイル
(truncate)をext4にしてループでマウントし、tarで写す(カーネルのモジュールとIMG_EXCLUDEは入れない)。RAMDISKの
骨組み(_tmp_debian)を重ね、最後にRAMDISKに収まるかを確かめる。
"""
import re

from .fs import fs


def tmpfs_size(env, used=None):
    """_tmpfs_size(): usedが無ければ/dev/shmの空き(KB)、あればusedにSHM_LISTのtmpfsの使用量を足したもの。"""
    lines = env.system.output(['df']).splitlines()[1:]
    if used is not None:
        total = used
        if env.shm_list and env.mem_total_gb >= env.rescue_gb:
            for line in lines:
                f = line.split()
                if len(f) >= 6 and f[5] in ['/' + s for s in env.shm_list]:
                    total += int(f[2])
        return total
    free = 0
    for line in lines:
        f = line.split()
        if len(f) < 6:
            continue
        if f[5] == '/dev/shm':
            free = int(f[1])
        if f[0] == 'tmpfs' or f[0].startswith('/dev/shm'):
            free -= int(f[2])
    return free


# ?GB-rescue.imgに入れないもの(2026-11-27)。/usr/srcはdkmsの元(nvidia-*)とlinux-headers、gsp_*はnvidiaのGSPのfirmware
# (どちらもRAMの土台の側で、展開の前にnvidiaを読み込む時に使い終わっている)。入れるとDebian 13の4GB-rescueが4GBの
# RAMDISKを231224KB超え、起動の時の展開で場所が尽きて止まった
# U-nouveau.conf: rescueはnouveauで描く(rescue-USBを別のマシンで使っても同じ)
# 2026-11-30、直接のユーザー判断でgcc(rescueではdkms等を組み立てない)とnvidia・amdgpu・radeonのfirmwareも外す。ZFSが
# 入ってDebian 13の4GB-rescueの/の空きが58M(RAMDISK_MARGIN_KBどおり)しか無かった
# 2026-12-01、/usr/share/docとhelpも外す(U.shと同じ。manはusilicのMANが使うので残す)
RESCUE_EXCLUDE = ('usr/src/*', 'usr/lib/firmware/nvidia/*', 'usr/lib/firmware/amdgpu/*', 'usr/lib/firmware/radeon/*',
                  'usr/lib/gcc/*', 'usr/libexec/gcc/*', 'etc/modprobe.d/U-nouveau.conf', 'usr/share/doc/*', 'usr/share/help/*')

# Arch・Fedoraの土台とrescueに入れないもの(項目1593)。Debianでは別のパッケージ(-dev・fonts-noto-cjk-extra)なので入っていない。
# Archは分けずに1つのパッケージで配るので、ヘッダ189MB・静的ライブラリ131MB・gir 36MB・Noto CJKの太さ(標準と太字以外)
# 220MBがrescueに入り、4GBのRAMDISKに収まらなかった
OTHER_EXCLUDE = ('usr/include/*', 'usr/lib/*.a', 'usr/lib64/*.a', 'usr/share/gir-1.0/*') + tuple(
    'usr/share/fonts/*/Noto*CJK-%s.ttc' % w for w in ('Black', 'DemiLight', 'ExtraLight', 'Light', 'Medium', 'SemiBold', 'Thin'))


# openSUSEだけ(項目1597): gccは/usr/lib64、firmwareはx86のパソコンに無い部品のもの(Qualcommのスマートフォン・ARMのノート、
# データセンター用のネットワーク)、日本語で入れると付いてくる辞書(edict・jmdict、ibusの絵文字。入力はfcitx5)
SUSE_EXCLUDE = ('usr/lib64/gcc/*', 'usr/lib/firmware/qcom/*', 'usr/lib/firmware/mellanox/*', 'usr/lib/firmware/mrvl/prestera/*',
                'usr/share/edict/*', 'usr/share/ibus/dicts/*',
                # YaSTとそれだけが使うruby、Notoの明朝(IPAの明朝がある)。Tumbleweedのrescueの空きが83MBしか無かった(項目1611)
                'usr/lib64/ruby/*', 'usr/lib64/YaST2/*', 'usr/share/YaST2/*', 'usr/share/fonts/*/NotoSerifCJK*',
                # 翻訳331MB・ロケール239MBは全部の言語の分なので、ほぼ日本語と英語だけに([!jel]*の形は、duのシェルでもtarでも使える)
                'usr/share/locale/[!jel]*', 'usr/share/locale/e[!n]*', 'usr/share/locale/l[!o]*',
                'usr/lib/locale/[!jeC]*', 'usr/lib/locale/e[!n]*', 'usr/lib/locale/en_[!U]*')


def rescue_exclude(env):
    """?GB-rescue.imgに入れないもの。"""
    return RESCUE_EXCLUDE + (OTHER_EXCLUDE if env.on_other else ()) + (SUSE_EXCLUDE if env.on_suse else ())


def ramdisk_cap_kb(env, gb):
    """_ramdisk_cap_kb(): gbのRAMDISK(同じ大きさでmkfs.ext4)に入る量(KB、dfの大きさ)。/tmpに中身の無いファイルで。"""
    system = env.system
    image, mnt = env.tmp + '/cap.img', env.tmp + '/cap'
    system.makedirs(env.tmp)
    kb = None
    if system.run(['truncate', '-s', str(gb * 1000 * 1000 * 1000), image])[0] == 0 and \
            system.run(['mkfs.ext4', '-q', image])[0] == 0:
        system.makedirs(mnt)
        if system.run(['mount', '-o', 'loop,ro', image, mnt])[0] == 0:
            lines = system.output(['df', '-k', mnt]).splitlines()
            try:
                kb = int(lines[1].split()[1])
            except (IndexError, ValueError):
                kb = None
            system.run(['umount', mnt])
        system.rmdir(mnt)
    system.run(['rm', '-f', image])
    return kb


def restore_bak(env, bak, image, out):
    """_restore_bak(): 控え(.BAK.gzか.BAK.img)があれば戻す。"""
    system = env.system
    if not bak or not system.exists(bak):
        return
    if bak.endswith('.gz'):
        out('zcat %s > %s' % (bak, image))
        system.shell('zcat %s > %s' % (bak, image))
    else:
        out('cp %s %s' % (bak, image))
        system.run(['cp', bak, image])


def on_usb(env):
    """_on_usb(): DEBIAN区画がUSBのディスク(USBメモリ等)にあるか。"""
    system = env.system
    disk = system.output(['lsblk', '-ndo', 'PKNAME', env.debian_root_part]).strip() if env.debian_root_part else ''
    return bool(disk) and system.output(['lsblk', '-ndo', 'TRAN', '/dev/' + disk]).strip() == 'usb'


RAM_DIRS = 'boot dev media opt proc run sys usr/lib/modules tmp mnt/{debian}'


def ram_fstab(env, fstab_text):
    """RAMDISKのetc/fstab(_tmp_debian): DEBIAN区画・/boot/efi・STRAGEの行は除き、ルートの行は「/dev/ram / ext4
    errors=remount-ro」(ON_RAMDISKはこれで見分ける)、ルートの区画の中のスワップファイル(Ubuntuの/swap.img)は#に。
    最後にDEBIAN区画を$MNT_DEBIANへ(noauto)。"""
    out = []
    for line in fstab_text.splitlines():
        if any(m in line for m in ('/mnt/debian', env.mnt_debian, '/boot/efi', '/mnt/ext4', '/mnt/ntfs', '/mnt/exfat',
                                   '/mnt/zfs')):
            continue
        f = line.split()
        # ArchはEFIの区画を/bootへ(Debianは/boot/efi)。RAMDISKからpacmanでlinuxを入れ直すと、SSDの/bootの
        # vmlinuzだけが新しくなり、SSDのモジュールと合わなくなるので、RAMDISKではマウントしない(項目1581)
        if env.on_other and len(f) >= 2 and not f[0].startswith('#') and f[1] == '/boot':
            continue
        if f and not f[0].startswith('#') and len(f) >= 2 and f[1] == '/':
            out.append('/dev/ram / ext4 errors=remount-ro 0 1')
        elif f and f[0].startswith('/') and not f[0].startswith('/dev/') and len(f) >= 3 and f[2] == 'swap':
            out.append('#' + line)
        else:
            out.append(line)
    uuid = env.debian_root_uuid
    if not uuid:  # U.shと同じく、fstabのremount-roの行の「=」の後
        for line in fstab_text.splitlines():
            if 'remount-ro' in line and '=' in line:
                uuid = line.split('=', 1)[1].split()[0]
                break
    out.append('UUID=%s %s ext4 rw,noauto\t    0 1' % (uuid, env.mnt_debian))
    return ''.join(l + '\n' for l in out)


def tmp_debian(env, out, plus=''):
    """_tmp_debian(): RAMDISKの骨組み(/tmp/…/debian、dev/console・dev/null、usr/bin等へのリンク、etc/fstab)。
    plusが「-」ならetcを作らない(-uのテンプレート)。作ったディレクトリを返す。"""
    system = env.system
    root = env.tmp + '/' + env.debian
    if system.isdir(root):
        return root
    out('mkdir ' + root)
    system.makedirs(root)
    dirs = RAM_DIRS.format(debian=env.debian).split()
    system.run(['mkdir', '-p'] + dirs, cwd=root)
    for cmd in (['mknod', 'dev/console', 'c', '5', '1'], ['chmod', '600', 'dev/console'],
                ['mknod', 'dev/null', 'c', '1', '3'], ['chmod', '666', 'dev/null'], ['chmod', '777', 'tmp'],
                ['ln', '-sf', 'usr/bin', 'usr/lib', 'usr/lib64', 'usr/sbin', '.']):
        out(' '.join(cmd))
        system.run(cmd, cwd=root)
    if plus in ('', '+'):
        system.makedirs(root + '/etc')
        system.write_text(root + '/etc/fstab', ram_fstab(env, system.read_text('/etc/fstab') or ''))
        if plus == '+':
            system.run(['mkdir', 'bin.usr-is-merged', 'lib.usr-is-merged', 'sbin.usr-is-merged'], cwd=root)
    return root


def _df_field(system, path, index):
    try:
        return int(system.output(['df', '-k', path]).splitlines()[1].split()[index])
    except (IndexError, ValueError):
        return 0


def save_host(env, log, option, args, out):
    """_save_host(): args = [名前] [.] [-](U.shの$2 $3 $4)。名前が「.」なら今のホスト名で上書き。成功ならTrue。"""
    system = env.system
    name = args[0] if args else ''
    dot = args[1] if len(args) > 1 else ''
    work = args[2] if len(args) > 2 else ''
    hostname = system.output(['uname', '-n']).strip()
    gb = env.ramdisk_gb
    rescue = '%dGB-rescue' % gb
    if hostname.endswith('GB-base') and name == '.':
        log.add("%s: Can't save to base-host." % option)
        return False
    fs(env, log, 'mount', env.mnt_debian)
    strage = env.strage or env.mnt_debian  # U.shのmnt_strage(STRAGEが無ければDEBIAN区画)
    fs(env, log, 'mount', strage)
    plus = ''
    new_host = ''
    if env.on_ubuntu and not env.on_ramdisk and not env.on_none:
        new_host = hostname if '%dGB' % gb in hostname else '%dGB-%s' % (gb, hostname)
        plus = '+' if name == '+' else ''
    elif name == '.':
        new_host = hostname
    elif env.on_none:
        new_host = rescue
    elif name and dot == '.':
        new_host = '%dGB-%s' % (gb, re.sub('^%dGB-' % gb, '', name))
    elif name:
        new_host = '%dGB-%s' % (gb, re.sub('^%dGB-' % gb, '', name))
        existing = set(n[:-4] for d in (env.opt_dir(strage), env.mnt_debian + '/opt') for n in system.listdir(d)
                       if n.startswith('%dGB-' % gb) and n.endswith('.img'))
        if new_host in existing:
            log.add("%s: %s: already exist. To overwrite, type '. U %s %s .'[Enter]" % (option, new_host, option, name))
            return False
    if not new_host:
        log.add("%s: Please type '. U %s name' or '. U %s .'[Enter]" % (option, option, option))
        return False
    # STRAGEが無い(DEBIAN区画に保存する)時は、rescueの上書きだけ
    if (not env.on_ubuntu or env.on_ramdisk) and strage == env.mnt_debian and new_host != rescue:
        log.add("%s: %s: Strage-area needed ('. U -a'). Without it, only %s can be saved." % (option, new_host, rescue))
        return False
    # rescue-USB(DEBIAN区画がUSBメモリ)でSTRAGEが無い: 遅すぎるので、先にSTRAGEを設定してもらう。RAMDISKの上だけ
    # (2026-12-29、USBの外付けSSDに入れ直したDebian 13の-uが、STRAGEがまだ無いのでここで止まった。直接のユーザー報告)
    if env.on_ramdisk and strage == env.mnt_debian and new_host == rescue and on_usb(env):
        message = "%s: %s: on a USB memory, Strage-area needed (too slow without it). Type '. U -a', then '. U %s %s'." \
            % (option, new_host, option, name)
        out(message)
        log.add(message)
        return False
    work_area = env.work_area
    if work == '-' or env.on_none or (env.on_ubuntu and not env.on_ramdisk):
        work_area = 'opt'
    out('HOST:' + new_host)
    fs(env, log, 'umount', '/usr/src')
    if any(m == '/usr/src' for _, m, _, _ in system.mounts()):
        log.add('%s: /usr/src: Busy.' % option)
        return False
    if not env.on_other:  # Arch・Fedoraは-uが先に消す
        out('apt-get clean')
        system.run(['apt-get', 'clean'])
    excludes = ' '.join(env.img_exclude)
    if env.on_none or (env.on_ubuntu and not env.on_ramdisk):
        # 使用量(カーネルのモジュールとIMG_EXCLUDEを除く)のNUMERATOR/10倍+100MB
        used = _du_total(system, 'du -skxc [e-h]* root srv usr var 2>/dev/null | tail -n1 | cut -f1')
        used -= _du_total(system, 'du -skxc usr/lib/modules %s 2>/dev/null | tail -n1 | cut -f1' % excludes)
        if new_host == '%dGB-rescue' % env.ramdisk_gb:  # rescueはRESCUE_EXCLUDEも入れない(2026-12-02)
            used -= _du_total(system, 'du -skxc %s 2>/dev/null | tail -n1 | cut -f1' % ' '.join(rescue_exclude(env)))
        img_kb = used * env.numerator // 10 + 100000
        out('used: %dKB -> img: %dKB' % (used, img_kb))
    else:
        root_used = 0
        for line in system.output(['df']).splitlines()[1:]:
            f = line.split()
            if len(f) >= 6 and f[5] == '/':
                root_used = int(f[2])
        img_kb = tmpfs_size(env, root_used) * 11 // 10  # ルートシステム長の1.1倍
    # 保存先: rescueはDEBIAN区画(-mでUSBへそのまま写り、STRAGEが無くても起動できる)、それ以外はSTRAGE。ただしrescue-USB
    # (RAMDISKの上でDEBIAN区画がUSBメモリ)でSTRAGEがあれば、rescueもSTRAGEへ(2026-12-29、直接のユーザー依頼「USBメモリは
    # 容量に乏しく書き込みも非常に遅いのでSTRAGEへ保存してほしい。マシンが替われば起動できないのはやむなしでいい」)。
    # -rはrescueをDEBIAN区画とSTRAGEの新しい方から展開する
    # 4GB(rescue_gb)以外のrescue(8GB-rescue)も、RAMDISKの上でSTRAGEがあればSTRAGEへ(2026-12-31、直接のユーザー依頼。内蔵SSDの
    # 8GB-rescueがDEBIAN区画へ入っていた。-uが作り-mが写すのはrescue_gbのrescueだけなので、それはDEBIAN区画のまま)
    rescue_to_strage = new_host == rescue and env.on_ramdisk and strage != env.mnt_debian and (
        on_usb(env) or gb != env.rescue_gb)
    dst = env.mnt_debian + '/opt' if new_host == rescue and not rescue_to_strage else env.opt_dir(strage)
    bld = env.opt_dir(strage) if new_host == rescue and strage != env.mnt_debian else dst
    system.makedirs(dst)
    system.makedirs(bld)
    image = '%s/%s.img' % (dst, new_host)
    bak = ''
    if new_host == rescue and system.exists(image):
        if bld != dst:
            bak = '%s/%s.BAK.img' % (bld, new_host)
            out('cp %s %s' % (image, bak))
            if system.run(['cp', image, bak])[0] != 0:
                system.run(['rm', '-f', bak])
                bak = ''
        else:
            bak = '%s/%s.BAK.gz' % (dst, new_host)
            out('gzip -c %s > %s' % (image, bak))
            if system.shell('gzip -c %s > %s' % (image, bak))[0] != 0:
                system.run(['rm', '-f', bak])
                bak = ''
        if not bak:
            message = '%s: %s.BAK: failed (no space?).' % (option, new_host)
            out(message)
            log.add(message)
            return False
        system.run(['rm', '-f', image])
        out(system.output(['ls', '-l', bak]).rstrip('\n'))

    def fail(message):
        out(message)
        log.add(message)
        restore_bak(env, bak, image, out)
        return False

    # 保存先(と作る場所)にイメージを置く空きがあるか
    for place in sorted(set([dst, bld])):
        if place == dst and bld != dst:  # 別の所で作るなら、保存先は作った後に実際の大きさで(mvの前、2026-12-02)
            continue
        free = _df_field(system, place + '/', 3)
        out('free: %dKB (%s)' % (free, place))
        if img_kb > free:
            return fail('%s: %s: img %dKB > free %dKB (%s).' % (option, new_host, img_kb, free, place))
    loop0, shm0 = env.tmp + '/loop0', env.tmp + '/shm0'
    system.makedirs(env.tmp)
    if work_area == 'opt' or img_kb > tmpfs_size(env):
        img0 = bld + '/IMG0.img'
        out('truncate -s %d %s' % (img_kb * 1000, img0))
        system.run(['rm', '-f', img0])
        code, message = system.run(['truncate', '-s', str(img_kb * 1000), img0])
        if code != 0:
            system.run(['rm', '-f', img0])
            return fail('%s: IMG0.img: %s' % (option, (message.splitlines() or [''])[-1]))
        system.run(['mkfs.ext4', '-q', '-m', '0', img0])  # root用の予約(既定の5%)は要らない
        out('mount -o loop %s %s' % (img0, loop0))
        fs(env, log, 'mount', '-o', 'loop', img0, loop0)
    else:
        img0 = shm0 + '/IMG0.img'
        fs(env, log, 'umount', loop0)
        out('mount -t tmpfs -o size=%dK /dev/shm %s' % (img_kb, shm0))
        fs(env, log, 'mount', '-t', 'tmpfs', '-o', 'size=%dK' % img_kb, '/dev/shm', shm0)
        out('truncate -s %d %s' % (img_kb * 1000, img0))
        system.run(['truncate', '-s', str(img_kb * 1000), img0])
        system.run(['mkfs.ext4', '-q', '-m', '0', img0])  # root用の予約(既定の5%)は要らない
        out('mount -o loop %s %s' % (img0, loop0))
        fs(env, log, 'mount', '-o', 'loop', img0, loop0)
    # カーネルのモジュールは入れない(RAMの土台の側にある)。+なら今のカーネルのものだけ入れる
    if plus == '+':
        excl = ' '.join('--exclude=usr/lib/modules/' + n for n in system.listdir('/usr/lib/modules') if n != env.uname)
    else:
        excl = "--exclude='usr/lib/modules/*'"
    excl += ''.join(" --exclude='%s'" % x for x in env.img_exclude)
    if new_host == rescue:
        excl += ''.join(" --exclude='%s'" % x for x in rescue_exclude(env))
    # --warning=no-timestamp: 起動の時に時計が進んでいてNTPで戻ると、起動中に書いたファイルが未来の時刻になり、その警告を
    # エラーとして保存をやめていた(openSUSEの仮想マシン、項目1597)
    command = 'tar cf - %s [e-h]* root srv usr var | tar xfp - --warning=no-timestamp -C %s' % (excl, loop0)
    out(command)
    errors = env.tmp + '/tar.err'  # 写す側(tar xfp)のエラーだけ(U.shの2>/tmp/error.*)
    _, shown = system.shell(command + ' 2>' + errors, cwd='/')
    for line in shown.splitlines():
        out(line)
    tar_errors = system.read_text(errors) or ''
    skeleton = tmp_debian(env, out, plus)
    system.shell('tar cf - * | tar xfp - -C %s' % loop0, cwd=skeleton)
    links = env.conf('RESCUE_DOC_LINK', '').split()
    if new_host == rescue and links and str(env.rescue_gb) != env.conf('EXTRA_GB', ''):
        # 外した中身の代わりにDEBIAN区画へのシムリンク、rescueのdpkgはそこへ書かない(2026-12-01、U.shと同じ)
        cfg = ['# U.sh -u: %s -> %s (RESCUE_DOC_LINK)' % (' '.join(links), env.mnt_debian)]
        for x in links:
            out('ln -s %s/%s %s/%s' % (env.mnt_debian, x, loop0, x))
            system.run(['rm', '-rf', '%s/%s' % (loop0, x)])
            system.symlink('%s/%s' % (env.mnt_debian, x), '%s/%s' % (loop0, x))
            cfg.append('path-exclude=/%s/*' % x)
        if env.on_suse:  # リンクの先(SSD)へ書かないように(項目1597)
            system.makedirs(loop0 + '/etc/zypp/zypp.conf.d')
            system.write_text(loop0 + '/etc/zypp/zypp.conf.d/U-rescue-doc.conf', '[main]\nrpm.install.excludedocs = yes\n')
        elif env.on_other:  # リンクの先(SSD)へ書かないように(項目1593)
            path = loop0 + ('/etc/pacman.conf' if env.on_arch else '/etc/dnf/dnf.conf')
            line = 'NoExtract = ' + ' '.join(x + '/*' for x in links) if env.on_arch else 'tsflags=nodocs'
            text = system.read_text(path) or ''
            head = '[options]\n' if env.on_arch else '[main]\n'
            if line not in text.splitlines() and head in text:
                system.write_text(path, text.replace(head, head + line + '\n', 1))
        else:
            system.makedirs(loop0 + '/etc/dpkg/dpkg.cfg.d')
            system.write_text(loop0 + '/etc/dpkg/dpkg.cfg.d/U-rescue-doc', '\n'.join(cfg) + '\n')
    out(system.output(['df', loop0]).rstrip('\n'))
    used_kb = _df_field(system, loop0, 2)  # イメージの中身の実際の使用量
    shm_kb = 0  # そのうちRAMDISKに入らない分(SHM_LISTのディレクトリは、-rでtmpfsの方に入る)
    for d in env.shm_list:
        if system.isdir(loop0 + '/' + d):
            shm_kb += _du_total(system, 'du -skx %s/%s | cut -f1' % (loop0, d))
    fs(env, log, 'umount', loop0)
    if tar_errors.strip():
        system.run(['rm', '-f', bld + '/IMG0.img'])
        fs(env, log, 'umount', shm0)
        return fail('%s: %s' % (option, tar_errors.strip()))
    if img0 == bld + '/IMG0.img' and bld != dst:  # 中身の無い所は場所を取らない(mvも穴のまま写す)
        real = _du_total(system, 'du -k %s | cut -f1' % img0)
        free = _df_field(system, dst + '/', 3)
        out('img: %dKB, free: %dKB (%s)' % (real, free, dst))
        if real > free:
            system.run(['rm', '-f', img0])
            fs(env, log, 'umount', shm0)
            return fail('%s: %s: img %dKB > free %dKB (%s).' % (option, new_host, real, free, dst))
    out('mv %s %s' % (img0, image))
    if system.run(['mv', img0, image])[0] != 0:
        system.run(['rm', '-f', image, bld + '/IMG0.img'])
        fs(env, log, 'umount', shm0)
        return fail('%s: %s.img: failed (no space?).' % (option, new_host))
    fs(env, log, 'umount', shm0)
    out(system.output(['sh', '-c', 'ls -l %s/%dGB* %s' % (dst, gb, bak)]).rstrip('\n'))
    out(system.output(['df', dst + '/']).rstrip('\n'))
    # RAMDISKに収まるか(最後のチェック)。収まらなくてもイメージは残す(中を見て削るものを決められるように)
    cap_kb = ramdisk_cap_kb(env, gb)
    if not env.on_other:  # 配布のカーネル(brd、項目1600)。RAMDISKでは動いているもの
        from .update import distro_kernels
        modules = env.uname if env.on_ramdisk else (distro_kernels(system) or ['*+%dgb' % gb])[-1]
    else:  # 配布のカーネルのまま(土台に入るのは一番新しい版だけ)。前は0KBと数えていた(項目1593)
        if env.on_arch:
            from .arch import kernel_version
        else:
            from .fedora import kernel_version
        modules = kernel_version(system)
    mod_kb = _du_total(system, 'du -skc /usr/lib/modules/%s 2>/dev/null | tail -n1 | cut -f1' % modules)
    need_kb = used_kb - shm_kb + mod_kb + env.ramdisk_margin_kb
    out('%s.img: used %dKB - %s %dKB + modules %dKB + margin %dKB = %dKB / RAMDISK %sKB'
        % (new_host, used_kb, ' '.join(env.shm_list), shm_kb, mod_kb, env.ramdisk_margin_kb, need_kb, cap_kb))
    if not plus and cap_kb and need_kb > cap_kb:
        message = "%s: %s.img: %dKB > %dGB RAMDISK %dKB (over %dKB, can't boot)." % (
            option, new_host, need_kb, gb, cap_kb, need_kb - cap_kb)
        out(message)
        log.add(message)
        log.add('mount -o loop,ro %s /mnt; du -sh /mnt/* /mnt/usr/* /mnt/usr/share/*' % image)
    return True


def _du_total(system, command):
    _, text = system.shell(command, cwd='/')
    try:
        return int(text.strip().splitlines()[-1])
    except (IndexError, ValueError):
        return 0


def save(env, log, option, args, out):
    """save_host()(-s): RAMDISKの上で(UbuntuはSSDの上でも)。"""
    if not env.on_ramdisk and (not env.on_ubuntu or env.on_none or env.on_toram):
        log.add('%s: Not on a RAMDISK.' % option)
        return False
    return save_host(env, log, option, args, out)
