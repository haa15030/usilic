#!/bin/sh
# setup-freebsd.sh ユーザー名 [--gpu=nvidia|amd|radeon|intel|none] [--noswapcaps]
#
# FreeBSDにusilicを入れる手順(docs/BUILD.mdのFreeBSDの節の2.〜8.)を、rootで一度に実行する(2026-11-07、
# 直接のユーザー提案"ユーザーとrootとで実行する手順をまとめたシェルスクリプトを作るのはどう？　一発実行で終わり")。
#
# 使い方(インストーラが終わって再起動し、rootでログインした所から。sshでつないでもよい):
#   env IGNORE_OSVERSION=yes pkg bootstrap -y && env IGNORE_OSVERSION=yes pkg install -y git
#   su ユーザー名 -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'
#   sh ~ユーザー名/git/usilic/tools/setup-freebsd.sh ユーザー名
# 終わったら reboot し、Xfceにログインして、Fcitx5の設定でMozcを確かめ(docs/BUILD.mdの9.)、usilicを起動する。
#
# することと順番:
#   1. パッケージ(X11・Xfce・lightdm・firefox・日本語フォント・fcitx5・usilicのビルドと最初の起動に要るもの、
#      mpvと音声(pulseaudio・音量の調整・既定の装置を選ぶdsbmixer))
#   2. GPUのドライバ(pciconf -lvで見分ける。--gpuで指定もできる)。kldloadで読み込めるか試し、drm-kmodが
#      今のカーネルと版が合わなければ(「version mismatch」)、/usr/srcに合わせてportsからビルドしてpkg lockする
#   3. dbus・lightdmの起動、sudo(wheel)、ユーザーをwheel・videoへ、キーボード(コンソールがjpならjp106)
#   4. 日本語入力に対応したSDL2をportsからビルドしてpkg lockする(時間がかかる)
#   5. ユーザーの設定(~/.xprofile、~/.profile・~/.bashrcのPATH)と、usilicのビルド・インストール
# どの段も、済んでいるものは飛ばすので、途中で止まったらもう一度実行すれば続きから進む。
# 出力は画面と /var/log/usilic-setup.log の両方に残す。

set -u

LOG=/var/log/usilic-setup.log
if [ -z "${USILIC_SETUP_LOGGED:-}" ]; then
  status_file=$(mktemp -t usilic-setup)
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

[ "$(uname -s)" = FreeBSD ] || die "FreeBSD専用です"
[ "$(id -u)" -eq 0 ] || die "rootで実行してください(su -)"

user=""
gpu=""
swapcaps=yes
for arg in "$@"; do
  case "$arg" in
    --gpu=*) gpu=${arg#--gpu=} ;;
    --noswapcaps) swapcaps=no ;;
    -*) die "知らないオプション: $arg" ;;
    *) user=$arg ;;
  esac
done
[ -n "$user" ] || die "使い方: sh setup-freebsd.sh ユーザー名 [--gpu=nvidia|amd|radeon|intel|none] [--noswapcaps]"
id "$user" >/dev/null 2>&1 || die "ユーザーがありません: $user"
home=$(pw usershow "$user" | cut -d: -f9)
repo="$home/git/usilic"
[ -d "$repo/src/cpp" ] || die "リポジトリがありません: $repo(先に git clone してください)"

export ASSUME_ALWAYS_YES=yes  # pkgの確認を省く(make install-missing-packagesの中のpkgも)
# CURRENTでは、pkgのパッケージが今のuserlandより新しい版向け(例: 1600030と1600029)のことがよくあり、
# pkgは「Newer FreeBSD version for package」で止まって[y/N]を聞く(-yやASSUME_ALWAYS_YESでも聞く。2026-11-08、
# RTX3050のマシンのpkg bootstrapで実際に)。userlandのプログラムはこの程度のずれなら動くので、確認を省く。
# カーネルモジュール(.ko)は版がずれると読み込めないので、それは2.でportsからビルドし直す。
export IGNORE_OSVERSION=yes

