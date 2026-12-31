#!/bin/sh
# setup-debian.sh ユーザー名 [--gpu=nvidia|amd|intel|none] [--noswapcaps] [--save[=名前]]
#
# Debian 13・Ubuntu(26.10等)・Fedora・Arch Linux・openSUSEにusilicを入れる手順(docs/BUILD.mdのLinuxの節の2.〜6.)を、rootで一度に実行する
# (2026-11-13、直接のユーザー依頼"Debian13はインストール時のTaskselでSSHしか選ばない環境へログイン後、スクリプトで
# 完了まで"。tools/setup-freebsd.shと同じ作り)。/etc/os-releaseで見分ける(Fedora・Archは2026-12-13、
# 項目1593、openSUSEは項目1597。U.sh -uのrescueもこれで作る)。
#
# 使い方(インストーラが終わって再起動し、sshでつないだ所から):
#   Debian: su -                        Ubuntu: sudo -i
#   apt-get update && apt-get install -y git
#   su ユーザー名 -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'
#   sh ~ユーザー名/git/usilic/tools/setup-debian.sh ユーザー名
# 終わったら reboot し、Xfceにログインして、Fcitx5の設定でMozcを確かめ、usilicを起動する。
#
# することと順番:
#   1. パッケージ(X11・Xfce・lightdm・firefox・日本語フォント・fcitx5・usilicのビルドと最初の起動に要るもの、
#      mpvと音声(PipeWire・パネルの音量のプラグイン・pavucontrol))。Ubuntu Server (minimized)なら先にunminimize
#   2. GPUのドライバ(lspciで見分ける。--gpuで指定もできる)。DebianのNVIDIAはnon-freeを足してnvidia-driver、
#      UbuntuのNVIDIAはubuntu-drivers。AMD・IntelはカーネルのドライバでよいのでDebianはファームウェアだけ
#   3. 日本語のロケール、lightdmで起動、sudo、キーボード(/etc/default/keyboardがjpならjp106)
#   4. ユーザーの設定(~/.xprofile、~/.profile・~/.bashrcのPATH)と、usilicのビルド・インストール
# SDL2は、パッケージのもので日本語入力(fcitx5、D-Bus経由)が使えるので、FreeBSDのようにビルドし直さない。
# どの段も、済んでいるものは飛ばすので、途中で止まったらもう一度実行すれば続きから進む。
# 出力は画面と /var/log/usilic-setup.log の両方に残す。
# U.shのRAMDISK(?GB-base)の上で動かした時は、rebootすると入れたものが消えるので、終わりに「. U -s rescue」で保存するよう
# 知らせる。--saveを付けると、終わりにそれ(--save=名前なら「. U -s 名前」)まで行う(記録もイメージに入って残る)。

set -u

LOG=/var/log/usilic-setup.log
if [ -z "${USILIC_SETUP_LOGGED:-}" ]; then
  status_file=$(mktemp -t usilic-setup.XXXXXX)
  started=$(date +%s)
  echo "開始: $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$LOG"
  { USILIC_SETUP_LOGGED=1 sh "$0" "$@"; echo $? > "$status_file"; } 2>&1 | tee -a "$LOG"
  status=$(cat "$status_file")
  rm -f "$status_file"
  elapsed=$(( $(date +%s) - started ))
  printf '終了: %s(かかった時間 %d時間%02d分%02d秒)\n' "$(date '+%Y-%m-%d %H:%M:%S')" \
    $((elapsed / 3600)) $((elapsed % 3600 / 60)) $((elapsed % 60)) | tee -a "$LOG"
  exit "${status:-1}"
fi

say() { printf '\n=== %s\n' "$*"; }
die() { printf '\n*** %s\n' "$*"; exit 1; }

