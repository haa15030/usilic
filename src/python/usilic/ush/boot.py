"""-r(rc_local_only): RAMDISKで起動した時に、rc.localから動く。SHM_LISTをtmpfsへ、U.optのNEXT?=のホストのイメージを
展開し、DOT_FILES・ホスト名・サービスの初期化(_start_rc)、デスクトップがあればusilicを入れる。U.shと同じ手順。
起動の時なので、マウントできなくても止めない(イメージが見つからなければ?GB-baseのまま起動する)。
"""
import os
import re

from .desktop import dot_files, has_desktop, netplan_ether, put_usilic
from .fs import fs
from .prepare import enabled_units, put_commands


def start_rc(env, out, log):
    """_start_rc(): 展開したイメージのサービスをsystemdで初期化(BASEにもあるものは動いていれば再起動、イメージで
    足したものは一度も起動していなければ起動、ディスプレイマネージャは最後に)。"""
    system = env.system
    base_units = (system.read_text(env.mnt_debian + '/opt/rc_systemd.txt') or '').split()
    conf = env.conf('NETWORK_MANAGER_CONF', '/etc/NetworkManager/NetworkManager.conf')
    errors = []
    if not env.on_ubuntu and not env.on_fedora and not env.on_suse and system.exists(conf):  # Debian: ifupdownからNetworkManagerへ
        out('systemctl stop networking.service')
        system.run(['systemctl', 'stop', 'networking.service'])
        interfaces = system.read_text('/etc/network/interfaces') or ''
        interfaces = interfaces.replace('allow-hotplug', '#allow-hotplug').replace('iface', '#iface')
        system.write_text('/etc/network/interfaces', interfaces.replace('#iface lo', 'iface lo').replace('##', '#'))
        text = system.read_text(conf) or ''
        if 'managed=false' in text:
            system.write_text(conf, text.replace('managed=false', 'managed=true'))
        system.run(['systemctl', 'enable', 'NetworkManager.service'])
    out('systemctl daemon-reload')
    system.run(['systemctl', 'daemon-reload'])  # 展開したイメージのユニットを読み込み直す
    # D-Busにも、展開した許可の設定(/usr/share/dbus-1/system.d)を。自分でも読み直すが、間に合わないと、足したサービスが
    # 「not allowed to own the service」で倒れ、Debian 14のXfceでpolkit・NetworkManager・lightdmが動かなかった(項目1607)
    out('systemctl reload dbus.service')
    system.run(['systemctl', 'reload', 'dbus.service'])
    if env.on_ubuntu and system.output(['sh', '-c', 'command -v netplan']).strip():
        # Ubuntu: イメージのnetplan(デスクトップでは90-U-network-manager.yamlでレンダラがNetworkManager)を反映する。
        # しないと、NetworkManagerを入れたイメージ(GNOME-Live等)で、networkdが持っていたenp5s0のIPアドレスが無くなった
        netplan_ether(env, out)  # 作った機械と有線の名前が違っても(2026-12-05)
        out('netplan apply')
        system.run(['netplan', 'apply'])
        # 展開は上書きだけなので、イメージで切ったnetworkdが、土台の側のリンクで有効のまま残る。有線はNetworkManagerのものに
        # なり、wait-onlineが時間切れ(2分)まで待って失敗した(項目1602)
        if system.exists(env.conf('NETPLAN_NM', '/etc/netplan/90-U-network-manager.yaml')) and system.exists(conf):
            out('systemctl disable --now systemd-networkd')
            system.run(['systemctl', 'disable', '--now', 'systemd-networkd-wait-online.service',
                        'systemd-networkd.service', 'systemd-networkd.socket'])
    # 自分自身(rc.local)とディスプレイマネージャは除く。システムのバス(D-Bus)・logind・journaldも再起動しない(再起動すると
    # logindがバスから切れて応えなくなり、lightdmが「Failed to get list of logind seats: Timeout was reached」で25秒
    # 待った。バスは設定の変化を自分で読み直す)
    skip = ('rc-local.service', 'display-manager.service', 'dbus.service', 'dbus-broker.service',
            'systemd-logind.service', 'auditd.service')  # auditdは手で再起動できない(Fedora、項目1591)
    for unit in enabled_units(env):
        if unit in skip or unit.startswith(('gdm', 'lightdm', 'sddm', 'plasmalogin', 'wdm', 'xdm', 'systemd-journald')):
            continue
        if unit in base_units:  # BASEにもあるもの: 動いていれば再起動(設定がイメージ側に変わっているため)
            code, message = system.run(['systemctl', 'try-restart', '--no-block', unit])
        elif system.output(['systemctl', 'show', '-p', 'ExecMainStartTimestampMonotonic', '--value', unit]).strip() == '0':
            out('systemctl start ' + unit)  # イメージで足したもの: この起動の間に一度も起動していなければ
            code, message = system.run(['systemctl', 'start', '--no-block', unit])
        else:
            continue
        if code != 0 and message.strip():
            errors.append(message.strip())
    # イメージで足したソケット(enabled_unitsはサービスだけ)。Archのpolkitはパスワードの照合がpolkit-agent-helper.socketに
    # なっていて、起動していないとgpartedがパスワードを聞く画面を一瞬出して終わった(項目1594)
    out('systemctl start sockets.target')
    system.run(['systemctl', 'start', '--no-block', 'sockets.target'])
    if env.on_suse:  # 展開の途中の規則(90-default-privs.rules、57KB)を読んでエラーになったままなので、読み直させる(項目1597)
        out('systemctl try-restart polkit.service')
        system.run(['systemctl', 'try-restart', 'polkit.service'])
    if system.exists(conf):
        out('systemctl start NetworkManager.service')
        system.run(['systemctl', 'start', '--no-block', 'NetworkManager.service'])
    # キーボードの設定(/etc/default/keyboard)をudevに読み直させてからXを起動する(udevが読んだのは土台のもの)
    out('udevadm trigger --subsystem-match=input --action=change')
    system.run(['udevadm', 'trigger', '--subsystem-match=input', '--action=change'])
    system.run(['udevadm', 'settle', '--timeout=10'])
    # ディスプレイマネージャは最後に。BASE.uへ戻した時に外れたもののリンクが残っていることがある(先が無ければ起動しない)
    if system.islink('/etc/systemd/system/display-manager.service') and \
            system.exists('/etc/systemd/system/display-manager.service'):
        out('systemctl start display-manager.service')
        system.run(['systemctl', 'start', '--no-block', 'display-manager.service'])
    elif system.output(['systemctl', 'get-default']).strip() == 'graphical.target':
        out('systemctl start graphical.target')
        system.run(['systemctl', 'start', '--no-block', 'graphical.target'])
    for message in errors:
        out(message)
        log.add(message)