# ---------------------------------------------------------------- 1. パッケージ
say "1. パッケージ"
# 入っていないものだけを入れる(入っているものも渡すと、後の段でpkg lockしたsdl2やドライバ・ファームウェアを
# 入れ直そうとして「is locked and may not be modified」で止まる。2026-11-07、再実行で実際に)。
# リポジトリに無い名前(portsの改名・整理で消えたもの。2026-12-10、ja-fcitx5-mozc3が無くなっていて
# pkg install全体が止まった)は、末尾の数字を外した名前で似たものを探し、入れるかどうかを聞く。
# 見つからない・入れないと答えたものは not_installed に残して、ほかは先へ進める(最後に一覧を出す)。
not_installed=""
ask_tty() {  # ask_tty 問い → 答えを $answer に。端末が無ければ空
  answer=""
  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    printf '%s' "$1" > /dev/tty
    read -r answer < /dev/tty || answer=""
  fi
}
pkg_substitute() {  # pkg_substitute 名前 → 入れる名前を $sub に(無ければ空)
  sub=""
  base=$(printf '%s' "$1" | sed 's/[0-9]*$//')
  cands=$(pkg rquery -x '%n' "^${base}[0-9]*\$" 2>/dev/null | grep -vx "$1" | sort -u)
  if [ -z "$cands" ]; then
    echo "*** 「$1」はリポジトリにありません(似た名前も見つかりません)。"
    return
  fi
  n=$(printf '%s\n' "$cands" | wc -l | tr -d ' ')
  if [ "$n" -eq 1 ]; then
    ask_tty "「$1」はリポジトリにありません。代わりに「${cands}」が見つかりました。インストールしますか(y/N)? "
    case "$answer" in [yY]*) sub=$cands ;; esac
  else
    echo "「$1」はリポジトリにありません。似た名前:"
    printf '%s\n' "$cands" | awk '{ printf "  %d. %s\n", NR, $0 }'
    ask_tty "どれをインストールしますか(番号、空ならインストールしない)? "
    case "$answer" in
      ''|*[!0-9]*) ;;
      *) sub=$(printf '%s\n' "$cands" | sed -n "${answer}p") ;;
    esac
  fi
}
pkg_install() {
  missing=""
  for p in "$@"; do
    pkg info -e "$p" && continue
    if [ -z "$(pkg rquery '%n' "$p" 2>/dev/null)" ]; then
      pkg_substitute "$p"
      if [ -z "$sub" ]; then
        not_installed="$not_installed $p"
        continue
      fi
      pkg info -e "$sub" && continue
      p=$sub
    fi
    missing="$missing $p"
  done
  [ -z "$missing" ] || pkg install -y $missing
}
pkg update -q
pkg_install git gmake pkgconf sudo bash sdl2 sdl2_ttf xfce4-screenshooter-plugin firefox xdg-utils python3 \
  xorg xfce lightdm lightdm-gtk-greeter ja-font-ipa dejavu noto-jp \
  fcitx5 fcitx5-configtool fcitx5-gtk3 fcitx5-qt6 ja-fcitx5-mozc \
  groff mg texinfo 7-zip w3m \
  mpv pulseaudio pavucontrol xfce4-pulseaudio-plugin dsbmixer || die "pkg install に失敗しました"

# ---------------------------------------------------------------- 2. GPU
say "2. GPUのドライバ"
if [ -z "$gpu" ]; then
  vendors=$(pciconf -l | awk '/class=0x03/ { for (i = 1; i <= NF; i++) if ($i ~ /^vendor=/) print substr($i, 8) }')
  case "$vendors" in
    *0x10de*) gpu=nvidia ;;
    *0x1002*) gpu=amd ;;
    *0x8086*) gpu=intel ;;
    *) gpu=none ;;
  esac
  echo "見つけたGPU: ${vendors:-なし} → $gpu(違えば --gpu=… で指定し直す)"