[ "$(uname -s)" = Linux ] || die "Linux(Debian・Ubuntu・Fedora・Arch・openSUSE)専用です"
[ "$(id -u)" -eq 0 ] || die "rootで実行してください(Debianは su -、Ubuntuは sudo -i)"
[ -r /etc/os-release ] || die "/etc/os-release がありません"
. /etc/os-release
case "${ID:-}" in
  debian) distro=debian ;;
  ubuntu) distro=ubuntu ;;
  fedora) distro=fedora ;;
  arch) distro=arch ;;
  opensuse*) distro=opensuse ;;
  *)
    case " ${ID_LIKE:-} " in
      *" ubuntu "*) distro=ubuntu ;;
      *" debian "*) distro=debian ;;
      *) die "Debian・Ubuntu・Fedora・Arch・openSUSE専用です(ID=${ID:-?})" ;;
    esac
    ;;
esac
echo "見つけたOS: ${PRETTY_NAME:-$ID}($distro として進めます)"

user=""
gpu=""
swapcaps=yes
save=""
for arg in "$@"; do
  case "$arg" in
    --gpu=*) gpu=${arg#--gpu=} ;;
    --noswapcaps) swapcaps=no ;;
    --save) save=rescue ;;
    --save=*) save=${arg#--save=} ;;
    -*) die "知らないオプション: $arg" ;;
    *) user=$arg ;;
  esac
done
[ -n "$user" ] || die "使い方: sh setup-debian.sh ユーザー名 [--gpu=nvidia|amd|intel|none] [--noswapcaps] [--save[=名前]]"
# U.shのRAMDISKの上か(-rのカーネルの引数: root=/dev/ram0 … u_gb=8)。そこでは保存しないとrebootで消える
ramdisk_gb=""
if grep -q 'root=/dev/ram0' /proc/cmdline 2>/dev/null; then
  ramdisk_gb=$(sed -n 's/.* u_gb=\([0-9]*\).*/\1/p' /proc/cmdline)
  [ -n "$ramdisk_gb" ] || ramdisk_gb="?"
fi
if [ -n "$save" ]; then
  [ -n "$ramdisk_gb" ] || die "--save はU.shのRAMDISK(?GB-base)の上でだけ使えます(SSDに入れた時は保存は要りません)"
  [ -f /usr/local/bin/U ] || die "--save: /usr/local/bin/U がありません(U.shの-uが作ります)"
fi
id "$user" >/dev/null 2>&1 || die "ユーザーがありません: $user"
[ "$user" != root ] || die "rootではなく、インストーラで作ったユーザー名を指定してください"
home=$(getent passwd "$user" | cut -d: -f6)
repo="$home/git/usilic"
[ -d "$repo/src/cpp" ] || die "リポジトリがありません: $repo(先に git clone してください)"

export DEBIAN_FRONTEND=noninteractive  # aptの途中の質問(キーボード・サービスの再起動等)を既定の答えで進める

# 入っていないものだけを入れる。
apt_install() {
  missing=""
  for p in "$@"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q '^install ok installed$' || missing="$missing $p"
  done
  [ -z "$missing" ] || apt-get install -y $missing
}

# ---------------------------------------------------------------- 1. パッケージ
say "1. パッケージ"
if [ "$distro" = fedora ]; then
  # 弱い依存は入れない(U.sh -uの4GBのRAMDISKに収めるため)ので、Xfceの部品も1つずつ。sdl2-compat・SDL2_ttfは、ビルドの後で
  # -develを外しても残るように。xfce-polkitはgpartedが要する(無いとdnfがgnome-shellを選ぶ)
  dnf install -y --setopt=install_weak_deps=False git gcc-c++ make pkgconf-pkg-config ncurses-devel \
    sdl2-compat-devel SDL2_ttf-devel sdl2-compat SDL2_ttf sudo bash xdg-utils python3 pciutils man-db glibc-langpack-ja \
    xorg-x11-server-Xorg xorg-x11-xinit xorg-x11-drv-libinput mesa-dri-drivers \
    xfce4-session xfwm4 xfdesktop xfce4-panel xfce4-settings Thunar xfce4-terminal xfce4-screenshooter xfce-polkit \
    lightdm lightdm-gtk dbus-x11 \
    ipa-gothic-fonts google-noto-sans-cjk-fonts dejavu-sans-fonts dejavu-sans-mono-fonts \
    fcitx5 fcitx5-mozc fcitx5-configtool fcitx5-gtk3 fcitx5-qt6 fcitx5-autostart \
    groff mg info w3m unzip 7zip firefox \
    mpv pipewire pipewire-pulseaudio pipewire-alsa wireplumber pavucontrol xfce4-pulseaudio-plugin ||
    die "dnf install に失敗しました"