# RAMDISKのupdate-grub(@MNT@はDEBIAN区画のマウントポイント)。U.shの_ramdisk_update_grubと同じ中身
UPDATE_GRUB = '#!/bin/sh\n# U.sh -r が RAMDISK の時に置く（/usr/local/sbin/update-grub、再起動すれば無くなる）。RAMDISK の / のまま update-grub すると、\n# grub.cfg の root が /dev/ram0 の UUID になって起動できなくなるので、DEBIAN区画（@MNT@）の中で本物の update-grub をする\nmnt=@MNT@\nm=""\nif ! mountpoint -q $mnt; then\n    if ! mount $mnt; then\n        echo "update-grub: $mnt: can\'t mount (on RAMDISK, update-grub runs in the DEBIAN partition)." >&2\n        exit 1\n    fi\n    m=y\nfi\necho "update-grub in $mnt (RAMDISK)"\nif command -v arch-chroot > /dev/null 2>&1; then\n    arch-chroot $mnt update-grub "$@"\n    r=$?\nelse\n    for d in dev proc sys; do mount --bind /$d $mnt/$d; done\n    chroot $mnt update-grub "$@"\n    r=$?\n    for d in sys proc dev; do umount $mnt/$d; done\nfi\nif [ "$m" ]; then\n    umount $mnt\nfi\nexit $r\n'