fi
case "$gpu" in
  nvidia) module=nvidia-modeset ;;
  amd) module=amdgpu ;;
  radeon) module=radeonkms ;;  # AMDのHD 7000番台以前
  intel) module=i915kms ;;
  none) module="" ;;
  *) die "--gpu は nvidia・amd・radeon・intel・none のどれか" ;;
esac

# .koを入れたポートを/usr/srcに合わせてビルドし直し、pkg lockする(pkgの.koが今のカーネルより新しい版向けの時)。
# ドライバ(AMD・Intelはdrm-612-kmod等、NVIDIAはnvidia-kmod等)も、ファームウェア(gpu-firmware-amd-kmod-polaris10等)も、
# どのポートかは.koを入れたパッケージから調べる。既にlockしてあれば(前にビルドし直した)何もしない。
build_kmod_from_ports() {
  ko=$1
  pkgname=$(pkg which -q "$ko")
  [ -n "$pkgname" ] || die "$ko を入れたパッケージが分かりません(pkg which $ko)"
  build_pkg_from_ports "$(pkg query %n "$pkgname")"
}

# パッケージ名のポートを/usr/srcに合わせてビルドし直し、pkg lockする。
build_pkg_from_ports() {
  name=$1
  pkgname=$name
  if [ "$(pkg query %k "$name")" = 1 ]; then
    echo "$name はビルドし直してlock済みです"
    return 0
  fi
  origin=$(pkg query %o "$pkgname")
  flavor=$(pkg annotate -Sq "$name" flavor 2>/dev/null)
  [ -f /usr/src/sys/sys/param.h ] ||
    die "/usr/src がありません。インストーラのDistribution Selectでsrcを選んで入れ直すか、カーネルと同じ版のソースを置いてください"
  kernel=$(sysctl -n kern.osreldate)
  src=$(awk '/^#define __FreeBSD_version/ { print $3 }' /usr/src/sys/sys/param.h)
  [ "$kernel" = "$src" ] || die "/usr/src の版($src)がカーネル($kernel)と違います。カーネルと同じ版のソースが要ります"
  ensure_ports
  echo "$name($origin${flavor:+、FLAVOR=$flavor})をportsからビルドします(カーネル $kernel 向け)"
  (cd "/usr/ports/$origin" && make BATCH=yes ${flavor:+FLAVOR=$flavor} install-missing-packages &&
    make BATCH=yes ${flavor:+FLAVOR=$flavor} reinstall clean) || die "$name のビルドに失敗しました"
  pkg lock -y "$name"
  rebuilt=yes
}

ensure_ports() {
  if [ ! -d /usr/ports/.git ]; then
    say "portsを取ってくる(数分)"
    git clone --depth 1 https://git.FreeBSD.org/ports.git /usr/ports || die "portsを取ってこられません"
  fi
}

# 別のマシンへディスクを付け替えた時(2026-11-13、RTX3050のマシンで入れたディスクをi5-4570Sに付けてXが起動しなかった):
# 前のGPUのモジュールをkld_listから外し、NVIDIAのxorg.conf(nvidia-xconfigが作ったもの)をよける(戻す時のために残す)。
for m in nvidia-modeset amdgpu radeonkms i915kms; do
  [ "$m" = "$module" ] && continue
  if sysrc -n kld_list 2>/dev/null | tr ' ' '\n' | grep -qx "$m"; then
    sysrc kld_list-="$m"
    echo "kld_listから前のGPUの $m を外しました"
  fi
done
if [ "$gpu" != nvidia ] && [ -f /etc/X11/xorg.conf ] && grep -q '"nvidia"' /etc/X11/xorg.conf; then
  mv /etc/X11/xorg.conf /etc/X11/xorg.conf.nvidia
  echo "NVIDIAの /etc/X11/xorg.conf を /etc/X11/xorg.conf.nvidia へよけました"
fi