elif [ "$distro" = opensuse ]; then
  # 推奨は入れない(U.sh -uの4GBのRAMDISKに収めるため)。libSDL2〜は、ビルドの後で-develを外しても残るように。
  # xfce4-power-manager-plugin・xfce4-notifydは、openSUSEのパネルの設定に入っていて、無いと「プラグインのロード失敗」が出る。
  # dbus-launch(lightdmのセッションが使う)は、Leapではdbus-1-x11、Tumbleweedではdbus-1-daemonに入っている
  case "$ID" in *leap*) dbus=dbus-1-x11 ;; *) dbus=dbus-1-daemon ;; esac
  # 終了コードの100〜103は知らせるだけのもの(102は「再起動が要る」等)
  zypper --non-interactive install --no-recommends --auto-agree-with-licenses \
    git gcc-c++ make pkgconf-pkg-config ncurses-devel \
    sdl2-compat-devel SDL2_ttf-devel libSDL2-2_0-0 libSDL2_ttf-2_0-0 sudo bash xdg-utils python3 pciutils man glibc-locale \
    xorg-x11-server xinit xf86-input-libinput Mesa-dri xkeyboard-config setxkbmap xmodmap \
    xfce4-session xfwm4 xfdesktop xfce4-panel xfce4-settings thunar xfce4-terminal xfce4-screenshooter polkit-gnome \
    xfce4-power-manager xfce4-power-manager-plugin xfce4-notifyd lightdm lightdm-gtk-greeter $dbus \
    ipa-gothic-fonts vlgothic-fonts google-noto-sans-jp-fonts dejavu-fonts \
    fcitx5 fcitx5-mozc fcitx5-configtool fcitx5-gtk3 fcitx5-qt6 \
    groff-full mg info w3m unzip 7zip MozillaFirefox MozillaFirefox-translations-common \
    mpv pipewire pipewire-pulseaudio pipewire-alsa wireplumber pavucontrol xfce4-pulseaudio-plugin
  case $? in 0|100|101|102|103) ;; *) die "zypper install に失敗しました" ;; esac
elif [ "$distro" = arch ]; then
  pacman -Syu --needed --noconfirm base-devel git pkgconf sdl2-compat sdl2_ttf sudo bash xdg-utils python pciutils man-db \
    xorg-server xorg-xinit xfce4-session xfwm4 xfdesktop xfce4-panel xfce4-settings thunar xfce4-terminal \
    xfce4-screenshooter polkit-gnome lightdm lightdm-gtk-greeter \
    otf-ipafont noto-fonts-cjk ttf-dejavu fcitx5-im fcitx5-mozc \
    groff mg texinfo w3m unzip 7zip firefox \
    mpv pipewire pipewire-pulse pipewire-alsa wireplumber pavucontrol xfce4-pulseaudio-plugin ||
    die "pacman -Syu に失敗しました"
  # パスワードを聞く画面(gparted等)。Archのpolkit-gnomeは自動起動の設定を入れない
  agent=/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1
  conf=/etc/xdg/autostart/polkit-gnome-authentication-agent-1.desktop
  if [ -x "$agent" ] && [ ! -f "$conf" ]; then
    mkdir -p /etc/xdg/autostart
    printf '[Desktop Entry]\nType=Application\nName=PolicyKit Authentication Agent\nExec=%s\nNoDisplay=true\n' "$agent" > "$conf"
  fi