# RAMDISKのgrub-install(しない)。U.shの_ramdisk_update_grubと同じ中身(2026-12-05、直接のユーザー判断:「RAMDISK稼働ではgrub-installを何か(シェルスクリプト等)に置き換えておけば、RAMDISKでは実行不能、とかなんとかメッセージを出して終了でいいいのでは？」)
GRUB_INSTALL = '#!/bin/sh\n# U.sh -r が RAMDISK の時に置く（/usr/local/sbin/grub-install、再起動すれば無くなる）。RAMDISK の / のまま grub-install すると、\n# EFI 等の GRUB が /dev/ram0 の UUID を探すようになって起動できなくなるので、しない。終わりの値は 0（grub の包みの更新の\n# postinst が失敗にならないように）\necho "grub-install: not run on RAMDISK (boot from the SSD etc. and run it there)." >&2\nexit 0\n'


def ramdisk_update_grub(env):
    """_ramdisk_update_grub(): RAMDISK: update-grubを、DEBIAN区画の中で本物のupdate-grubをするもの(/usr/local/sbin/update-grub)に。
    2026-12-05、直接のユーザー指摘:「RAMDISK上でupdate-grubをやると/boot/grub/grub.cfgのrootがRAMDISKのUUIDとなって起動不能となる。」(ユーザー判断で、止めるのではなく DEBIAN区画の中で実行する。grub の包みの更新で走る時も、dpkg の PATH は /usr/local/sbin が先)。"""
    if not env.on_ramdisk:
        return
    env.system.makedirs('/usr/local/sbin')
    env.system.write_text('/usr/local/sbin/update-grub', UPDATE_GRUB.replace('@MNT@', env.mnt_debian), 0o755)
    env.system.write_text('/usr/local/sbin/grub-install', GRUB_INSTALL, 0o755)