rebuilt=no
if [ -n "$module" ]; then
  if [ "$gpu" = nvidia ]; then
    pkg_install nvidia-driver nvidia-xconfig || die "nvidia-driver を入れられません"
  else
    pkg_install drm-kmod || die "drm-kmod を入れられません"
  fi
  sysrc -n kld_list 2>/dev/null | tr ' ' '\n' | grep -qx "$module" || sysrc kld_list+="$module"
  if ! kldstat -n "$module" >/dev/null 2>&1; then
    if ! kldload "$module"; then
      if dmesg | tail -20 | grep -q "version mismatch"; then
        build_kmod_from_ports "/boot/modules/$module.ko"
        kldload "$module" || die "ビルドし直しても $module を読み込めません(dmesg | tail を見てください)"
      else
        die "$module を読み込めません(dmesg | tail を見てください)"
      fi
    fi
  fi
  echo "$module を読み込みました"
  # ドライバが読み込んだファームウェア(AMDのgpu-firmware-amd-kmod-polaris10等)の.koも、版がずれていると読めない。
  # ドライバは途中で止まるが/dev/dri/card0は残るので、dmesgで見つける(2026-11-07、RX580で実際に)。
  for ko in $(dmesg | sed -n 's/^KLD \(.*\.ko\): depends on kernel - not available or version mismatch$/\1/p' | sort -u); do
    build_kmod_from_ports "/boot/modules/$ko"
  done
  # NVIDIAは、Xが使うドライバ本体(nvidia-driver)とカーネルモジュール(nvidia-kmod)の版が同じでないと、
  # Xorgが「NVRM: API mismatch」で止まる。portsのnvidia-kmodはpkgより新しいことがある(2026-11-08、RTX3050で
  # portsのnvidia-kmodが620.70.06、pkgのnvidia-driverが595.112.07だった)ので、ずれていればnvidia-driverも
  # 同じportsからビルドし直す(nvidia-kmodの版の末尾の.1600029等はカーネルの版なので比べない)。
  if [ "$gpu" = nvidia ]; then
    nvver() { pkg query %v "$1" | sed 's/[_,].*//' | cut -d. -f1-3; }
    kv=$(nvver nvidia-kmod)
    dv=$(nvver nvidia-driver)
    if [ -n "$kv" ] && [ "$kv" != "$dv" ]; then
      echo "nvidia-kmod($kv)とnvidia-driver($dv)の版が違うので、nvidia-driverもportsからビルドします"
      pkg unlock -y nvidia-driver >/dev/null 2>&1
      build_pkg_from_ports nvidia-driver
      [ "$(nvver nvidia-driver)" = "$kv" ] ||
        die "nvidia-driverをビルドし直しましたが、まだnvidia-kmod($kv)と版が違います($(nvver nvidia-driver))"
    fi
  fi
  [ "$rebuilt" = yes ] && reboot_needed=yes
  if [ "$gpu" = nvidia ] && [ ! -f /etc/X11/xorg.conf ]; then
    nvidia-xconfig || die "nvidia-xconfig に失敗しました"
  fi
  if [ "$gpu" != nvidia ] && [ ! -e /dev/dri/card0 ]; then
    die "/dev/dri/card0 がありません(ドライバが働いていません。dmesg | tail を見てください)"
  fi
fi
# GPUのドライバの無い時(仮想マシン等)、UEFIで起動しているとXは自分ではscfb(UEFIの画面をそのまま使う)を選べず
# 「Cannot run in framebuffer mode」で止まるので、装置の場所を書いて指定する(2026-12-15、VirtualBoxで実際に)。
gpuconf=/usr/local/etc/X11/xorg.conf.d/gpu.conf
if [ "$gpu" = none ] && [ "$(sysctl -n machdep.bootmethod 2>/dev/null)" = UEFI ] && [ ! -f "$gpuconf" ]; then
  bus=$(pciconf -l | sed -n 's/^vgapci[0-9]*@pci[0-9]*:\([0-9]*:[0-9]*:[0-9]*\):.*/\1/p' | head -1)
  if [ -n "$bus" ]; then
    mkdir -p "${gpuconf%/*}"
    printf 'Section "Device"\n    Identifier "gpu"\n    Driver "scfb"\n    BusID "PCI:%s"\nEndSection\n' "$bus" > "$gpuconf"
    echo "Xがscfbを使うように $gpuconf を作りました(PCI:$bus)"
  fi