else
# Ubuntu Server (minimized)は、manのページ等を削ってある(usilicのMANやHELPのman表示で困る)。unminimizeで戻す。
if [ "$distro" = ubuntu ] && [ -f /etc/dpkg/dpkg.cfg.d/excludes ]; then
  if command -v unminimize >/dev/null 2>&1; then
    echo "minimizedのUbuntuなので、unminimizeで削られたものを戻します(数分)"
    yes | unminimize || die "unminimize に失敗しました"
  else
    apt-get update && apt-get install -y unminimize && yes | unminimize || die "unminimize に失敗しました"
  fi
fi
apt-get update || die "apt-get update に失敗しました"
# firefox: DebianはESR(firefox-esr)。Ubuntuのfirefoxはsnapを入れる中継ぎのパッケージ。
if [ "$distro" = debian ]; then firefox=firefox-esr; else firefox=firefox; fi
# build-essential: Ubuntu 26.04のものはuutils(coreutils-from-uutils)に依存し、U.shが入れたGNU版のcoreutilsを外してしまう。
# GNU版の時は、usilicのビルドに要るg++とmakeだけを入れる。
if dpkg-query -W -f='${Status}' coreutils-from-gnu 2>/dev/null | grep -q '^install ok installed$'; then
  compiler="g++ make"
else
  compiler=build-essential
fi
apt_install git $compiler pkg-config libncurses-dev libsdl2-dev libsdl2-ttf-dev sudo bash \
  xdg-utils python3 python3-venv pciutils locales man-db \
  xorg xfce4 xfce4-terminal xfce4-screenshooter lightdm lightdm-gtk-greeter dbus-x11 dbus-user-session \
  fonts-ipafont fonts-noto-cjk fonts-dejavu \
  fcitx5 fcitx5-mozc fcitx5-config-qt fcitx5-frontend-gtk3 \
  groff mg info w3m unzip \
  mpv pipewire pipewire-pulse pipewire-alsa wireplumber pavucontrol xfce4-pulseaudio-plugin ||
  die "apt-get install に失敗しました"
# 版によって名前が変わったり無くなったりするものは、1つずつ入れ、無くても止めない(後で手で入れる)。
# 7z: 以前のp7zip-fullは、新しい版では7zipへの中継ぎ(無い版もある)。usilicは7zを使う。
for p in "$firefox" fcitx5-frontend-qt6 fcitx5-frontend-qt5; do
  apt_install "$p" || echo "!!! $p を入れられませんでした(続けます)"
done
command -v 7z >/dev/null 2>&1 || apt_install p7zip-full || apt_install 7zip || echo "!!! 7z(p7zip-full・7zip)を入れられませんでした(続けます)"
fi  # Debian・Ubuntu

# ---------------------------------------------------------------- 2. GPU
say "2. GPUのドライバ"
if [ -z "$gpu" ]; then
  vendors=$(lspci -nn | awk '/(VGA|3D|Display)/ { if (match($0, /\[[0-9a-f]{4}:[0-9a-f]{4}\]/)) print substr($0, RSTART + 1, 4) }')
  case "$vendors" in
    *10de*) gpu=nvidia ;;
    *1002*) gpu=amd ;;
    *8086*) gpu=intel ;;
    *) gpu=none ;;
  esac
  echo "見つけたGPU: $(echo $vendors) → $gpu(違えば --gpu=… で指定し直す)"
fi
# Debianでnon-free(NVIDIAのドライバ)・non-free-firmware(AMD・Intelのファームウェア)を使えるようにする。
debian_components() {
  changed=no
  if [ -f /etc/apt/sources.list.d/debian.sources ]; then
    if grep -q '^Components:' /etc/apt/sources.list.d/debian.sources &&
       ! grep '^Components:' /etc/apt/sources.list.d/debian.sources | grep -q ' non-free\( \|$\)'; then
      sed -i 's/^Components:.*/Components: main contrib non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources
      changed=yes
    fi
  fi
  if [ -f /etc/apt/sources.list ] && grep -q '^deb .* main' /etc/apt/sources.list &&
     ! grep '^deb ' /etc/apt/sources.list | grep -q ' non-free\( \|$\)'; then
    sed -i '/^deb\(-src\)\? / s/ main.*$/ main contrib non-free non-free-firmware/' /etc/apt/sources.list
    changed=yes
  fi
  if [ "$changed" = yes ]; then
    echo "aptにcontrib・non-free・non-free-firmwareを足しました"
    apt-get update || die "apt-get update に失敗しました"
  fi
}
case "$distro" in fedora|arch|opensuse)
  [ "$gpu" = nvidia ] && echo "NVIDIAの純正のドライバは入れません(nouveauのまま。要るなら手で)"
  gpu=none ;;