def rc_local_only(env, log, option, out):
    system = env.system
    if system.exists('/opt/BASE.u'):  # SSDの上では何もしない
        return
    system.run(['timedatectl', 'set-local-rtc', '0'])
    # RAMDISK(ram0)のext4はrootの予約(5%)を持たない。RAMDISKでは使い道が無い
    if system.isblock('/dev/ram0'):
        out('tune2fs -m 0 /dev/ram0')
        system.run(['tune2fs', '-m', '0', '/dev/ram0'])
    if env.shm_list and env.mem_total_gb >= env.rescue_gb:
        # 預ける所はU.shと同じく/optに(SHM_LISTの「tmp」で/tmpにtmpfsを重ねると、/tmpの下(env.tmp)に預けたものが
        # 隠れて戻せず、後の「var」等も消えた)
        keep = '/opt/shm.%d' % os.getpid()
        for d in env.shm_list:
            system.makedirs('%s/%s' % (keep, d))
            # 「.*」は「.」「..」も含む。uutils(Ubuntu 26.04のrust-coreutils)のmvは「/home/.」を/homeそのものとして写し、
            # /home/homeができた。隠しファイルは「.[!.]*」「..?*」で(合うものが無ければ、そのままmvのエラーになるだけ)
            system.shell('mv /{0}/* /{0}/.[!.]* /{0}/..?* {1}/{0} 2>/dev/null'.format(d, keep))
            # できなければ、元のディレクトリへ戻すだけ
            fs(env, log, 'mount', '-t', 'tmpfs', '-o', 'size=%dK' % env.tmpfs_kb, '/dev/shm', '/' + d, try_only=True)
            system.shell('mv {1}/{0}/* {1}/{0}/.[!.]* {1}/{0}/..?* /{0} 2>/dev/null'.format(d, keep))
            system.run(['rmdir', '%s/%s' % (keep, d)])  # 戻せなかったものがあれば残る
        system.run(['rmdir', keep])
    # 起動の時なので、マウントできなくても止めない(イメージが見つからず?GB-baseのまま起動する)
    fs(env, log, 'mount', env.mnt_debian, try_only=True)
    strage = env.strage or env.mnt_debian
    fs(env, log, 'mount', strage, try_only=True)
    system.run(['cp', env.mnt_debian + '/opt/BASE.u', '/opt'])
    gb = env.ramdisk_gb
    host = env.opt.get('NEXT%d' % gb, '') or '%dGB-base' % gb
    image = ''
    if not host.endswith('base'):  # rescueはDEBIAN区画とSTRAGEの新しい方、それ以外はSTRAGEを先に探す
        if host == '%dGB-rescue' % gb:
            # rescue-USBでSTRAGEがあれば、-sはrescueをSTRAGEへ置く(2026-12-29、save.py)。両方あれば新しい方(STRAGEの古いものは
            # 前の版が置いたもの)。STRAGEが無いマシンではDEBIAN区画(USBメモリ)の方
            found = [p for p in ('%s/%s.img' % (env.opt_dir(place), host) for place in (env.mnt_debian, strage))
                     if system.exists(p)]
            if found:
                image = max(found, key=lambda p: system.mtime(p) or 0)
        else:
            for place in (strage, env.mnt_debian):
                if system.exists('%s/%s.img' % (env.opt_dir(place), host)):
                    image = '%s/%s.img' % (env.opt_dir(place), host)
                    break
        if not image:
            message = '-r: %s.img: not exist (booted as %dGB-base).' % (host, gb)
            out(message)
            log.add(message)
            host = '%dGB-base' % gb
    if image:
        out('tar xfp %s -> /' % image)
        loop0 = env.tmp + '/loop0'
        if fs(env, log, 'mount', '-o', 'loop,ro', image, loop0, try_only=True):
            # 収まるか(2026-11-27)。収まらないまま展開すると途中で場所が尽き、書きかけのライブラリ(libacl.so.1等が
            # 「file too short」)でrc.localが止まって、gettyもsshも出なかった(save_hostの最後の確かめと同じ式)
            need_kb = _kb(system, "df -k %s | sed -n 2p | awk '{print $3}'" % loop0)
            for d in env.shm_list:
                if system.isdir(loop0 + '/' + d):
                    need_kb -= _kb(system, 'du -skx %s/%s | cut -f1' % (loop0, d))
            need_kb += _kb(system, 'du -skc /usr/lib/modules/* 2>/dev/null | tail -n1 | cut -f1') + env.ramdisk_margin_kb
            cap_kb = _kb(system, "df -k / | sed -n 2p | awk '{print $2}'")
            if cap_kb and need_kb > cap_kb:
                message = '-r: %s.img: %dKB > RAMDISK %dKB (booted as %dGB-base).' % (host, need_kb, cap_kb, gb)
                out(message)
                log.add(message)
                fs(env, log, 'umount', loop0)
                host = '%dGB-base' % gb
                image = ''
            else:
                # 起動中のRAMDISKのもの(fstabはrc.localがu_root=で書いた)とtar自身は上書きしない。Python版(usilic-py)も
                # (rc.localがDEBIAN区画の新しいものを写した後なので。イメージの中のものはイメージを作った時の古いもので、
                # 直した版を試せなかった。2026-12-12、項目1587)
                # 読む側(tar cf)の失敗も知らせる(2026-12-31、STRAGEのSATAの「BadCRC」「I/O error」で8GB-rescue.imgの一部が
                # 読めないまま展開され、Xが立ち上がりきらずlightdmが黒いままだった。原因が画面の流れたメッセージにしか無かった)
                status = env.tmp + '/tar_status'
                system.shell('{ tar cf - --exclude=etc/fstab --exclude=etc/rc.local --exclude=etc/network/interfaces '
                             '--exclude=usr/bin/tar --exclude=usr/local/lib/usilic-py *; echo $? > %s; } | tar xfp - -C /'
                             % status, cwd=loop0)
                code = (system.read_text(status) or '0').strip()
                if code != '0':
                    message = '-r: %s.img: read error (tar %s): check the disk and its cable (dmesg: I/O error).' % (
                        host, code)
                    out(message)
                    log.add(message)
                fs(env, log, 'umount', loop0)
        else:
            host = '%dGB-base' % gb
            image = ''
    ramdisk_update_grub(env)  # イメージを展開した後で(イメージの/usr/local/sbinに負けない)
    fstab_add(env, log, out)  # イメージの/etc/fstabは展開しないので、その後で
    put_commands(env, out)  # 同じく(イメージの中の古いUで上書きされていれば、今のものに)
    dot_files(env, out)
    hosts = '127.0.0.1\tlocalhost\n127.0.1.1\t%s\n' % host
    bak = env.conf('BAK_HOST', '')
    old = (system.read_text('/etc/hosts') or '').splitlines()
    if bak:
        hosts += bak.replace(' ', '\t') + '\n'
        first = bak.split()[0]
        rest = [l for l in old if '127.0.0.1' not in l and '127.0.1.1' not in l and first not in l]
    else:
        rest = [l for l in old if '127.0.0.1' not in l and '127.0.1.1' not in l]
    system.write_text('/etc/hosts', hosts + ''.join(l + '\n' for l in rest))
    if image:
        system.write_text('/etc/hostname', host + '\n')  # U.optのNEXT?=の値をホスト名に
        system.run(['hostnamectl', 'set-hostname', host])
        start_rc(env, out, log)
    if has_desktop(env):  # デスクトップのあるホストには、usilicが無ければ入れる
        put_usilic(env, log, '-r', out)