elif [ "$gpu" != none ] && grep -q '"scfb"' "$gpuconf" 2>/dev/null; then
  rm -f "$gpuconf"  # GPUのあるマシンへ付け替えた時
fi

# ---------------------------------------------------------------- 3. 起動するもの・sudo・キーボード
say "3. dbus・lightdm・音声、sudo、キーボード"
sysrc dbus_enable=YES lightdm_enable=YES
# LAN: インストーラはifconfig_rge0="DHCP"のようにインターフェースの名前で書くので、別のマシン(em0等)へディスクを
# 付け替えるとつながらない(2026-11-13)。名前ごとの設定の無いインターフェースもDHCPにする。
[ -n "$(sysrc -n ifconfig_DEFAULT 2>/dev/null)" ] || sysrc ifconfig_DEFAULT="DHCP"
# 音声: サウンドカードのドライバ(HDA=マザーボード・HDMI、uaudio=USB)を起動時に読み込む。
# カーネルに組み込み済みならkldloadは失敗するが、それでよい。
sysrc -f /boot/loader.conf snd_hda_load=YES snd_uaudio_load=YES
kldload -n snd_hda 2>/dev/null; kldload -n snd_uaudio 2>/dev/null
mkdir -p /usr/local/etc/sudoers.d
if [ ! -f /usr/local/etc/sudoers.d/wheel ]; then
  echo '%wheel ALL=(ALL:ALL) ALL' > /usr/local/etc/sudoers.d/wheel
  chmod 440 /usr/local/etc/sudoers.d/wheel
fi
# audio: 16-CURRENTでは/dev/dsp*・/dev/mixer*がroot:audioの0660で、入っていないとmpvが「Permission denied」で
# 音を出せない(2026-11-08、RTX3050のマシンで実際に)。audioグループの無い版(以前の0666)では飛ばす。
for group in wheel video operator audio; do
  pw groupshow "$group" >/dev/null 2>&1 || continue
  id -Gn "$user" | tr ' ' '\n' | grep -qx "$group" || pw groupmod "$group" -m "$user"
done
keyboard=/usr/local/etc/X11/xorg.conf.d/keyboard.conf
if [ ! -f "$keyboard" ]; then
  case "$(sysrc -n keymap 2>/dev/null)" in
    jp*)
      mkdir -p /usr/local/etc/X11/xorg.conf.d
      {
        echo 'Section "InputClass"'
        echo 'Identifier "keyboard"'
        echo 'MatchIsKeyboard "on"'
        echo 'Option "XkbModel" "jp106"'
        echo 'Option "XkbLayout" "jp"'
        [ "$swapcaps" = yes ] && echo 'Option "XkbOptions" "ctrl:swapcaps"'
        echo 'EndSection'
      } > "$keyboard"
      echo "Xのキーボードをjp106にしました($keyboard、Caps LockとCtrlの入れ替え: $swapcaps)"
      ;;
    *) echo "コンソールのキーマップがjpではないので、Xのキーボードは設定しません" ;;
  esac
fi

# ---------------------------------------------------------------- 4. SDL2(日本語入力)
say "4. 日本語入力に対応したSDL2"
sdl_ok() { pkg query '%Ok=%Ov' sdl2 | grep -q '^DBUS=on$' && pkg query '%Ok=%Ov' sdl2 | grep -q '^FCITX=on$'; }
if sdl_ok; then
  echo "済んでいます(DBUS=on、FCITX=on)"