esac
case "$gpu" in
  nvidia)
    if [ "$distro" = debian ]; then
      debian_components
      # nvidia-driverはカーネルのモジュールをDKMSでビルドするので、今のカーネルのヘッダが要る。
      apt_install "linux-headers-$(dpkg --print-architecture)" firmware-misc-nonfree || die "nvidia-driver を入れられません"
      # nvidia-driverは推奨(nvidia-persistenced・nvidia-settings・libnvidia-cfg1・libnvidia-egl-gbm1・CUDA・Vulkan等の17個)
      # 無しで入れる(-uの4GB-rescueのRESCUE_IMG_ONLYと同じ)。RTX 3050・Debian 13の8GB-rescue(-uのRAMDISKの土台、nvidia-drmの
      # fbdev=1)で、推奨ごと入れるとXorgが画面を調べる所(Platform probe)でnvidia_modesetのロックを待って回り続け、lightdmが
      # 黒いままだった。推奨を外すと出た(2026-12-31、ユーザーが確かめた)
      if ! dpkg-query -W -f='${Status}' nvidia-driver 2>/dev/null | grep -q '^install ok installed$'; then
        apt-get install -y --no-install-recommends nvidia-driver || die "nvidia-driver を入れられません"
      fi
      # 前に推奨ごと入れた時のnvidia-persistenced(GPUを使っていない間も初期化したままにする、計算用)は止める。上の8GB-rescueで、
      # 起動のたびに90秒で時間切れになっていた(2026-12-31)
      if systemctl is-enabled nvidia-persistenced >/dev/null 2>&1; then
        systemctl disable nvidia-persistenced && echo "nvidia-persistenced を止めました(デスクトップでは要らない)"
      fi
    else
      apt_install ubuntu-drivers-common || die "ubuntu-drivers-common を入れられません"
      if ! dpkg -l 'nvidia-driver-*' 2>/dev/null | grep -q '^ii'; then
        ubuntu-drivers install || die "ubuntu-drivers install に失敗しました"
      fi
    fi
    reboot_needed=yes
    ;;
  amd)
    [ "$distro" = debian ] && { debian_components; apt_install firmware-amd-graphics || die "firmware-amd-graphics を入れられません"; }
    ;;
  intel)
    [ "$distro" = debian ] && { debian_components; apt_install firmware-misc-nonfree || die "firmware-misc-nonfree を入れられません"; }
    ;;
  none) ;;
  *) die "--gpu は nvidia・amd・intel・none のどれか" ;;
esac
[ "$distro" = ubuntu ] && [ "$gpu" != nvidia ] && echo "Ubuntuはファームウェア(linux-firmware)が入っているので、何もしません"

# ---------------------------------------------------------------- 3. ロケール・lightdm・sudo・キーボード
say "3. 日本語のロケール・時刻、lightdm、sudo、キーボード"
if ! locale -a 2>/dev/null | grep -qi '^ja_JP\.utf-\?8$'; then
  if [ -f /etc/locale.gen ]; then
    sed -i 's/^# *\(ja_JP\.UTF-8 UTF-8\)/\1/' /etc/locale.gen
    grep -q '^ja_JP\.UTF-8 UTF-8' /etc/locale.gen || echo 'ja_JP.UTF-8 UTF-8' >> /etc/locale.gen
    locale-gen || die "locale-gen に失敗しました"
  else
    locale-gen ja_JP.UTF-8 || die "locale-gen に失敗しました"
  fi