def fstab_lines(text):
    """/opt/U.optのFSTAB_ADD="〜"(複数行のこともある)の行。#の行と空の行は除く。"""
    m = re.search(r'^FSTAB_ADD="([^"]*)"', text or '', re.M)
    if not m:
        return []
    return [l.strip() for l in m.group(1).splitlines() if l.strip() and not l.strip().startswith('#')]


def fstab_add(env, log, out):
    """-r: /opt/U.optのFSTAB_ADD(/etc/fstabの行、1行に1つ)を/etc/fstabへ足す。同じマウントポイントの行は置き換え、noautoで
    なければマウントする(2026-12-29、直接のユーザー依頼: 4GB-rescueで録画マシンのディレクトリをcifsでマウントする/etc/fstabの
    行がベースイメージの中にあって変えにくい。U.optで書き換えられるように)。例(U.opt、複数なら改行で区切る):
      FSTAB_ADD="//192.168.3.90/rec /mnt/rec cifs rw,user=usilic,pass=U,_netdev,nofail 0 0"
    """
    system = env.system
    lines = fstab_lines(system.read_text('/opt/U.opt'))
    if not lines:
        return
    fstab = (system.read_text('/etc/fstab') or '').splitlines()
    for line in lines:
        f = line.split()
        if len(f) < 4:
            continue
        fstab = [l for l in fstab if l.lstrip().startswith('#') or len(l.split()) < 2 or l.split()[1] != f[1]] + [line]
        out('%s -> /etc/fstab (FSTAB_ADD)' % line)
        system.makedirs(f[1])
        if f[2] == 'cifs' and 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', 'cifs-utils']):
            out('apt-get install -y cifs-utils')
            system.stream(['apt-get', 'install', '-y', 'cifs-utils'], out)
    system.write_text('/etc/fstab', ''.join(l + '\n' for l in fstab))
    system.run(['systemctl', 'daemon-reload'])
    for line in lines:
        f = line.split()
        if len(f) < 4 or 'noauto' in f[3].split(',') or system.is_mountpoint(f[1]):
            continue
        out('mount ' + f[1])
        if system.run(['timeout', '60', 'mount', f[1]])[0] != 0:  # ネットが無い等。起動は止めない
            message = '-r: mount %s: failed (FSTAB_ADD).' % f[1]
            out(message)
            log.add(message)


def _kb(system, command):
    """commandの出力の最後の数(KB)。無ければ0。"""
    _, text = system.shell(command, cwd='/')
    words = text.split()
    return int(words[-1]) if words and words[-1].isdigit() else 0