else
  grep -q '^devel_sdl20_SET+=DBUS FCITX' /etc/make.conf 2>/dev/null || echo 'devel_sdl20_SET+=DBUS FCITX' >> /etc/make.conf
  ensure_ports
  pkg unlock -y sdl2 >/dev/null 2>&1
  (cd /usr/ports/devel/sdl20 && make BATCH=yes rmconfig && make BATCH=yes install-missing-packages &&
    make BATCH=yes reinstall clean) || die "SDL2のビルドに失敗しました"
  sdl_ok || die "SDL2をビルドしましたが、DBUS・FCITXがonになっていません(pkg query '%Ok=%Ov' sdl2)"
  pkg lock -y sdl2
fi

# ---------------------------------------------------------------- 5. ユーザーの設定とusilic
say "5. $user の設定とusilicのビルド"
su - "$user" -c 'sh -s' <<'EOF' || die "usilicのビルドに失敗しました"
set -e
line='PATH=$HOME/.local/bin:$PATH; export PATH'
for rc in .profile .bashrc; do
  grep -qxF "$line" "$HOME/$rc" 2>/dev/null || echo "$line" >> "$HOME/$rc"
done
if [ -f "$HOME/.bash_profile" ]; then grep -qxF "$line" "$HOME/.bash_profile" || echo "$line" >> "$HOME/.bash_profile"; fi
if [ ! -f "$HOME/.xprofile" ]; then
  cat > "$HOME/.xprofile" <<'XPROFILE'
export LANG=ja_JP.UTF-8
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
XPROFILE
fi
cd "$HOME/git/usilic/src/cpp"
gmake usilic
gmake install
# 2026-11-28、直接のユーザー依頼("Linuxはそうなってるのでこちらもそうして"): Xfceにログインしたらusilicを自動で開く。
# メニューと同じランチャー(gmake installが置く)をautostartへ写す(既にあれば触らない、消せば止まる)。
app="$HOME/.local/share/applications/usilic.desktop"
if [ -f "$app" ] && [ ! -f "$HOME/.config/autostart/usilic.desktop" ]; then
  mkdir -p "$HOME/.config/autostart"
  cp "$app" "$HOME/.config/autostart/"
fi
EOF

# IntelのiGPU(i5-4570SのHaswellで確認)では、GTK4のアプリ(pavucontrol等)がGPUで描こうとして、drm-kmod(linuxkpi)の
# 「lkpi_vmf_insert_pfn_prot_locked: page rename failed: page is mapped」を繰り返し、kill -9でも止まらなくなる
# (2026-11-13)。GTK4をGPUを使わずに描かせる。
if [ "$gpu" = intel ]; then
  su - "$user" -c 'grep -qx "export GSK_RENDERER=cairo" ~/.xprofile || echo "export GSK_RENDERER=cairo" >> ~/.xprofile'
fi

# NVIDIAはウィンドウの合成表示を切っておく(有効のままだと画面が固まることがある、docs/BUILD.mdの注意点)。
# Xfceがまだ一度も起動していないので、xfconf-queryの代わりに設定ファイルを置く(既にあれば触らない)。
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
if [ -n "$not_installed" ]; then
  echo "入らなかったパッケージ:$not_installed(名前が変わったかもしれません。pkg search で探して、pkg install で入れてください)"
fi
if [ "${reboot_needed:-no}" = yes ]; then
  echo "ドライバかファームウェアをビルドし直したので、必ず reboot してください(読み込み直しは再起動の時)。"
fi
echo "reboot して、Xfceに $user でログインしてください。"
echo "その後: アプリケーション → 設定 → Fcitx5 設定 でMozcがあることを確かめ、"
echo "        usilic はログインすると自動で開きます(閉じた後は アプリケーション → アクセサリー → usilic、docs/BUILD.mdの9.・10.)。"
echo "音が出ない時: cat /dev/sndstat で出力先(pcmN)を見て、sysctl hw.snd.default_unit=N(docs/BUILD.mdの注意点)。"
echo "              パッケージのmpvはOSSにだけ出すので、PulseAudio(パネル・pavucontrol)の出力先の切り換えは効かない。"
echo "              mpvが「Permission denied」なら、$user が audio グループに入っているか(ログインし直すと効く)。"
echo "記録: $LOG"