fi
# システム全体の言語を日本語に(2026-11-19、直接のユーザー報告: BIOSで起動したDebianのインストーラは「Language:」に
# 日本語が無く、Englishで入れるとXfceのメニューもusilicのHELPも英語になった。~/.xprofileのLANGだけでは、
# lightdmとXfceのセッションの言語は/etc/default/localeのまま)。
if [ "$distro" = fedora ] || [ "$distro" = arch ] || [ "$distro" = opensuse ]; then
  if ! grep -q '^LANG="\{0,1\}ja_JP\.UTF-8' /etc/locale.conf 2>/dev/null; then
    localectl set-locale LANG=ja_JP.UTF-8 || die "localectl set-locale に失敗しました"
    echo "システムの言語を ja_JP.UTF-8 にしました(/etc/locale.conf)"
  fi
elif ! grep -q '^LANG=ja_JP\.UTF-8' /etc/default/locale 2>/dev/null; then
  update-locale LANG=ja_JP.UTF-8 || die "update-locale に失敗しました"
  echo "システムの言語を ja_JP.UTF-8 にしました(/etc/default/locale)"
fi
# 時刻を日本に(2026-11-19、直接のユーザー依頼"timedatectlをスクリプトに取り込んでほしい"。UbuntuのServer版と
# Englishで入れたDebianは協定世界時等のまま)。
if [ "$(timedatectl show -p Timezone --value 2>/dev/null)" != Asia/Tokyo ]; then
  timedatectl set-timezone Asia/Tokyo || die "timedatectl set-timezone に失敗しました"
  echo "時刻を日本(Asia/Tokyo)にしました"
fi
# 起動したらlightdmのログイン画面にする(SSHだけのインストールは文字の画面(multi-user.target)が既定)。
# --force: 前のディスプレイマネージャのリンクが残っていれば置き換える
systemctl enable --force lightdm >/dev/null 2>&1 || true
[ "$(systemctl get-default)" = graphical.target ] || systemctl set-default graphical.target
# sudo: Debianでrootのパスワードを設定すると、作ったユーザーはsudoグループに入っていない。videoはGPU、
# audioは無くても(systemd-logindが権限を渡すので)鳴るが、入れておいて害は無い。
for group in sudo video audio; do
  getent group "$group" >/dev/null || continue
  id -Gn "$user" | tr ' ' '\n' | grep -qx "$group" || usermod -aG "$group" "$user"
done
# キーボード: インストーラで日本語を選んでいれば/etc/default/keyboardのXKBLAYOUTがjp。X(lightdm・Xfce)と
# コンソールの両方がこれを読む。モデルをjp106にし、Caps LockとCtrlを入れ替える(--noswapcapsなら入れ替えない)。
keyboard=/etc/default/keyboard
if [ "$distro" = fedora ] || [ "$distro" = arch ] || [ "$distro" = opensuse ]; then
  if LC_ALL=C localectl status | grep -Eq '(X11 Layout|VC Keymap): *jp'; then
    options=""
    [ "$swapcaps" = yes ] && options=ctrl:swapcaps
    localectl --no-convert set-x11-keymap jp jp106 "" "$options" &&
      echo "キーボード: jp jp106 $options(/etc/X11/xorg.conf.d/00-keyboard.conf)"
  else
    echo "キーボードのレイアウトがjpではないので、キーボードは設定しません"
  fi
elif [ -f "$keyboard" ] && grep -q '^XKBLAYOUT="jp"' "$keyboard"; then
  sed -i 's/^XKBMODEL=.*/XKBMODEL="jp106"/' "$keyboard"
  grep -q '^XKBOPTIONS=' "$keyboard" || echo 'XKBOPTIONS=""' >> "$keyboard"
  if [ "$swapcaps" = yes ]; then
    grep -q 'ctrl:swapcaps' "$keyboard" || sed -i 's/^XKBOPTIONS="\(.*\)"/XKBOPTIONS="\1,ctrl:swapcaps"/; s/^XKBOPTIONS=",/XKBOPTIONS="/' "$keyboard"
  fi
  echo "キーボード: $(grep -E '^XKB(MODEL|LAYOUT|OPTIONS)=' "$keyboard" | tr '\n' ' ')($keyboard)"
