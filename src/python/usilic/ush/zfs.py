"""_zfs_ready・_zfs_pool・_zfs_import・_zfs_dataset・_strage_fstab(U.sh): ZFSのSTRAGE。

2026-11-28、直接のユーザー依頼(外付けSSDのSTORAGEをZFSにして、FreeBSDとLinuxで共有する): STRAGEにZFSのプールも
選べるように。区画はblkidのTYPE=zfs_member、UUIDはプールのguid(zpool importに渡せる)。UUID=では指せないので、
/etc/fstabにはデータセット(プール名/data、無ければプール名)を書く。データセットはmountpoint=legacyにしておく
(プールに書いたマウント先はどのOSでも同じになるので、OSごとにfstabで決める)。マウントの前にプールを読み込む
(-N: マウントしない、-f: FreeBSD等で使ったままexportしていなくても)。"""

STRAGE = '/mnt/zfs'


def ready(env, out=None):
    """_zfs_ready(): ZFSのモジュールとzpoolが使えるか(無ければzfsutils-linuxを入れてみる。モジュールはzfs-dkms等)。"""
    # Debianはzfsutils-linuxがzfs-dkmsも入れ、zfs-dkmsはライセンスの確認画面(whiptail)でOKを待つ(2026-11-30、-aの一覧の途中で
    # 止まったように見えた)ので、noninteractiveで
    system = env.system
    if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', 'zfsutils-linux']):
        (out or print)('apt-get install -y zfsutils-linux (DEBIAN_FRONTEND=noninteractive)')
        system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'install', '-y', 'zfsutils-linux'], out or print)
    if system.run(['which', 'zpool'])[0] != 0:
        return False
    if system.run(['modprobe', 'zfs'])[0] == 0:
        return True
    # 今のカーネルにZFSのモジュールが無い(Debian 13の配布のカーネルで、zfs-dkmsもheadersも入っていなかった、2026-11-30。
    # 作ったカーネル(+?gb)も): headers(/optの.debかapt)とzfs-dkmsを入れ、今のカーネル向けに組み立てる(数分)
    say = out or print
    release = env.uname
    if not system.exists('/lib/modules/%s/build' % release):
        debs = sorted(n for n in system.listdir('/opt') if n.startswith('linux-headers-%s_' % release) and n.endswith('.deb'))
        if debs:
            say('dpkg -i /opt/' + debs[-1])
            system.stream(['dpkg', '-i', '/opt/' + debs[-1]], say)
        else:
            say('apt-get install -y linux-headers-' + release)
            system.stream(['apt-get', 'install', '-y', 'linux-headers-' + release], say)
    if 'ok installed' not in system.output(['dpkg-query', '-W', '-f=${Status}', 'zfs-dkms']):
        say('apt-get install -y zfs-dkms (DEBIAN_FRONTEND=noninteractive)')
        system.stream(['env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', 'install', '-y', 'zfs-dkms'], say)
    else:
        say('dkms autoinstall -k ' + release)
        system.stream(['dkms', 'autoinstall', '-k', release], say)
    return system.run(['modprobe', 'zfs'])[0] == 0


def pool(env, guid):
    """_zfs_pool(): guidのプールが読み込まれていれば、その名前(無ければ'')。"""
    for line in env.system.output(['zpool', 'list', '-H', '-o', 'name,guid']).splitlines():
        f = line.split()
        if len(f) == 2 and f[1] == guid:
            return f[0]
    return ''


def import_pool(env, guid, out=None):
    """_zfs_import(): guidのプールを読み込み(済んでいればそのまま)、名前を返す。"""
    if not pool(env, guid) and ready(env, out):
        env.system.run(['zpool', 'import', '-N', '-f', guid])
    return pool(env, guid)


def is_boot_pool(env, name):
    """OSの/のプールか(bootfsがある)。"""
    return env.system.output(['zpool', 'get', '-H', '-o', 'value', 'bootfs', name]).strip() not in ('', '-')


def dataset(env, guid, out=None):
    """_zfs_dataset(): guidのプールのSTRAGEにするデータセット(プール名/dataがあればそれ、無ければプール名。
    読み込めなければ'')。"""
    # OSの/のプール(bootfsのあるFreeBSDのzroot等)はSTRAGEにしない。ここで読み込んだのならexportして戻す
    # (2026-11-29、zrootを選んだら読み込んだまま残った。FreeBSDを起動すると別のホストが使っているプールになる)
    name = pool(env, guid)
    imported = False
    if not name:
        name = import_pool(env, guid, out)
        imported = True
    if not name:
        return ''
    if is_boot_pool(env, name):
        if imported:
            env.system.run(['zpool', 'export', name])
        return ''
    if env.system.run(['zfs', 'list', '-H', '-o', 'name', name + '/data'])[0] == 0:
        return name + '/data'
    return name


def fstab_line(env, uuid, strage, out=None):
    """_strage_fstab(): STRAGEの/etc/fstabの行(ZFSはデータセットで。読み込めなければ'')。"""
    if strage == STRAGE:
        name = dataset(env, uuid, out)
        return '%s %s zfs rw,nofail,x-systemd.requires=zfs-import.target 0 0' % (name, strage) if name else ''
    # 起動の時にマウントする(nofailで、STRAGEの無い機械でも止まらない。2026-12-11、ユーザー提案)
    return 'UUID=%s %s %s rw,nofail,x-systemd.device-timeout=10s 0 2' % (uuid, strage, strage.split('/')[2])
