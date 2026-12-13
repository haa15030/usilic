"""Arch・Fedoraの-uの?GB-rescue(項目1593): Debian・Ubuntuと同じく、tools/setup-debian.shの環境(Xfce・日本語入力・firefox・mpv・
ビルドしたusilic)にRESCUEの道具を足して保存する(2026-12-13、直接のユーザー依頼「できればubuntuやdebianと同じ形のrescueにして欲しい」。
それまではgparted・gdisk・emacsだけの文字の画面だった)。"""
from .packages import ZYPPER, ZYPPER_INSTALL, install_from, pacman_clean, purge_to

# usilicのビルドにだけ要るもの(DebianのRESCUE_DEV_PURGE)。イメージを作る間は外す(BASE.uにあるものは外さない)
DEV = {'arch': ['base-devel'],
       'fedora': ['gcc-c++', 'make', 'pkgconf-pkg-config', 'ncurses-devel', 'sdl2-compat-devel', 'SDL2_ttf-devel'],
       'opensuse': ['gcc-c++', 'make', 'ncurses-devel', 'sdl2-compat-devel', 'SDL2_ttf-devel']}
# usilicが動くのに要るもの(SSDを元のデスクトップへ戻しても残す)
RUN = {'arch': ['sdl2-compat', 'sdl2_ttf'], 'fedora': ['sdl2-compat', 'SDL2_ttf'],
       'opensuse': ['libSDL2-2_0-0', 'libSDL2_ttf-2_0-0']}


def kind(env):
    return 'arch' if env.on_arch else 'fedora' if env.on_fedora else 'opensuse'


def install_command(env):
    """パッケージを入れるコマンドの頭。Fedoraの弱い依存は入れない(4GBのRAMDISKに収めるため)。"""
    if env.on_arch:
        return ['pacman', '-S', '--needed', '--noconfirm']
    if env.on_suse:
        return list(ZYPPER_INSTALL)
    return ['dnf', 'install', '-y', '--setopt=install_weak_deps=False']


def clean(env):
    if env.on_arch:
        pacman_clean(env.system)
    elif env.on_suse:
        env.system.run(['zypper', 'clean', '--all'])
    else:
        env.system.run(['dnf', 'clean', 'all'])  # リポジトリの一覧(約90MB)も


def display_manager(system):
    """有効なディスプレイマネージャ(lightdm.service等)。無ければ空。"""
    link = '/etc/systemd/system/display-manager.service'
    return system.output(['readlink', '-f', link]).strip().split('/')[-1] if system.exists(link) else ''


def setup_environment(env, log, option, out):
    """usilicのリポジトリを取り、tools/setup-debian.shの環境を作って、ビルドにだけ要るものを外す。できればTrue。"""
    from .update import get_usilic_repo
    system = env.system
    script = '/home/%s/git/usilic/tools/setup-debian.sh' % env.user
    if not get_usilic_repo(env, out) and not system.exists(script):
        log.add('%s: ~/git/usilic: git clone failed.' % option)
        return False
    if system.stream(['sh', script, env.user] + env.conf('SETUP_OPT', '--gpu=none').split(), out) != 0:
        log.add('%s: tools/setup-debian.sh failed.' % option)
        return False
    base = (system.read_text('/opt/BASE.u') or '').split()
    dev = [p for p in DEV[kind(env)] if p not in base]
    if env.on_fedora:  # 名指しで一緒に入れても、SDL2_ttfは-develの依存と記録され、-develを外すと外れてusilicが起動しなかった
        system.run(['dnf', 'mark', 'user', '-y'] + RUN['fedora'])
    if dev:
        command = ['pacman', '-Rns', '--noconfirm'] if env.on_arch else ZYPPER + ['remove', '--clean-deps'] if env.on_suse \
            else ['dnf', 'remove', '-y']
        out(' '.join(command + dev))
        system.stream(command + dev, out)
    missing = [l.split()[0] for l in system.output(['ldd', '/home/%s/.local/bin/usilic' % env.user]).splitlines()
               if '=> not found' in l]
    if missing:
        log.add('%s: usilic: missing libraries: %s' % (option, ' '.join(missing)))
    return True


def restore_ssd(env, log, had_desktop, dm, out):
    """-uの終わり: 前からデスクトップがあれば記録(current.u)のとおりに戻し、usilicの動くのに要るものは残す。無ければ、
    Debianと同じくrescueの環境のまま残す(usilicをまたビルドできるように、外したものは入れ直す)。"""
    system = env.system
    if had_desktop:
        purge_to(env, log, 'current.u', out)
        install_from(env, log, 'current.u', out)
        extra = RUN[kind(env)]
        if dm:
            system.run(['systemctl', 'enable', '--force', dm])
    else:
        extra = DEV[kind(env)]
    command = install_command(env) + extra
    out(' '.join(command))
    system.stream(command, out)
    system.run(['rm', '-f', '/opt/current.u'])
    clean(env)