else
  echo "/etc/default/keyboard のレイアウトがjpではないので、キーボードは設定しません"
fi
# 名前解決(2026-11-17、直接のユーザー報告: Ubuntuでは`mpi`等のホスト名が引けずIPアドレスを打つしかなかった)。
# DebianはDHCPのドメインが/etc/resolv.confのdomainに入るが、UbuntuのServer版のsystemd-networkdはDHCPの
# ドメインを使わない(resolv.confがsearch .)。networkd全体の既定を使う方へ変える(次の起動から)。
if [ "$distro" = ubuntu ] && systemctl is-enabled systemd-networkd >/dev/null 2>&1; then
  conf=/etc/systemd/networkd.conf.d/usilic.conf
  if [ ! -f "$conf" ]; then
    mkdir -p "$(dirname "$conf")"
    printf '[DHCPv4]\nUseDomains=yes\n\n[DHCPv6]\nUseDomains=yes\n' > "$conf"
    echo "DHCPのドメインで名前を引くようにしました($conf、再起動の後から)"
  fi
fi

# ---------------------------------------------------------------- 4. ユーザーの設定とusilic
say "4. $user の設定とusilicのビルド"
su - "$user" -c 'sh -s' <<'EOF' || die "usilicのビルドに失敗しました"
set -e
line='PATH=$HOME/.local/bin:$PATH; export PATH'
for rc in .profile .bashrc; do
  grep -qxF "$line" "$HOME/$rc" 2>/dev/null || echo "$line" >> "$HOME/$rc"
done
if [ -f "$HOME/.bash_profile" ]; then grep -qxF "$line" "$HOME/.bash_profile" || echo "$line" >> "$HOME/.bash_profile"; fi
# 有無はファイルではなく中身で見る(src/U.shが先にCtrlとCaps Lockの入れ替えだけの~/.xprofileを作ることがある)。
if ! grep -q 'GTK_IM_MODULE' "$HOME/.xprofile" 2>/dev/null; then
  cat >> "$HOME/.xprofile" <<'XPROFILE'
export LANG=ja_JP.UTF-8
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
XPROFILE
fi
# Fcitx 5を、Xfceにログインした時に起動する(2026-11-17、直接のユーザー報告: Debian・Ubuntuとも最初のログインで
# 「DBusがFcitxと接続できませんでした」。パッケージは自動起動をim-configに任せていて、Xfceでは起動しなかった)。
app=/usr/share/applications/org.fcitx.Fcitx5.desktop
if [ -f "$app" ] && [ ! -f "$HOME/.config/autostart/org.fcitx.Fcitx5.desktop" ]; then
  mkdir -p "$HOME/.config/autostart"
  cp "$app" "$HOME/.config/autostart/"
fi
# Fcitx 5の入力メソッドにMozcを入れておく(2026-11-19、直接のユーザー報告: Englishで入れると、Fcitx 5の設定で
# Mozcを右の一覧から左へ移さないと使えなかった。日本語のロケールで初めて起動した時だけ自動で入る)。
profile="$HOME/.config/fcitx5/profile"
if [ ! -f "$profile" ]; then
  if grep -q '^XKBLAYOUT="jp"' /etc/default/keyboard 2>/dev/null ||
     LC_ALL=C localectl status 2>/dev/null | grep -q 'X11 Layout: *jp'; then layout=jp; else layout=us; fi
  mkdir -p "$(dirname "$profile")"
  printf '[Groups/0]\nName=Default\nDefault Layout=%s\nDefaultIM=mozc\n\n[Groups/0/Items/0]\nName=keyboard-%s\nLayout=\n\n[Groups/0/Items/1]\nName=mozc\nLayout=\n\n[GroupOrder]\n0=Default\n' \
    "$layout" "$layout" > "$profile"
fi
cd "$HOME/git/usilic/src/cpp"
make usilic
make install
# 2026-11-30、直接のユーザー報告(NONE-KERNELのUbuntu: usilicはアクセサリーにあって起動もできるが、最初からは出ていない):
# FreeBSD(tools/setup-freebsd.sh)と同じく、Xfceにログインしたらusilicを自動で開く。メニューと同じランチャー
# (make installが置く)をautostartへ写す(既にあれば触らない、消せば止まる)。U.shの-dのホストは-dが写す
app="$HOME/.local/share/applications/usilic.desktop"
if [ -f "$app" ] && [ ! -f "$HOME/.config/autostart/usilic.desktop" ]; then
  mkdir -p "$HOME/.config/autostart"
  cp "$app" "$HOME/.config/autostart/"
fi
EOF

# NVIDIAはウィンドウの合成表示を切っておく(FreeBSDで画面が固まったことがある、docs/BUILD.mdのFreeBSDの注意点)。
if [ "$gpu" = nvidia ]; then
  xfwm="$home/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml"
  if [ ! -f "$xfwm" ]; then
    su - "$user" -c "mkdir -p '$(dirname "$xfwm")' && cat > '$xfwm'" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="use_compositing" type="bool" value="false"/>
  </property>
</channel>
EOF
  fi
fi

say "終わりました"
if [ -n "$ramdisk_gb" ]; then
  # RAMDISKでは、nvidiaは土台が既に使っている(nouveauは止めてある)。rebootすると入れたものは消えて${ramdisk_gb}GB-baseに戻る
  if [ -n "$save" ]; then
    say "保存: . U -s $save"
    if sh /usr/local/bin/U -s "$save"; then
      echo "保存しました。reboot すると ${ramdisk_gb}GB-$save で起動します(GRUBの一覧で選ぶ)。"
    fi
    echo "保存できていない時は、/opt/U.log_$(date +%Y-%m-%d) を見てください(同じ名前が既にある時は . U -s $save . で上書き)。"
  else
    echo "!!! RAMDISK(${ramdisk_gb}GB)の上なので、このまま reboot すると入れたものは消えます(${ramdisk_gb}GB-baseに戻る)。"
    echo "!!! 先に保存してください: . U -s rescue (${ramdisk_gb}GB-rescue.img。既にあれば . U -s rescue . で上書き、別の名前なら . U -s 名前)"
    echo "!!! (次からは --save を付けると、ここで保存まで行います)"
  fi
elif [ "${reboot_needed:-no}" = yes ]; then
  echo "NVIDIAのドライバを入れたので、必ず reboot してください(nouveauから切り替わるのは再起動の時)。"
  echo "UEFIのセキュアブートが有効だと、ドライバの署名の登録(MOK)を再起動の時に聞かれます(docs/BUILD.mdの注意点)。"
fi
if [ -n "$ramdisk_gb" ]; then
  echo "保存してから reboot し、Xfceに $user でログインしてください。"
else
  echo "reboot して、Xfceに $user でログインしてください。"
fi
echo "その後: アプリケーション → 設定 → Fcitx 5 の設定 でMozcがあることを確かめ、"
echo "        usilic はログインすると自動で開きます(閉じた後は アプリケーション → アクセサリー → usilic、docs/BUILD.mdの5.・6.)。"
echo "音声: パネルに音量のアイコンが無ければ、パネルを右クリック → パネル → 新しいアイテムの追加 → PulseAudio プラグイン。出力先(内蔵・HDMI)は"
echo "      そのプラグインかpavucontrolで切り換える。HDMIが出ない時は pavucontrol の「設定」でカードの構成を変える。"
if [ -n "$ramdisk_gb" ]; then
  echo "記録: $LOG(RAMDISKの上なので、保存したイメージの中にだけ残る。保存の後の行は入らない)"
else
  echo "記録: $LOG"
fi
