# --- 基本設定
# DEBIAN区画（SSD 等のルート）を RAMDISK でマウントする /mnt/$DEBIAN と、STRAGE のイメージ等の置き場所（STRAGE/img.$DEBIAN）の名前。
# Ubuntu は ubuntu（Debian と Ubuntu で同じ STRAGE を使っても、?GB-名前.img 等を取り違えない。Debian の土台で Ubuntu の
# イメージを展開すると、画面が真っ暗なままだった）。LiveUSB稼働想定なら「vbox」非推奨
readonly DEBIAN=`grep -qx 'ID=ubuntu' /etc/os-release 2>/dev/null && echo ubuntu || (grep -qx 'ID=arch' /etc/os-release 2>/dev/null && echo arch) || (grep -qx 'ID=fedora' /etc/os-release 2>/dev/null && echo fedora) || (grep -q '^ID="*opensuse' /etc/os-release 2>/dev/null && echo opensuse) || echo debian`
readonly USR=`awk -F: '$3 >= 1000 && $3 < 60000 && $6 ~ "^/home/" {print $1; exit}' /etc/passwd` # インストーラで作ったユーザー（/home の最初の一般ユーザー）
SH=bash	# U.sh デフォルト実行シェル

# --- make_usb（-m）で作るUSBのルート区画の大きさ（GiB）
# 16GBのUSBメモリ（実際は14.4〜14.9GiB）に収まるよう14。USBが小さければ、残り全部をルートにしてSTRAGE区画は作らない
readonly ROOT_GB=14

# --- -u（Debian、NONE-KERNEL）で RESCUE_GB のカーネルに続けて作るカーネル（GB）。STRAGEが要る
# 4GB-rescue.img と usilic のビルド環境より先に作り、RAM-*+??gb-base.gz が収まるかを見る。作らないなら ""
readonly EXTRA_GB=8

# --- -u で tools/setup-debian.sh に渡すオプション（rescue-USBは色々な機械で使うので、GPUのドライバは入れない）
readonly SETUP_OPT="--gpu=none"

# --- -u で usilic をビルドした後に外す、ビルドにだけ要るパッケージ（4GBのRAMDISKに収めるため）
# usilicが使うライブラリ（libSDL2等）は残す。rescue上でもビルドするなら ""
RESCUE_DEV_PURGE="build-essential pkg-config libncurses-dev libsdl2-dev libsdl2-ttf-dev"

# --- -s・-u のイメージ（?GB-*.img）に入れないもの（/ からの相対、* 可）
# usilic は ~/.local に入っていて、rescue ではビルドしないのでリポジトリ（.git とビルドの中間ファイルで1GB近く）は要らない
readonly IMG_EXCLUDE="home/*/git/usilic home/*/.cache"
# ?GB-rescue.img に入れないもの（2026-11-27）。/usr/src は dkms の元（nvidia-*）と linux-headers、gsp_* は nvidia の GSP の
# firmware（どちらも RAM の土台の側で、展開の前に nvidia を読み込む時に使い終わっている）。入れると Debian 13 の 4GB-rescue が
# 4GB の RAMDISK を 231224KB 超え、起動の時の展開で場所が尽きて止まった
# U-nouveau.conf: rescue は nouveau で描く（rescue-USB を別のマシンで使っても同じ）
# 2026-11-30、直接のユーザー判断で gcc（rescue では dkms 等を組み立てない）と nvidia・amdgpu・radeon の firmware も外す。ZFS が
# 入って Debian 13 の 4GB-rescue の / の空きが 58M（RAMDISK_MARGIN_KB どおり）しか無かった
# 2026-12-01、直接のユーザー判断で /usr/share/doc（126M）と /usr/share/help（3.1M）も外す（「help関連はNONE-KERNELで見れる」）。
# nvidia で描く 4GB-rescue（RESCUE_NVIDIA）に firefox-esr を入れると / の空きが 26M で、RAMDISK_MARGIN_KB に足りなかった。
# /usr/share/man は usilic の MAN が使うので残す。まだ足りなければ /usr/share/locale の ja・en 以外（251M）が次の候補
readonly RESCUE_EXCLUDE="usr/src/* usr/lib/firmware/nvidia/* usr/lib/firmware/amdgpu/* usr/lib/firmware/radeon/* usr/lib/gcc/* usr/libexec/gcc/* etc/modprobe.d/U-nouveau.conf usr/share/doc/* usr/share/help/*"
# ?GB-rescue.img で、RESCUE_EXCLUDE で外した中身の代わりに DEBIAN 区画（$MNT_DEBIAN）の同じ所へのシムリンクにするもの（2026-12-01、
# 直接のユーザー提案: 「/mnt/debianをマウントすれば読める」）。rescue の apt（dpkg）がリンクの先（SSD の root）へ書かないように、
# img の etc/dpkg/dpkg.cfg.d/U-rescue-doc に path-exclude も置く。土台からも外している時（RESCUE_GB が EXTRA_GB と違う、Debian の
# 4GB）だけ（土台に中身が残っていると、起動の時の展開でディレクトリをリンクに置き換えられない）。使わないなら ""
readonly RESCUE_DOC_LINK="usr/share/doc usr/share/help"
# RESCUE_GB の土台（RAM-*+${RESCUE_GB}gb-base.gz）から外すもの（2026-11-30、直接のユーザー判断）。RAM の / は土台に ?GB-rescue.img を
# 上から展開したものなので、img から外しても土台（TEMPLATE、BASE の状態のルート）にあれば残る（Debian 13 の 4GB-rescue で firmware
# 328M・gcc 84M が残り、/ の空きが 105M）。EXTRA_GB と同じ大きさの土台（RESCUE_GB が 8 だった頃の Ubuntu）はデスクトップの純正 nvidia も使うので外さない
# 2026-12-02、radeon（3.6M）は外さない、amdgpu からも polaris*（RX 4xx・5xx、4.7M）は残す（RESCUE_BASE_KEEP）。直接のユーザー報告:
# RX580 のマシンで 4GB-rescue が低い解像度のままだった（amdgpu は firmware が無いと動かない。GPU のドライバは土台の側で読み込むので、
# firmware も土台に要る。img の RESCUE_EXCLUDE はそのまま）
readonly RESCUE_BASE_EXCLUDE="usr/lib/gcc usr/libexec/gcc usr/lib/firmware/nvidia usr/lib/firmware/amdgpu usr/share/doc usr/share/help"
# RESCUE_BASE_EXCLUDE で外すディレクトリの中でも残すもの（* 可）。全部外すなら ""
readonly RESCUE_BASE_KEEP="usr/lib/firmware/amdgpu/polaris*"
# RAM の土台（RAM-*-base.gz、中身は xz）と同じものを、別の形でも /opt に置く（拡張子が形。GRUB の項目で e を押し、initrd の行の
# .gz を書き換えて選ぶ。2026-12-01 から .lz4 があれば GRUB の項目の既定、_ram_entry）。2026-11-30、直接のユーザー依頼: 遅い古い機械では xz の展開が重いので、他の形でも起動を試したい。
# 展開の速さはおおむね lz4 > zst > xz > bz2（bz2 は依頼の名前どおり。xz より遅いかもしれない）。大きさは xz より大きい。
# /opt の空きが .gz の2倍より少なければ作らない。作らないなら ""。2026-12-01、直接のユーザー判断で lz4 だけ（Z390UD で lz4 でも
# 起動した。bz2・zst も置くと Debian の 4GB と 8GB で約2GB 使い、4GB-rescue.img を置く場所が無くなった）。
# ここに無い形（bz2・zst・lz4）は -u が消す。
# 2026-12-02、直接のユーザー判断: .gz と並べて置く空きが無ければ、最初の形（lz4）を STRAGE で作ってから .gz を消し、その形だけを
# /opt に置く（Ubuntu の 14G の区画では、5GB・8GB の .gz 約1.4GB に .lz4 約2.2GB を足せなかった）。.gz は STRAGE へ逃がす（入れ替えれば「(xz)」で起動する）
# 2026-12-03、直接のユーザー報告: BIOS だけの H67M-GE/HT（i7-3770）で .lz4（約1.03GB）が「the size of initrd is bigger than
# addr_max」で起動しなかった（BIOS の GRUB は initrd を 1GB の下に置く）。「旧マシンで起動できれば正式採用」の条件に届かないので、
# 既定は ""（xz の .gz だけ。-u が .lz4 を消して .gz に戻す）。UEFI の機械だけで使うなら "lz4"
# 同日、直接のユーザー判断で "lz4" に戻す。上限は GRUB 2.12 以降の BIOS の時だけ（2.06 は桁あふれで読めていた）で、Debian の .lz4
# （583MB・713MB）は収まり、BIOS でも起動した。超えるか（Ubuntu の 1.03GB）は -u が表示する（_bios_initrd_check）。並べられなくて
# 置き換えた時は、.gz を消さずに STRAGE へ逃がす（BIOS の機械では .lz4 と入れ替えて「(xz)」で起動する）
readonly RAM_BASE_MORE="lz4"
# RAM の土台をこの形（bz2・zst・lz4）だけで作る（xz の .gz を作らない。RAM_BASE_MORE は使わない）。"" なら前のとおり .gz（xz）を作り、
# RAM_BASE_MORE の形も置く。2026-12-05、直接のユーザー判断: BIOS の GRUB が大きな initrd を読めない件は、読み込み用の initramfs
# （_ram_loader、GRUB は土台を読まない）で無くなったので、.lz4 だけで（xz で縮めてから .lz4 に直すのに時間がかかっていた）。
# -u で ?GB-rescue.img をこれから作る時は、STRAGE で作って img の後で /opt へ移す（img を作る空きのため、2026-12-02 と同じ）
readonly RAM_BASE_ONLY="lz4"
readonly RAMDISK_MARGIN_KB=50000 # RAMDISKに収まるかの確認で残す余裕（起動してから / に書かれる分）

# --- データ保存（-s）の作業エリア設定
# 下記$WORK_AREAが｢opt｣の時は作業エリアとして$STRAGE/opt（デフォルトはtmpfs）を使用する他
# RAMDISK稼働時'. U'[Enter]で表示の値が『/dev/shm』＜『img-size』の時は自動的に｢optモード｣となる
# ただし容量間近まで肥大化したシステムでの｢-s｣は、表示の値に関わらずエラーとなるケースがあるため
# ｢-｣（'. U -s . -'[Enter]）で一時的に｢optモード｣へ設定可能
#
# readonly WORK_AREA=opt
#
readonly WORK_AREA=tmpfs

# --- RAMDISK稼働時のtmpfs割り当てディレクトリ
#readonly SHM_LIST=""
readonly SHM_LIST="home tmp var"

# --- 4GB-rescue版パッケージリスト（任意）
# -u は tools/setup-debian.sh（xorg・xfce4・fcitx5-mozc・日本語フォント・firefox-esr・mpv・usilicのビルド等）と
# これを入れた状態を 4GB-rescue.img として保存する（setup-debian.sh が入れるものは書かない。RAMDISKの空きを残すため最小限に）
RESCUE_LIST="gparted gdisk"
# ?GB-rescue.img を作る間だけ外すもの（SSDのrootには後で戻す）。2026-11-30、surf（firefox-esr の代わり、項目1463）は ""
# に戻した（直接のユーザー判断: nouveau では落ち、ソフトで描かせても画面をクリックしても反応しなかった。4GB-rescue に
# アプリを足すことは考えず、firefox で）
RESCUE_IMG_PURGE=""
# 推奨パッケージ（Recommends）を入れずに入れるもの。emacs は推奨で mailutils・exim4 も入り、GTK版と一緒だと
# 4GBのRAMDISKに収まらなかった。emacs-nox を --no-install-recommends で入れると約190MB（Debian 13で収まった）
RESCUE_LIST_NOREC="emacs-nox"

# --- -d（8GB等、4GBより大きなRAMDISKの ?GB-base 上）で選んだデスクトップと一緒に入れる日本語環境
# デスクトップの一覧は、Debian では tasksel の *-desktop、Ubuntu では下の「Ubuntu用の設定」の DESKTOP_LIST
JP_LIST="task-japanese-desktop"

# --- usilic が使うツール（usilic の最初の起動で sudo apt install を案内するもの、app/main.cpp の offerGroffInstallOnce()）
# デスクトップのあるホストへ usilic を入れる時（-r・-d）に、無ければ入れておく（~/.usilic が前のホストから残っていると
# usilic は「最初の起動」にならず、案内せずに「見つからない」と知らせるだけになる）
# mpv（2026-11-25、直接のユーザー依頼）: Ubuntu の GNOME の既定の動画プレイヤーは H.264 の codec が無いと再生できず、
# 「Install Plugin」も「Installing...」のまま何も起きなかった。mpv は自前の codec（ffmpeg）で再生できる
# fonts-ipafont（2026-11-25、直接のユーザー報告"IPAフォントが無い"、-d の 16GB-KDE-Plasma）: usilic -g は IPA ゴシック
# （和文も等幅）があればそれを先に使う（tools/setup-debian.sh は入れていたが、-d は入れていなかった）
USILIC_TOOLS="groff mg info p7zip-full w3m unzip fonts-noto-cjk fonts-ipafont python3 mpv"

# --- CtrlとCaps Lockの入れ替え（~/.xprofile、Xにログインした時）
# rescue-USBは色々なキーボードで使うので、入れ替えるかはログインの時につながっているキーボードで決める。
# 名前（/proc/bus/input/devices の N: Name=）がこれに合うキーボード（最初からAの左がCtrl）がつながっていれば入れ替えない。
# VMware: 仮想マシンのマウスの名前（VMware Virtual USB Mouse 等）。日本語キーボードの Caps Lock は、Windows の上の VMware では押した瞬間に
# 離したことになって届き、Ctrl として使えない。入れ替えると左の Ctrl まで無くなる（2026-12-13、Arch・Fedora で確認）
# ~/.xprofile に何も書かないなら ""
readonly NOSWAP_KBD="HHKB|Happy Hacking|VMware"

# --- xGB-rescue（オプション）
# 例）4GB-rescue＋カーネルビルド環境
#
RESCUE_LIST_X="$RESCUE_LIST fakeroot libncurses5-dev"
readonly BUILD_LIST="build-dep linux"
#
#RESCUE_LIST_X=""
#readonly BUILD_LIST=""

# --- -k・-u で作るカーネルから外すもの（scripts/config --disable、親を外せばその下も外れる）
# 配布のカーネルの設定は今では使われないものまで全部入りで、/lib/modules（RAM-*-base.gz に入る）が大きい（Ubuntu 576MB）。
# PCカード・ISDN・ATM 等の古いもの、無線LAN（firmware も外している）、テレビ・カメラ（MEDIA_SUPPORT）、ノートパソコン・
# 組み込みの音声（SND_SOC。デスクトップの HD Audio は SND_HDA で残る）、センサー（IIO）、サーバーの NIC・HBA・InfiniBand、
# staging、テスト用。外さないなら ""
readonly KERNEL_DISABLE="PCCARD ISDN ATM FDDI HIPPI ARCNET HAMRADIO CAN WAN IEEE802154 NFC FIREWIRE PARPORT
    WLAN MEDIA_SUPPORT SND_SOC SOUNDWIRE IIO INPUT_JOYSTICK INPUT_TABLET INPUT_TOUCHSCREEN
    INFINIBAND NET_VENDOR_MELLANOX NET_VENDOR_CHELSIO NET_VENDOR_QLOGIC NET_VENDOR_CAVIUM NET_VENDOR_HUAWEI
    NET_VENDOR_PENSANDO NET_VENDOR_NETRONOME NET_DSA SCSI_QLA_FC SCSI_LPFC SCSI_BFA SCSI_QEDF FCOE
    STAGING GREYBUS SURFACE_PLATFORMS CHROME_PLATFORMS USB_GADGET KUNIT RUNTIME_TESTING_MENU"
# 足すもの（scripts/config --enable）。LEGACY_PTYS: 旧C版（old/）の SHELL は BSD 形式の擬似端末（/dev/ptyXX）を使う。
# MODULE_COMPRESS_ALL: make modules_install（bindeb-pkg）でモジュールを zstd で圧縮する。配布のカーネルは自分のパッケージ作りで
# 圧縮しているので設定に無く、-k のモジュールは圧縮されずに配布のものより大きかった（369MB と 153MB、2026-12-15）
readonly KERNEL_ENABLE="LEGACY_PTYS MODULE_COMPRESS_ALL"

# --- /etc/hosts への追加分（オプション）
#
readonly BAK_HOST="192.168.3.1	router"

# --- STRAGE用ファイル共有設定（/etc/fstab）
#
# 例) Windowsユーザのホームディレクトリ等
#readonly SMBFS="//192.168.3.90/c /mnt/cifs cifs rw,noauto,user=usilic,pass=U 0 1"
#
readonly SMBFS=""
#

# --- RAMDISK の上で /opt/U.sh を書き換えたら、$MNT_DEBIAN/opt/U.sh へも写すこと（写さないと再起動で消える）
# （以前の差分の記録（U.diff・「Patch now?」）は廃止。書き換えた直後だと記録されないことがあり、more の表示も扱いにくかった）

# マニュアル　第3章　注意点③
#
# DST_STRAGE_FS=ntfs
# DST_STRAGE_FS=exfat
# DST_STRAGE_FS=vfat
DST_STRAGE_FS=ext4

# --- $USRのホームディレクトリへ保存
# 例）システム起動後、各種設定ファイルの内容は下記が優先（ログイン後はU.shの実行で反映）
DOT_FILES() {
    if [ -f /tmp/dot_files.$TMP_LABEL ]; then
	return
    fi
    # ~/.bash_aliases　キーボードの日本語配列化
    cat <<EOF > /home/$USR/.bash_aliases
alias jp='
    if [ "\$DISPLAY" ]; then
        if [ ! "\`dpkg -l | grep x11-xkb-utils\`" ]; then
            sudo apt install -y x11-xkb-utils
        fi
        setxkbmap jp > /dev/null 2>/dev/null
    fi
'
jp
EOF

    # /etc/profile.d/zz-U-console-lang.sh　Linux のコンソール（TERM=linux、tty）は漢字・仮名を出せない（カーネルの VT は512字まで）ので、
    # 言語が日本語・中国語・韓国語なら tty の中だけ英語に（Fedora の lang.sh と同じ考え。デスクトップの端末はそのまま）。
    # 名前は zz- で最後に（Arch の locale.sh が /etc/locale.conf から LANG を決めた後で）。
    # Debian・Ubuntu・Arch とも（2026-12-12、直接のユーザー依頼。docs/CHANGES.md 項目1586）
    cat <<'EOF' > /etc/profile.d/zz-U-console-lang.sh
# U.sh の DOT_FILES が書く。Linux のコンソールは漢字・仮名を出せないので、日本語等の時は tty の中だけ英語に
if [ "$TERM" = "linux" ]; then
    case "${LC_ALL:-${LC_MESSAGES:-$LANG}}" in
    ja*|zh*|ko*) LANG=C.UTF-8; export LANG; unset LC_ALL LC_MESSAGES LANGUAGE ;;
    esac
fi
EOF
    chmod 644 /etc/profile.d/zz-U-console-lang.sh
    rm -f /etc/profile.d/U-console-lang.sh # 前の名前（Arch の locale.sh より先に読まれ、後で日本語に戻された）

    # ~/.emacs.d/init.el　emacsの背景および文字色
    mkdir -p /home/$USR/.emacs.d
    cat <<EOF > /home/$USR/.emacs.d/init.el
(if window-system
    (progn
      (set-face-background 'default "#123a33") ;; 標準の背景色
      (set-face-foreground 'default "#ffffff")   ;; 標準の文字色
      (set-face-background 'mode-line "#557777")   ;; モードライン背景
      (set-face-foreground 'mode-line "#dddddd")   ;; モードライン
      (set-face-background 'mode-line-inactive "#556060") ;; モードライン背景
      (set-face-foreground 'mode-line-inactive "#aaaaaa") ;; モードライン2
      (set-face-background 'scroll-bar "#d6dabf")  ;; スクロールバー
      (set-face-foreground 'scroll-bar "#c6caaf")  ;; スクロールバー
      (set-face-background 'tooltip "ghostwhite")  ;; ツールチップ背景
      (set-face-foreground 'tooltip "black")       ;; ツールチップ
      (set-face-background 'tool-bar "#d6dabf")    ;; ツールバー
      (set-face-background 'menu "#d6dabf")        ;; メニュー
      (set-face-background 'fringe "#d0d4bf")      ;; fringe
      (set-face-foreground 'fringe "#90947f")      ;; fringe
      (set-cursor-color "#dddddd")
      )
  (progn
    (set-face-background 'default "#000000")
    (set-face-foreground 'default "#ffffff")
    )
  )
EOF
    mkdir -p /root/.emacs.d
    ln -sf /home/$USR/.emacs.d/init.el /root/.emacs.d
    chown -R $USR:$USR /home/$USR/.emacs.d # ディレクトリごと（rootのままだとemacsがeln-cache等を書けない）

    # ~/.xprofile　CtrlとCaps Lockの入れ替え（NOSWAP_KBD）。前に書いた分（# >>> U.sh 〜 # <<< U.sh）は書き直す
    if [ -f /home/$USR/.xprofile ]; then
        sed -i /home/$USR/.xprofile -e '/^# >>> U.sh swapcaps/,/^# <<< U.sh swapcaps/d'
    fi
    if [ "$NOSWAP_KBD" ]; then
        cat <<EOF >> /home/$USR/.xprofile
# >>> U.sh swapcaps（U.sh の NOSWAP_KBD に合うキーボードがつながっていれば入れ替えない。/etc/default/keyboard の分も外す）
if grep -qiE '^N: Name=".*($NOSWAP_KBD)' /proc/bus/input/devices 2>/dev/null; then
    _o=\$(setxkbmap -query | sed -n 's/^options: *//p' | tr ',' '\n' | grep -vx 'ctrl:swapcaps' | paste -sd, -)
    setxkbmap -option '' \${_o:+-option \$_o}
else
    setxkbmap -query | grep -q 'ctrl:swapcaps' || setxkbmap -option ctrl:swapcaps
fi
# <<< U.sh swapcaps
EOF
        chown $USR:$USR /home/$USR/.xprofile
    fi
    # ~/.config/kxkbrc　KDE の Wayland のセッションでは ~/.xprofile の setxkbmap が効かない（Zutty 等の X11 のアプリだけ入れ替わる）ので、
    # KDE のキーボードの設定にも書く（[Layout] の Options。入れ替えるかは、この時（起動の時）につながっているキーボードで決める）
    if [ "$NOSWAP_KBD" ]; then
        _kx=/home/$USR/.config/kxkbrc
        mkdir -p /home/$USR/.config
        _kopt=`sed -n '/^\[Layout\]/,/^\[/s/^Options=//p' $_kx 2>/dev/null | tr ',' '\n' | grep -vx 'ctrl:swapcaps' | grep -v '^$'`
        if ! grep -qiE "^N: Name=\".*($NOSWAP_KBD)" /proc/bus/input/devices 2>/dev/null; then
            _kopt="$_kopt
ctrl:swapcaps"
        fi
        _kopt=`echo "$_kopt" | grep -v '^$' | paste -sd, -`
        touch $_kx
        awk -v o="$_kopt" '
            /^\[/ {sec = ($0 == "[Layout]")}
            sec && /^(Options|ResetOldOptions)=/ {next}
            {print}
            $0 == "[Layout]" {print "Options=" o; print "ResetOldOptions=true"; done = 1}
            END {if (!done) {print "[Layout]"; print "Options=" o; print "ResetOldOptions=true"}}' $_kx > /tmp/kxkbrc.$TMP_LABEL
        cat /tmp/kxkbrc.$TMP_LABEL > $_kx
        rm -f /tmp/kxkbrc.$TMP_LABEL
        chown $USR:$USR $_kx
    fi
    # /etc/dconf/db/local.d/00-U-swapcaps　GNOME（Wayland のセッション）も ~/.xprofile・kxkbrc を読まない。
    # gsettings の org.gnome.desktop.input-sources xkb-options の、システム全体の既定として書く（ユーザーが自分で設定していればそちらが優先）。
    # 入れ替えるかは kxkbrc と同じく、この時（起動の時）につながっているキーボードで決める
    if [ "$NOSWAP_KBD" ] && command -v dconf > /dev/null 2>&1; then
        mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
        if [ ! -f /etc/dconf/profile/user ]; then
            printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
        elif ! grep -qx 'system-db:local' /etc/dconf/profile/user; then
            echo 'system-db:local' >> /etc/dconf/profile/user
        fi
        if grep -qiE "^N: Name=\".*($NOSWAP_KBD)" /proc/bus/input/devices 2>/dev/null; then
            rm -f /etc/dconf/db/local.d/00-U-swapcaps
        else
            printf "[org/gnome/desktop/input-sources]\nxkb-options=['ctrl:swapcaps']\n" > /etc/dconf/db/local.d/00-U-swapcaps
        fi
        dconf update
    fi

    # ~/.config/autostart/light-locker.desktop　light-locker（画面ロック）を起動しない（/etc/xdg/autostart の同名ファイルを打ち消す）
    mkdir -p /home/$USR/.config/autostart
    cat <<EOF > /home/$USR/.config/autostart/light-locker.desktop
[Desktop Entry]
Type=Application
Name=Screen Locker
Exec=light-locker
Hidden=true
EOF
    cat <<EOF > /home/$USR/.config/autostart/xfce4-terminal.desktop
[Desktop Entry]
Encoding=UTF-8
Version=0.9.4
Type=Application
Name=xfce4-terminal
Comment=
Exec=/usr/bin/xfce4-terminal --geometry 125x29+0+0
OnlyShowIn=XFCE;
RunHook=0
StartupNotify=false
Terminal=false
Hidden=false
EOF
    # ~/.config/autostart/polkit-mate-authentication-agent-1.desktop　LXDE では lxpolkit と MATE の認証エージェントの両方が起動し、
    # 「An authentication agent already exists for the given subject」と出た。MATE が無いホスト（LXDE 等）では MATE の方を起動しない
    _pk=/home/$USR/.config/autostart/polkit-mate-authentication-agent-1.desktop
    if [ -f /etc/xdg/autostart/lxpolkit.desktop ] && [ -f /etc/xdg/autostart/polkit-mate-authentication-agent-1.desktop ] && \
       [ ! -f /usr/share/xsessions/mate.desktop ]; then
        printf '[Desktop Entry]\n# U.sh: lxpolkit と重なるので起動しない\nType=Application\nName=MATE Authentication Agent\nExec=true\nHidden=true\n' > $_pk
    elif grep -q '^# U.sh:' $_pk 2>/dev/null; then
        rm -f $_pk
    fi
    chown -R $USR:$USR /home/$USR/.config
    touch /tmp/dot_files.$TMP_LABEL
}

# --- 他のOSが起動しなくなった場合のレスキューUSBとしての設定
# 例）個別のSSDに｢masOC Mojave｣｢masOS Sonoma｣｢Windows 11｣がインストール済みの場合
# blkid等でそれぞれのEFI区画デバイス名(/dev/nvme0n1p1, /dev/nvme1n1p1, /dev/nvme2n1p1 ...)を
# 確認後、あらかじめ下記の設定が必要（EFIパーティションがp1でない時は要読み替え）
# 'sudo fatlabel /dev/nvme0n1p1 SONOMA'[Enter]
# 'sudo fatlabel /dev/nvme1n1p1 MOJAVE'[Enter]
# 'sudo fatlabel /dev/nvme2n1p1 WIN11'[Enter]
# GRUBをUEFIで起動した時（.efi を chainload できる時）に、そのラベルの区画がある項目だけ出る。
# FreeBSD（2026-12-07、docs/BUILD.md）: UEFIでは ESP の /EFI/freebsd/loader.efi を chainload、BIOS では ZFS のプール zroot
# の /boot/loader を kfreebsd で（GRUB 2.14 の Ubuntu では読めた。2.12 の Debian は「No known filesystem detected」）。手で 40_custom に足すと次の -u で消えるのでここに。
# 項目に savedefault は付けない（付けると GRUB_DEFAULT=saved で次から既定がその項目になり、時間切れでまた OpenCore・Windows へ行く）。
# 選んだOSが機械の起動順（UEFIの BootOrder）の先頭を自分に書き換える時は、そちらで止める:
#   Windows: 管理者のコマンドプロンプトで 'bcdedit /set {fwbootmgr} displayorder {bootmgr} /addlast'
#   OpenCore: config.plist の UEFI → Quirks → RequestBootVarRouting を true（macOS が書く起動順を OpenCore の中だけに留める）
#
readonly GRUB_CUSTOM="
if [ \"\$grub_platform\" = \"efi\" ]; then
	insmod part_gpt
	insmod part_msdos
	insmod fat
	if search --no-floppy --set=u_esp --label SONOMA; then
		menuentry 'macOS Sonoma' {
			search --no-floppy --set=root --label SONOMA
			chainloader /EFI/Boot/BOOTx64.efi
		}
	fi
	if search --no-floppy --set=u_esp --label MOJAVE; then
		menuentry 'macOS Mojave' {
			search --no-floppy --set=root --label MOJAVE
			chainloader /EFI/Boot/BOOTx64.efi
		}
	fi
	if search --no-floppy --set=u_esp --label WIN11; then
		menuentry 'Windows 11' {
			search --no-floppy --set=root --label WIN11
			chainloader /EFI/Microsoft/Boot/bootmgfw.efi
		}
	fi
	if search --no-floppy --set=u_esp --file /EFI/freebsd/loader.efi; then
		menuentry 'FreeBSD' {
			search --no-floppy --set=root --file /EFI/freebsd/loader.efi
			chainloader /EFI/freebsd/loader.efi
		}
	fi
else
	insmod part_gpt
	insmod zfs
	if search --no-floppy --set=u_zfs --label zroot; then
		menuentry 'FreeBSD' {
			insmod zfs
			search --no-floppy --set=root --label zroot
			kfreebsd /ROOT/default/@/boot/loader
		}
	fi
fi
"
#
#readonly GRUB_CUSTOM=""


# set -ux;
#
if [ ! "`ls /tmp/log.?????? 2>/dev/null`" ]; then
    mktemp /tmp/log.XXXXXX >/dev/null
fi
readonly TMP_LABEL=`ls -t /tmp/log.?????? | head -n1 | sed -e 's@^/tmp/log\.@@'` # 2つ以上あれば新しい方
chmod 644 /tmp/log.$TMP_LABEL
readonly MNT_DEBIAN=/mnt/$DEBIAN
readonly U_SH=`readlink -f "$0"` # 今動いている U.sh（オプションがあるかを見る。/opt/U.sh とは限らない）
readonly OPT_BUILD=/opt/build # カーネル.deb は build/の親ディレクトリに作成される
readonly MEM_TOTAL_KB=`grep MemTotal /proc/meminfo | awk -F: '{print $2}' | awk '{print $1}'`
readonly MEM_TOTAL_GB=$((MEM_TOTAL_KB/1000/1000))
readonly TMPFS_KB=$((MEM_TOTAL_KB/2))
readonly NETWORK_MANAGER_CONF=/etc/NetworkManager/NetworkManager.conf
readonly NUMERATOR=11 # $NUMERATOR * ｢ルートファイルシステムサイズ｣ / 10 -> ｢同システム.img｣サイズ
readonly DISPLAY_MANAGER_LIST="lightdm sddm gdm3 wdm xdm"
readonly UNAME_R=`uname -r`
_ramdisk_gb() { # RAMDISK の大きさ（GB）: 起動オプション u_gb=（配布のカーネル）か、カーネルの名前（-k のもの、〜+4gb）
    _x=`sed -n 's/.*u_gb=\([0-9]*\).*/\1/p' /proc/cmdline`
    echo ${_x:-`echo $UNAME_R | sed -n 's/.*+\([0-9]*\)gb$/\1/p'`}
}
readonly ON_WSL=`echo $UNAME_R | grep -F 'WSL'`
readonly ON_RAMDISK=`grep -F -e 'remount-ro' /etc/fstab | grep -F /dev/ram`
readonly ON_LINE=`ip a | grep 'inet ' | grep global`
# Arch の /etc/issue（\S{PRETTY_NAME} 〜）を Ubuntu と取り違えると、/boot/config*generic が無くて止まった（2026-12-12、
# docs/CHANGES.md 項目1579。Arch は main の入口で Python 版へ渡すので、ここは Debian と同じ扱いで値だけ通ればよい）
readonly ON_UBUNTU=`[ "$DEBIAN" != "arch" ] && [ "$DEBIAN" != "fedora" ] && [ "$DEBIAN" != "opensuse" ] && cat /etc/issue|grep -v 'Debian GNU/Linux'`
readonly ON_TORAM=`[ "$(findmnt -no FSTYPE / 2>/dev/null)" = tmpfs ] && echo y` # ルートの区画をtmpfsへコピーして起動している（Ubuntu、-u で設定）
# ディストリビューションのカーネルでSSD等の区画から起動している（Debian: 〜-amd64、Ubuntu: 〜-generic。TORAM は除く）
# RAMDISK も配布のカーネルのまま（brd、docs/CHANGES.md 項目1600）なので、名前だけでは決めない
if [ ! "$ON_TORAM" ] && [ ! "$ON_RAMDISK" ]; then
    readonly ON_NONE=`echo $UNAME_R | grep -E -e 'amd64$' -e '-generic$'`
else
    readonly ON_NONE=""
fi
# 通常カーネル稼働時に $MNT_DEBIAN が既にマウント済みなら、symlink 化も mount/umount もせずそのまま使う
if [ ! "$ON_RAMDISK" ] && mountpoint -q $MNT_DEBIAN 2>/dev/null; then
    readonly KEEP_MNT_DEBIAN=y
else
    readonly KEEP_MNT_DEBIAN=""
fi
_fstab_uuid() { # /etc/fstab で $1 にマウントする区画のUUID（UUID=〜 と /dev/disk/by-uuid/〜 のどちらでも）
    awk -v m="$1" '$1 !~ /^#/ && $2 == m {print $1}' /etc/fstab | head -n1 | sed -e 's/^UUID=//' -e 's@^/dev/disk/by-uuid/@@'
}
if [ "$ON_UBUNTU" ]; then
    readonly BUILD=BUILD_UBUNTU
    readonly BUILD_IMG_GB=7 # kernel-7.3.0 では 6GB では不足
    # Ubuntu の土台は 4GB に収まらない（-u は ${RESCUE_GB}GB-base で ${RESCUE_GB}GB-rescue を起動する）。2026-12-02、直接のユーザー
    # 依頼: メモリ 8GB の機械でも rescue-USB を使えるように 5GB（前は 8 で EXTRA_GB と同じ、8GB の機械では RAMDISK を取れなかった）。
    # Debian の 4GB と同じく、rescue だけの土台（RESCUE_BASE_EXCLUDE・RESCUE_DOC_LINK）になり、EXTRA_GB（8GB）の土台も作る。
    # 2026-12-03、直接のユーザー判断で 4 に（5GB-rescue の / の使用は 3.7G。rescue の土台のヘッダ（74M）と UBUNTU_TOOLS_PURGE
    # （約0.15GB）を外して、Debian の 4GB と同じく）
    readonly RESCUE_GB=4
    # linux-source-* の版。配布のカーネル（7.3.0-11-generic）ならその名前から取れるが、自作のカーネル（7.3.1+8gb）では
    # 名前の版（7.3.1、Makefile の SUBLEVEL）とパッケージの版（linux-source-7.3.0）がずれる（2026-11-25、8GB-rescue の
    # -k 16 で /usr/src/linux-source-7.3.1 が無いと止まった）ので、linux-source が依存するパッケージの名前から取る
    _kernel_version=`LC_ALL=C apt-cache depends linux-source 2>/dev/null | sed -n 's/.*: linux-source-\([0-9.]*\)$/\1/p' | head -n1`
    readonly KERNEL_VERSION=${_kernel_version:-`echo $UNAME_R | sed -e 's/[-+].*//'`} # 7.0.0-xx-generic / 7.0.0+8gb -> 7.0.0
    if [ "$ON_RAMDISK" ]; then
        readonly RAMDISK_GB=`_ramdisk_gb` # カーネル名から抽出
    else
        readonly RAMDISK_GB=$RESCUE_GB
    fi
    readonly TEMPLATE_MB=3000
    if [ "$ON_RAMDISK" ] || [ "$ON_TORAM" ]; then
        readonly LINUX_CONFIG=config-$UNAME_R
        if [ "$ON_TORAM" ]; then
            DEBIAN_ROOT_UUID=`_fstab_uuid /` # fstab はそのまま（区画は tmpfs の下に隠れている）
        else
            DEBIAN_ROOT_UUID=`_fstab_uuid $MNT_DEBIAN`
        fi
    else
        readonly LINUX_CONFIG=`ls /boot/config*generic 2>/tmp/error.$TMP_LABEL|tail -n1|sed -e 's/\/boot\///'`
        if [ ! "$LINUX_CONFIG" ]; then
            cat /tmp/error.$TMP_LABEL
            exit
        fi
        DEBIAN_ROOT_UUID=`findmnt -no UUID /`
    fi
    readonly PURGE_LIST=""
else
    readonly BUILD=BUILD_DEBIAN
    readonly BUILD_IMG_GB=7 # Debian 13（6.12）では 4GB・5GB では不足
    readonly RESCUE_GB=4
    case "`. /etc/os-release; echo $VERSION_ID`" in # linux-source-* の版
        12) readonly KERNEL_VERSION=6.1 ;;
        13) readonly KERNEL_VERSION=6.12 ;;
        *) readonly KERNEL_VERSION=`echo $UNAME_R | sed -e 's/[-+].*//' | awk -F. '{print $1"."$2}'` ;;
    esac
    readonly TEMPLATE_MB=2000
    if [ "$ON_RAMDISK" ]; then # RAMDISK上
        DEBIAN_ROOT_UUID=`_fstab_uuid $MNT_DEBIAN`
        readonly RAMDISK_GB=`_ramdisk_gb` # カーネル名から抽出
    else # DEBIAN上（WSLを含む） #_４)　DEBIANのルートファイルシステムUUIDを記録
        DEBIAN_ROOT_UUID=`findmnt -no UUID /`
        if [ "$ON_NONE" ] || [ "$ON_WSL" ]; then
            readonly RAMDISK_GB=$RESCUE_GB #_13)　最初に作成するカーネルのRAMDISKサイズを4GBに設定
        else
            readonly RAMDISK_GB=`_ramdisk_gb` # それ以外はカーネル名から抽出
        fi
    fi
    readonly LINUX_CONFIG=linux-config-$KERNEL_VERSION
    readonly PURGE_LIST="texlive-base texlive-binaries texlive-latex-base texlive-latex-extra texlive-latex-recommended texlive-pictures dvipng"
    readonly CONFIG_NONE=config.amd64_none_amd64 # DebianデフォルトカーネルのCONFIG設定(/usr/src/$LINUX_SOURCE/.config)
fi
if [ "$DEBIAN_ROOT_UUID" ]; then
    readonly DEBIAN_ROOT_PART=`blkid -U $DEBIAN_ROOT_UUID`
else
    readonly DEBIAN_ROOT_PART=""
fi
readonly BUILD_IMG_KB=$((BUILD_IMG_GB*1000*1000)) # buildディレクトリイメージサイズ
readonly RESCUE_KB=$((RESCUE_GB*1000*1000))
readonly TEMPLATE_KB=$((TEMPLATE_MB*1000))
readonly LINUX_SOURCE=linux-source-$KERNEL_VERSION
readonly TEMPLATE_BASE=TEMPLATE-$KERNEL_VERSION-base
# RAM の土台の読み込み用の initramfs（_ram_loader、dracut）に要らないもの（画面・ネットワーク等、大きくなるだけ）
readonly U_BASE_OMIT="plymouth drm network nfs iscsi nbd lvm mdraid dmraid crypt multipath fcoe"
# TEMPLATE（RAM の土台の元）に入れないもの（tar の --exclude、2026-12-02、直接のユーザー判断。Ubuntu の TEMPLATE が 2.2G）。
# var/lib/kdump: カーネルごとのクラッシュダンプ用の控え（135M、kdump-tools を外しても残る）。var/lib/dkms の build: nvidia・zfs を
# 組み立てた作業場所（モジュールはできている）。ローテートした古いログ
readonly TEMPLATE_EXCLUDE="--exclude=var/lib/kdump/* --exclude=var/lib/dkms/*/*/build --exclude=var/log/*.gz --exclude=var/log/*.[0-9]"
readonly RAM_DIR_LIST="boot dev media opt proc run sys usr/lib/modules tmp mnt/$DEBIAN" # $MNT_DEBIAN はNG
# arch-install-scripts（arch-chroot）・gdisk（sgdisk）・dosfstools（mkfs.vfat）・grub-*-bin（BIOSとUEFIの両方のGRUB）は -m で使う
# git: -u が usilic のリポジトリを取るのに使う（BASE に無いと、記録へ戻すたびに外れて入れ直していた）。RAMDISK でも使える
BASE_LIST="firmware-realtek firmware-misc-nonfree firmware-amd-graphics firmware-nvidia-gsp arch-install-scripts gdisk dosfstools grub-pc-bin grub-efi-amd64-bin git"
readonly PAGER=more # _page で usilic・less が無い時だけ（more は戻れない）
# NVIDIA の純正ドライバのカーネル側（dkms が作ったカーネル向けにモジュールを組み立てる。GSP の firmware と nouveau を止める設定も入る）。
# NVIDIA の GPU がある時だけ、-u が BASE に入れる。画面の描画のライブラリ（libnvidia-gl 等、約900MB）は入れない（要るなら DESKTOP_LIST に）。
# "" なら nouveau のまま。NVIDIA_NOUVEAU_FW は、その時に外す nouveau 用の firmware。
# NVIDIA_DESKTOP は、-d がデスクトップと一緒に入れる描画の側（GNOME は nvidia の GBM・EGL が無いとログイン画面が出ない）。
# 版を変える（NVIDIA_LIST を変える）と、-u が BASE.u の前の版の nvidia-*・libnvidia-* を外して入れ直す
NVIDIA_LIST=""
NVIDIA_NOUVEAU_FW=""
NVIDIA_DESKTOP=""
# -u が ${RESCUE_GB}GB-rescue に、カーネルを組み立てる環境（BUILD_LIST の build-dep linux と、-k が使う fakeroot・libncurses-dev・
# openssl）も入れておく（rescue の上でネット無しでも -k できる。ソース（linux-source）は -k の時に取る）。Debian の 4GB-rescue は
# 収まらないので ""
RESCUE_KERNEL_DEV=""

# --- Ubuntu（ON_UBUNTU）用の設定 ------------------------------------
# Ubuntu でも -u は Debian と同じく ${RESCUE_GB}GB（8GB）の RAMDISK 用カーネル・RAM-*-base.gz・${RESCUE_GB}GB-rescue.img を作る。
# あわせて「ルートの区画を tmpfs へコピーして起動する」項目（TORAM、dracut の時）も作る
if [ "$ON_UBUNTU" ]; then
    readonly STD_LIST="ubuntu-standard"
    readonly NO_SNAP=y # snapd を入れず Firefox は Mozilla 公式 apt リポジトリの deb 版を使う（snap を使うなら ""）
    # mv・cp・ls 等を GNU 版（coreutils-from-gnu）に。Ubuntu 25.10 からの既定は Rust で書き直した uutils（coreutils-from-uutils）で、
    # 端のケースが GNU と違う（「mv /home/.」を断らず /home/home ができた）。U.sh は GNU の動きを前提に書いてある。uutils のままなら ""
    readonly GNU_COREUTILS=y
    # 26.04 の build-essential は uutils に依存し、入れると GNU 版が外れるので、代わりに g++ と make を使う
    # （tools/setup-debian.sh も同じ。make は dkms も使うので外さない）
    RESCUE_DEV_PURGE="${RESCUE_DEV_PURGE/build-essential/g++}"
    readonly NETPLAN_NM=/etc/netplan/90-U-network-manager.yaml
    readonly NETPLAN_ETHER=/etc/netplan/91-U-ethernet.yaml # どの有線（e*）でも DHCP で（_netplan_ether）
    # Z390UD・RTX3050（GA107）で、nouveau では DP の音が鳴らなかった（Ubuntu 26.10 の live、Debian 13 の 6.12 でも。純正なら鳴った）。
    # 580（ubuntu-drivers の recommended）は 7.3.1+8gb の GNOME で「Failed to apply atomic modeset」の後 nvidia-modeset が
    # 止まり、画面が真っ暗・キーボードも効かなかった（ssh は可）ので、新しい 615 に
    NVIDIA_VER=615
    NVIDIA_LIST="nvidia-dkms-$NVIDIA_VER-open"
    NVIDIA_DESKTOP="nvidia-driver-$NVIDIA_VER-open"
    # 2026-11-29、直接のユーザー判断: "" に戻す（y だった。build-dep linux の rustc・clang・llvm・jdk 等で約1.7GB 増え、それが
    # システムとイメージの両方に入るので、14GiB の / に 8GB-rescue.img（6.5GB の見積もり）が入らなかった。-k は始めに build-dep を入れる）
    RESCUE_KERNEL_DEV=""
    NVIDIA_NOUVEAU_FW="linux-firmware-nvidia-graphics" # nouveau 用の GSP（約106MB。純正は nvidia-firmware-580 の方を使う）
    RESCUE_LIST=`echo " $RESCUE_LIST " | sed -e 's/ firefox-esr / firefox /'`
    RESCUE_IMG_PURGE=`echo " $RESCUE_IMG_PURGE " | sed -e 's/ firefox-esr / firefox /' -e 's/^ *//' -e 's/ *$//'`
    if [ "$RESCUE_LIST_X" ]; then
        RESCUE_LIST_X="$RESCUE_LIST fakeroot libncurses-dev"
    fi
    # -d のデスクトップ一覧（メタパッケージ:名前。名前は ?GB-名前.img になる）。パッケージ名は 'apt-cache search -- -desktop$' 等で確認
    # 「,」で包みを足せる。fonts-ubuntu: 端末（ptyxis）の既定の Ubuntu Sans Mono。無いと monospace が Noto Sans Mono CJK JP
    # になり、字間が広がった。
    # 2026-11-25、直接のユーザー依頼（推奨を入れない KDE には konsole・ファイルマネージャ・メディアプレーヤーが無かった。
    # "推奨を既定にした一覧で"）: 推奨も入れる（DESKTOP_APT_OPT=""）。前は推奨を入れなかったので、GNOME には端末（ptyxis）・
    # ファイルマネージャ（nautilus）・テキストエディタ・音（pipewire-audio）を「,」で足していた（どれも推奨で入る）。
    # 推奨を入れないなら DESKTOP_APT_OPT="--no-install-recommends"（その時は先頭の「+」の項目だけ推奨も入れる）。
    # GNOME-Live（+ubuntu-desktop-minimal）は 2026-11-25 に外した（直接のユーザー指摘: インストーラの「お試し」と同じには
    # ならない。お試しと同じものは、live 環境の記録を -i で入れる、src/U_.txt 参照）。
    # Cinnamon（2026-11-25、直接のユーザー依頼）: Ubuntu の公式のフレーバー Ubuntu Cinnamon のメタパッケージ
    readonly DESKTOP_LIST="ubuntu-desktop-minimal,fonts-ubuntu:GNOME xubuntu-core:Xfce kubuntu-desktop:KDE-Plasma lubuntu-desktop:LXQt ubuntu-mate-core:MATE ubuntucinnamon-desktop:Cinnamon"
    readonly DESKTOP_APT_OPT="" # 推奨パッケージを入れないなら "--no-install-recommends"
    JP_LIST="language-pack-ja language-pack-gnome-ja fcitx5-mozc fonts-noto-cjk"
    # bsdutils（script・logger 等、2026-11-25、直接のユーザー依頼）: Ubuntu 26.10 の 16GB-base に script が無かった
    # （Debian では必須（Essential）で最初から入っている。Ubuntu では ubuntu-standard 等が引き込むだけ）
    BASE_LIST="arch-install-scripts gdisk dosfstools grub-pc-bin grub-efi-amd64-bin git bsdutils" # 必要なら "linux-firmware" も（1GB前後あるので RAMDISK 容量に注意）
    # -u で BASE.u を記録する前に外すもの（Ubuntu Server が最初から入れる、RAMDISK では要らないもの。RAM-*-base.gz が
    # Debian の倍以上（1.4GB）になった）。クラウド・コンテナ・snap、自動の更新・報告、SAN、開発・解析用、カーネルのメタ
    # （linux-generic: firmware を選んで外すため。U.sh はカーネルを自分で作る）、携帯端末・サーバーの NIC 用の firmware。
    # 「*」も使える。入っていないものは飛ばす
    # 性能・障害の解析の道具（ubuntu-kernel-accessories が入れる。bpftrace・bpfcc-tools は libclang（約93M）も引き込む）と、
    # ubuntu-drivers 等（2026-12-03、直接のユーザー判断: Ubuntu の rescue を 4GB に）。BASE を作る時と TEMPLATE を作る前に、
    # これと、これだけが要っていたもの（autoremove の候補に新しく加わったもの）を外し、BASE.u の記録からも消す（_purge_ubuntu_tools）。
    # 「*」も使える。入っていないものは飛ばす。sbsigntool は shim-signed（Secure Boot）が要するので外せない（入れていた時は
    # apt が purge 全体を断り、何も外れなかった。2026-12-03）
    readonly UBUNTU_TOOLS_PURGE="ubuntu-kernel-accessories bpfcc-tools bpftrace bpftool libbpfcc crash kdump-tools kexec-tools
        ubuntu-drivers-common apport-symptoms"
    # UBUNTU_TOOLS_PURGE だけが要っていた（自動で入った）ものでも、rescue で使うので残すもの（2026-12-03。外したら lsusb・dmidecode
    # も無くなった）。apt-mark manual にして、autoremove の候補にしない
    readonly UBUNTU_TOOLS_KEEP="usbutils dmidecode pciutils"
    readonly UBUNTU_PURGE_LIST="cloud-init cloud-init-base cloud-guest-utils lxd-installer snapd squashfs-tools
        unattended-upgrades needrestart ubuntu-release-upgrader-core apport apport-core-dump-handler packagekit
        software-properties-common upki multipath-tools open-iscsi bcache-tools thermald
        linux-perf linux-tools-* makedumpfile manpages-dev ssh-import-id linux-generic
        linux-firmware-qualcomm-misc linux-firmware-qualcomm-graphics linux-firmware-mellanox-spectrum
        linux-firmware-netronome linux-firmware-qlogic linux-firmware-marvell-prestera
        linux-firmware-intel-wireless linux-firmware-qualcomm-wireless linux-firmware-mediatek
        linux-firmware-broadcom-wireless linux-firmware-marvell-wireless firmware-sof-signed"
    # （上の最後の2行: 無線 LAN と、Intel のノートパソコンの音声（SOF）の firmware。Debian の BASE_LIST も入れていない。
    #   rescue なので外す（約250MB）。ノートパソコンで無線 LAN を使うなら、この2行から消す）
    # thermald: Intel のノートパソコンの温度の管理（ACPI の DPTF を読む）。Z390UD では起動に5回失敗し続けた（温度の保護は
    #   ハードウェアがする）
fi
# --- Debian 13 の NVIDIA（2026-11-26、直接のユーザー依頼）---
# nouveau では DP の音が鳴らなかった（上の Ubuntu の所と同じ、Z390UD・RTX3050）。trixie の 550.163.01（contrib・non-free）。
# カーネル側は open 版（nvidia-open-kernel-dkms、Turing 以降。GSP の firmware-nvidia-gsp は BASE_LIST にある）、
# -d が入れる描画の側は nvidia-driver（カーネル側は open 版で足りる）。nouveau を止める設定は _nvidia_module が入れる（Debian の物は nvidia-driver の alternatives にしか無い）。
# nouveau 用の firmware（firmware-misc-nonfree の nvidia/）は他の機器の firmware と一緒なので外さない（NVIDIA_NOUVEAU_FW=""）。
# ${RESCUE_GB}GB（rescue）のカーネルだけは nouveau のまま（2026-11-27、直接のユーザー判断。_nvidia_module）。
# 使わないなら、ここを消す（前に入れた分は -u の _nvidia_off が BASE から外す）
if [ ! "$ON_UBUNTU" ]; then
    # gcc・make・libc6-dev: dkms が組み立てに使う。--no-install-recommends では入らず、BASE.u に無いと -u の「BASE.u -p」で
    # 外れて、入れ直した時に「Failed CC sanity check」（gcc が無い）で組み立てられなかった（2026-11-27）
    NVIDIA_LIST="nvidia-open-kernel-dkms gcc make libc6-dev"
    NVIDIA_DESKTOP="nvidia-driver"
fi
# Debian の ${RESCUE_GB}GB-rescue も nvidia で描くか（2026-12-01、直接のユーザー依頼「4GB-rescueがnouveauの代わりにnvidiaドライバ版で
# 起動出来るかどうかだけ検証したい」）。y なら、${RESCUE_GB}GB のカーネルにも nvidia のモジュールを残し、土台に nouveau を
# 止める設定と firmware の nvidia/（GSP）も残す。img を作る間だけ NVIDIA_DESKTOP（描画の側、約360MB）を入れ（RESCUE_IMG_ONLY、
# 後で SSD の root から外す。NONE-KERNEL には nvidia を組み立てないので、残すと nouveau も止まる）。nouveau に戻すなら ""。
# 2026-12-01、直接のユーザー報告: Z390UD・RTX3050 で映像も音も最初から鳴り、/ の空きは 320M。起動してから firefox-esr を
# apt で入れても 26M 残って収まった（キャッシュは /home の側）。直接のユーザー判断でこの形（y）にする。
# 同日、RESCUE_EXCLUDE に /usr/share/doc・help を足して firefox-esr も img に入れる（初めは img を作る間だけ外していた）。
# rescue に何かを足して入らない時は、まず firefox-esr を諦める（RESCUE_IMG_PURGE に firefox-esr を足す）
RESCUE_NVIDIA=y
RESCUE_IMG_ONLY=""
if [ ! "$ON_UBUNTU" ] && [ "$RESCUE_NVIDIA" ] && [ "$NVIDIA_LIST" ]; then
    RESCUE_IMG_ONLY="$NVIDIA_DESKTOP"
fi
# --- ZFS（2026-11-28、直接のユーザー依頼: 外付けSSDの STORAGE を ZFS にして FreeBSD と共有する）---
# STRAGE が ZFS の時か ZFS の区画（blkid の zfs_member）がある時だけ、-u が BASE に入れる。作ったカーネル（+?gb）向けには
# zfs-dkms が組み立てる（_zfs_module。Ubuntu の配布のカーネルには付いてくるが、作ったカーネルには無い）。
# Debian は contrib（_apt_nvidia_components が足す）で、配布のカーネル（NONE-KERNEL）向けにも組み立てるので headers も。
# gcc・make・libc6-dev は NVIDIA_LIST と同じ理由（BASE.u に無いと外れて組み立てられない）。使わないなら ""
if [ "$ON_UBUNTU" ]; then
    ZFS_LIST="zfs-dkms zfsutils-linux gcc make libc6-dev"
else
    ZFS_LIST="zfs-dkms zfsutils-linux linux-headers-amd64 gcc make libc6-dev"
fi
readonly RESCUE_LIST RESCUE_LIST_NOREC RESCUE_LIST_X RESCUE_DEV_PURGE BASE_LIST JP_LIST NVIDIA_LIST NVIDIA_NOUVEAU_FW NVIDIA_DESKTOP RESCUE_KERNEL_DEV ZFS_LIST RESCUE_IMG_PURGE RESCUE_NVIDIA RESCUE_IMG_ONLY

_on_line() { # 現在のネット接続状態（readonly の $ON_LINE は起動時の値のまま）
    ip a | grep 'inet ' | grep global
}

_distro_kernels() { # 入っている配布のカーネルの版（7.3.0-15-generic・6.12.43+deb13-amd64 等）を古い順に。自前のもの（+4gb 等）は入らない
    dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'linux-image-*' 2>/dev/null | awk '$1 == "ii" {print $2}' | \
        sed -n -e 's/^linux-image-unsigned-//p' -e 's/^linux-image-//p' | grep -E '^[0-9].*-(generic|amd64)$' | sort -uV
}

_purge_old_kernels() { # 配布のカーネルのうち、動いているものと一番新しいもの以外を（image・modules・headers 等ごと）外す
    # 2026-12-11、直接のユーザー報告: H67M の Ubuntu で、インストーラのカーネル（7.3.0-9）と -u の更新で入った 7.3.0-15 が並び、
    # zfs-dkms が2つ分ビルドし、/ の空きが足りず 8GB の土台を /opt へ移せなかった。apt-get autoremove は1つ前のカーネルを残す
    # 決まりなので外れない。動いているカーネルは外さない（その ZFS 等のモジュールを使っている。新しい方で起動した後に外れる）
    local _new _v _b _pkgs=""

    _new=`_distro_kernels | tail -n1`
    for _v in `_distro_kernels`
    do
        if [ "$_v" = "$_new" ] || [ "$_v" = "$UNAME_R" ]; then
            continue
        fi
        _b=-`echo $_v | sed -e 's/-generic$//' -e 's/-amd64$//'` # 7.3.0-9（linux-headers-7.3.0-9 等も）
        _pkgs="$_pkgs `dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'linux-*' 2>/dev/null | \
            awk -v b="$_b" '$1 ~ /^(ii|rc)/ {i = index($2, b); e = i + length(b); if (i && (e > length($2) || substr($2, e, 1) == "-")) print $2}'`"
    done
    _pkgs=`echo $_pkgs`
    if [ "$_pkgs" ]; then
        echo "apt-get purge -y $_pkgs (old kernels)"
        env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_pkgs < /dev/null
    fi
    if [ "$_new" ] && [ "$_new" != "$UNAME_R" ] && [ "$ON_NONE" ]; then
        echo "$1: Running $UNAME_R, newest $_new: reboot (into $_new) before '. U -u'. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
}

_netplan_ether() { # Ubuntu: どの有線（名前が e*）でも DHCP で繋ぐ netplan の設定（$NETPLAN_ETHER）を置く。レンダラは他の設定のまま
    # （networkd か、デスクトップでは NetworkManager）。optional: 繋がっていない有線で起動を待たない
    # 2026-12-05、直接のユーザー報告: H67M の Ubuntu（4GB-rescue）で enp6s0 が DOWN のままネットに繋がらなかった（Debian では繋がった。Z390UD は Ubuntu でも繋がる）。Ubuntu の netplan の設定はインストーラが作った機械の有線の名前だけを書くので、名前の違う有線は誰も上げない（rescue は NetworkManager が無く networkd）
    # 2026-12-07、直接のユーザー依頼:「ASIX AX88179 USB 3.0 Gigabit Ethernetは認識するけどip aで繋がってない。`e*`のみでは不十分なので対応よろしく。」
    # 名前は enx8cae4cfddadd で e* に当たっていた。この設定が SSD の Ubuntu にまだ無かったのが原因なので、-u でも置く
    if [ ! "$ON_UBUNTU" ] || [ ! -d /etc/netplan ] || ! command -v netplan > /dev/null 2>&1; then
        return
    fi
    printf 'network:\n  version: 2\n  ethernets:\n    U-ethernet:\n      match:\n        name: "e*"\n      dhcp4: true\n      optional: true\n' > /tmp/netplan.$TMP_LABEL
    if ! cmp -s /tmp/netplan.$TMP_LABEL $NETPLAN_ETHER; then
        echo "create $NETPLAN_ETHER (e*: dhcp4)"
        cat /tmp/netplan.$TMP_LABEL > $NETPLAN_ETHER
        chmod 600 $NETPLAN_ETHER
    fi
    rm -f /tmp/netplan.$TMP_LABEL
}

_net_restart() {
    if [ "$ON_UBUNTU" ]; then
	_netplan_ether
	echo "netplan apply"
	netplan apply
    else
	systemctl restart networking.service
    fi
    sleep 3
}

_apt_sources_ubuntu() { # Ubuntu: deb822 形式で universe/multiverse と deb-src を有効化
    local _src=/etc/apt/sources.list.d/ubuntu.sources _uri _suite

    if [ ! -f $_src ]; then # debootstrap 直後は 1行形式の sources.list のみ
	_uri=`grep '^deb ' /etc/apt/sources.list 2>/dev/null | head -n1 | awk '{print $2}'`
	_suite=`grep '^deb ' /etc/apt/sources.list 2>/dev/null | head -n1 | awk '{print $3}'`
	if [ ! "$_uri" ]; then
	    _uri=http://archive.ubuntu.com/ubuntu
	fi
	if [ ! "$_suite" ]; then
	    _suite=`. /etc/os-release; echo $VERSION_CODENAME`
	fi
	echo "create $_src ($_suite)"
	cat <<EOF > $_src
Types: deb deb-src
URIs: $_uri
Suites: $_suite $_suite-updates $_suite-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb deb-src
URIs: http://security.ubuntu.com/ubuntu
Suites: $_suite-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
	if [ -f /etc/apt/sources.list ]; then
	    echo "mv /etc/apt/sources.list /etc/apt/sources.list.U-bak"
	    mv /etc/apt/sources.list /etc/apt/sources.list.U-bak
	fi
	apt update -y
    elif ! grep -q '^Types:.*deb-src' $_src || ! grep -q '^Components:.*universe' $_src; then
	echo "sed -i $_src (deb-src, universe multiverse)"
	sed -i $_src -e 's/^Types: deb$/Types: deb deb-src/' -e 's/^Components:.*/Components: main restricted universe multiverse/'
	apt update -y
    fi
}

_no_snap_ubuntu() { # snapd を禁止し、Firefox を Mozilla 公式 apt リポジトリから入れる設定
    if [ ! "$NO_SNAP" ] || [ -f /etc/apt/preferences.d/U-nosnap ]; then
	return
    fi
    echo "create /etc/apt/preferences.d/U-nosnap, U-mozilla"
    cat <<EOF > /etc/apt/preferences.d/U-nosnap
Package: snapd
Pin: release a=*
Pin-Priority: -10
EOF
    _is_inst wget +
    install -d -m 0755 /etc/apt/keyrings
    wget -q https://packages.mozilla.org/apt/repo-signing-key.gpg -O /etc/apt/keyrings/packages.mozilla.org.asc
    echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" > /etc/apt/sources.list.d/mozilla.list
    cat <<EOF > /etc/apt/preferences.d/U-mozilla
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
    apt update -y
}

_install_standard() { # 標準システムユーティリティをインストール
    if [ "$ON_UBUNTU" ]; then
	_apt_sources_ubuntu
	_no_snap_ubuntu
	echo "apt-get install -y $STD_LIST"
	apt-get install -y $STD_LIST
    else
	tasksel --task-packages standard 2>/dev/null | xargs apt install -y
    fi
}

_netplan_nm() { # Ubuntu: netplan のレンダラを NetworkManager に（on）／networkd に戻す（off）
    if [ ! -d /etc/netplan ] || [ ! "`command -v netplan`" ]; then
	return
    fi
    # デスクトップの包み（ubuntu-desktop-minimal 等）が /usr/lib/netplan/00-network-manager-all.yaml（renderer: NetworkManager）
    # を入れるのに、NetworkManager は推奨なので DESKTOP_APT_OPT（--no-install-recommends）では入らない。そのままだと netplan が
    # networkd 用の設定を書かず、誰も DHCP をしない（8GB-GNOME で enp5s0 にアドレスが付かず、ssh もできなかった）
    if [ "$1" = "on" ] && [ ! -f "$NETWORK_MANAGER_CONF" ] && [ "`netplan get 2>/dev/null | grep "renderer: NetworkManager"`" ]; then
	echo "apt-get install -y network-manager (netplan: renderer: NetworkManager)"
	apt-get install -y network-manager
    fi
    if [ "$1" = "on" ] && [ -f "$NETWORK_MANAGER_CONF" ]; then
	echo "create $NETPLAN_NM (renderer: NetworkManager)"
	printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > $NETPLAN_NM
	chmod 600 $NETPLAN_NM
	systemctl disable systemd-networkd.service systemd-networkd-wait-online.service 2>/dev/null
	systemctl enable NetworkManager.service 2>/dev/null
    elif [ "$1" = "off" ] && [ -f $NETPLAN_NM ] && [ ! -f "$NETWORK_MANAGER_CONF" ]; then
	echo "rm $NETPLAN_NM"
	rm -f $NETPLAN_NM
	systemctl enable systemd-networkd.service 2>/dev/null
    fi
    netplan generate # 反映は次回起動時（インストール中の接続は切らない）
}

_nvidia_desktop() { # -d: nvidia の描画の側（GBM・EGL・Xorg 用等。GNOME は無いとログイン画面が出ない）
    # 2026-11-26: 前は _desktop_ubuntu の中にあり、Debian の -d では入らなかった（8GB-GNOME の gdm が
    # 「[drm] Failed to open DRM device」「no screens found」で、画面は真っ暗にカーソルだけ）
    if [ "$NVIDIA_DESKTOP" ] && _nvidia_gpu && [ "`_is_inst ${NVIDIA_LIST%% *}`" ]; then
        echo "apt-get install -y --no-install-recommends $NVIDIA_DESKTOP"
        # noninteractive: open 版のモジュールでは xserver-xorg-video-nvidia が版を「for」と読み違え、
        # 「ロードした nvidia カーネルモジュールが一致しません」の問いで止まる（2026-11-26）
        env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $NVIDIA_DESKTOP < /dev/null
    fi
}

_desktop_ubuntu() { # Ubuntu: デスクトップ導入後の設定（on）／BASE へ戻した後の後始末（off）
    local _dm

    if [ "$1" = "on" ]; then
	_netplan_nm on
	if [ ! -L /etc/systemd/system/display-manager.service ]; then
	    for _dm in lightdm sddm gdm gdm3
	    do
		if [ "`systemctl list-unit-files --no-legend $_dm.service 2>/dev/null`" ]; then
		    echo "systemctl enable --force $_dm"
		    systemctl enable --force $_dm
		    break
		fi
	    done
	fi
	_nvidia_desktop
	echo "systemctl set-default graphical.target"
	systemctl set-default graphical.target
    else
	_netplan_nm off
	echo "systemctl set-default multi-user.target"
	systemctl set-default multi-user.target
    fi
}


_tmpfs_size() {
    local _used_tmpfs _used_devshm _sh
    local _df_line _tmpfs_free _shm _total_tmpfs=0
    local _used_total=$1 

    _sh=`grep ^SH= /opt/U.opt | awk -FSH= '{print $2}'`
    df | \
	while read _line
	do
	    if [ "$_used_total" ]; then
		if [ "$SHM_LIST" ] && [ "$MEM_TOTAL_GB" -ge "$RESCUE_GB" ]; then
		    for _shm in $SHM_LIST
		    do
			if [ "`echo $_line | awk '{print $6}'`" = "/${_shm}" ]; then
		    	    _used_tmpfs=`echo $_line | awk '{print $3}'`
			    _used_total=$((_used_total+_used_tmpfs))
			    echo $_used_total
			fi
		    done
		else
		    echo $_used_total
		fi
	    else
		if [ "`echo $_line | grep /dev/shm$`" ]; then
		    _tmpfs_free=`echo $_line | grep /dev/shm$ | awk '{print $2}'`
		fi
		_used_tmpfs=`echo $_line | grep ^tmpfs | awk '{print $3}'`
		_used_devshm=`echo $_line | grep ^/dev/shm | awk '{print $3}'`
		if [ "$_used_tmpfs" ]; then
		    _tmpfs_free=$((_tmpfs_free-_used_tmpfs))
		elif [ "$_used_devshm" ]; then
		    _tmpfs_free=$((_tmpfs_free-_used_devshm))
		fi
		echo $_tmpfs_free
	    fi
	done
}

_ask() { # read -p の代わり。$1 変数名、$2 問い、$3 --list・--ans= で答えが尽きた時の答え（既定は空＝選ばない・終える）
    # 前から使う時（usilic の RESCUE）: --ans=答え を問いの順に。答えが無ければ（--list だけなら一覧を出して）$3 で進む
    local _v

    if [ "$U_BATCH" ]; then
        if [ "$U_ANS" ]; then
            _v=${U_ANS%%|*}
            U_ANS=${U_ANS#*|}
        else
            _v=$3
        fi
        echo "$2$_v" > $U_TTY # （_list_parts は ` ` の中で呼ばれるので、標準出力へは出さない）
    else
        read -p "$2" _v < /dev/tty
    fi
    eval "$1=\$_v"
}

_page() { # $1 を、戻って読めるページャーで（usilic-py → ユーザーの usilic -c → less → more）
    # more は戻れず、-v で STRAGE の ls の後の df まで送ると終わってしまい、ls へ戻れなかった。usilic は q で終える
    # usilic は U.sh と同じ root で（SHELL も root。旧 tcb と同じく /root/.usilic ができてかまわない。前は /root に作らないよう
    # runuser -u $USR で一般ユーザーにしていた）。HOME は root のもの（/root）に。標準エラー出力は捨てる（最初の起動で HELP を
    # 組む groff の警告（cannot select font 'JPM'）が端末に出ないように）
    chmod 644 $1
    # usilic-py（Python 版）はページャーでなく、/mnt の (ls) の上に FILE で開く（USILIC_OPEN）。^G で /mnt へ出て、そのまま /mnt/番号 へ行ける
    # USILIC_FROM_U: usilic-py を ^J^R で終えると 3 で返る。終わった後に「. U」と同じ一覧を出し直す（U_AGAIN、main の後。
    # 2026-11-26、直接のユーザー依頼: シェルとファイル管理の行き来は、U.sh からは -v、usilic からは ^J^R）
    if [ -x /usr/local/bin/usilic-py ]; then
        env HOME=/root USILIC_OPEN=$1 USILIC_FROM_U=1 /usr/local/bin/usilic-py /mnt 2>/dev/null
        if [ $? -eq 3 ]; then
            U_AGAIN=y
        fi
    elif [ -x /home/$USR/.local/bin/usilic ]; then # C++ 版も ^J^R で 3 を返す（2026-11-26）
        env HOME=/root USILIC_FROM_U=1 /home/$USR/.local/bin/usilic -c $1 2>/dev/null
        if [ $? -eq 3 ]; then
            U_AGAIN=y
        fi
    elif [ -x /usr/bin/usilic ]; then # .deb（make deb）で入れたもの
        env HOME=/root USILIC_FROM_U=1 /usr/bin/usilic -c $1 2>/dev/null
        if [ $? -eq 3 ]; then
            U_AGAIN=y
        fi
    elif command -v less > /dev/null 2>&1; then
        less $1
    else
        $PAGER $1
    fi
}

_die() { # ログ（/tmp/log.*、$1 があれば足す）を出して U.sh を終える（main の最後と同じ出し方）
    if [ "$1" ]; then
	echo "$1" >> /tmp/log.$TMP_LABEL
    fi
    cd /opt
    grep -v '^ : ' /tmp/log.$TMP_LABEL | sed '/^$/d' > /tmp/tmp.$TMP_LABEL
    _save_log /tmp/tmp.$TMP_LABEL
    exit 1
}

_save_log() { # ログ $1 を出して /opt/U.log_日付 へ足す。RAMDISK なら DEBIAN区画の /opt/U.log_日付 へも（再起動で消えないように）
    local _log=U.log_`date "+%F"` _mounted=""

    if [ ! -s $1 ]; then
        return
    fi
    cat $1 | tee -a /opt/$_log
    if [ "$ON_RAMDISK" ]; then
        if mountpoint -q $MNT_DEBIAN; then
            _mounted=y
        elif ! _fs_try $LINENO mount $MNT_DEBIAN > /dev/null 2>&1; then
            return
        fi
        cat $1 >> $MNT_DEBIAN/opt/$_log
        if [ ! "$_mounted" ]; then
            umount $MNT_DEBIAN
        fi
    fi
}

_is_mounted() { # $1（マウントポイントか区画のデバイス名）がマウントされていれば真（/etc/mtab の文字列の一部ではなく、ちょうど同じもの）
    if [ -b "$1" ]; then
	awk -v d="$1" '$1 == d {f = 1} END {exit !f}' /proc/mounts
    else
	mountpoint -q "$1" 2>/dev/null
    fi
}

FS_TRY=""
_fs_try() { # _fs と同じだが、マウントできなくても U.sh を終えずに 1 を返す（起動の時の -r、一覧を作る時の仮のマウント等）
    local _r

    FS_TRY=y
    _fs "$@"
    _r=$?
    FS_TRY=""
    return $_r
}

_fs() { # mount・umount（$1 が数字なら行番号）。マウントできなければ、メッセージをログへ書いて U.sh を終える
    local _i _op _lineno _args="$1 $2 $3 $4 $5 $6 $7 $8 $9"
    local _mount_point=`echo $_args | awk '{print $NF}'`

    cd /opt
    if [ ! "$_mount_point" ] || [ "$_mount_point" = "/opt/" ] || [ -L "$_mount_point" ]; then
	return 0
    fi
    if [ "$KEEP_MNT_DEBIAN" ] && [ "$_mount_point" = "$MNT_DEBIAN" ]; then
	return 0
    fi
    if [ "`echo $1 | grep -E '^[0-9]+$'`" ]; then
	_lineno="${1}: "
	_args=`echo $_args | sed -e "s/$1 //"`
	_op=$2
    else
	_lineno=""
	_op=$1
    fi
    cat /dev/null > /tmp/tmp.$TMP_LABEL
    if [ "$_op" = "mount" ] && [ "$_mount_point" = "/mnt/zfs" ] && [ "$UUID" ]; then
	_zfs_import $UUID > /dev/null # ZFS の STRAGE は、プールを読み込んでから（fstab のデータセットで）
    fi
    if [ "$_op" = "mount" ]; then
	# 前にマウントしたもの（ループのイメージ等）が残っていれば外してから（外せない＝使用中なら、そのまま使う）
	if [ -d $_mount_point ]; then
	    umount $_mount_point 2>/dev/null
	else
	    mkdir -p $_mount_point > /tmp/tmp.$TMP_LABEL 2>&1
	fi
    fi
    for _i in `seq 1 2`
    do
	if [ -s /tmp/tmp.$TMP_LABEL ]; then
	    # 使用中（busy）で外せない umount は表に出さない（2026-11-25、直接のユーザー依頼: -v の後に $MNT_DEBIAN の中で
	    # シェルを開いていると（マウントを保つ使い方）、そこから動かした別のオプションの終わりの umount $MNT_DEBIAN が busy になる）
	    if [ "$_op" != "umount" ] || ! grep -q 'busy' /tmp/tmp.$TMP_LABEL; then
		echo "$_lineno`cat /tmp/tmp.$TMP_LABEL`"
	    fi
	    break
	fi
	if ( [ "$_op" = "mount" ] && _is_mounted $_mount_point ) || ( [ "$_op" = "umount" ] && ! _is_mounted $_mount_point ); then
	    break
	fi
	LC_ALL=C $_args > /tmp/tmp.$TMP_LABEL 2>&1 # busy を英語のまま見るため
	sleep 1
    done
    cd - > /dev/null
    if [ "$_op" = "mount" ] && ! _is_mounted $_mount_point; then
	echo "${_lineno}$_args: failed. `head -n1 /tmp/tmp.$TMP_LABEL`" >> /tmp/log.$TMP_LABEL
	if [ "$FS_TRY" ]; then
	    return 1
	fi
	_die
    fi
    return 0
}

# 2026-11-28、直接のユーザー依頼（外付けSSDのSTORAGEをZFSにして、FreeBSDとLinuxで共有する）: STRAGE に ZFS のプールも
# 選べるように。区画は blkid の TYPE=zfs_member、UUID はプールの guid（zpool import に渡せる）。UUID= では指せないので、
# /etc/fstab にはデータセット（プール名/data、無ければプール名）を書く。データセットは mountpoint=legacy にしておく
# （プールに書いたマウント先はどの OS でも同じになるので、OS ごとに fstab で決める）。マウントの前にプールを読み込む
# （-N: マウントしない、-f: FreeBSD 等で使ったまま export していなくても）
_zfs_ready() { # ZFS のモジュールと zpool が使えるか（無ければ zfsutils-linux を入れてみる。モジュールは zfs-dkms 等）
    # Debian は zfsutils-linux が zfs-dkms も入れ、zfs-dkms はライセンスの確認画面（whiptail）で OK を待つ。前は出力を捨てていたので
    # 画面が見えず、-a の一覧の途中で止まったように見えた（2026-11-30）。noninteractive で入れ、組み立て（数分）の出力は端末へ
    if [ ! "`_is_inst zfsutils-linux`" ]; then
        echo "apt-get install -y zfsutils-linux (DEBIAN_FRONTEND=noninteractive)" > $U_TTY
        DEBIAN_FRONTEND=noninteractive apt-get install -y zfsutils-linux > $U_TTY 2>&1
    fi
    command -v zpool > /dev/null 2>&1 || return 1
    modprobe zfs > /dev/null 2>&1 && return
    # 今のカーネルに ZFS のモジュールが無い（Debian 13 の配布のカーネルで、zfs-dkms も headers も入っていなかった、2026-11-30。
    # 作ったカーネル（+?gb）も）: headers（/opt の .deb か apt）と zfs-dkms を入れ、今のカーネル向けに組み立てる（数分）
    if [ ! -e /lib/modules/`uname -r`/build ]; then
        if [ "`ls /opt/linux-headers-\`uname -r\`_*.deb 2>/dev/null`" ]; then
            echo "dpkg -i /opt/linux-headers-`uname -r`_*.deb" > $U_TTY
            dpkg -i /opt/linux-headers-`uname -r`_*.deb > $U_TTY 2>&1
        else
            echo "apt-get install -y linux-headers-`uname -r`" > $U_TTY
            apt-get install -y linux-headers-`uname -r` > $U_TTY 2>&1
        fi
    fi
    if [ ! "`_is_inst zfs-dkms`" ]; then
        echo "apt-get install -y zfs-dkms (DEBIAN_FRONTEND=noninteractive)" > $U_TTY
        DEBIAN_FRONTEND=noninteractive apt-get install -y zfs-dkms > $U_TTY 2>&1
    else
        echo "dkms autoinstall -k `uname -r`" > $U_TTY
        dkms autoinstall -k `uname -r` > $U_TTY 2>&1
    fi
    modprobe zfs > /dev/null 2>&1
}

_zfs_pool() { # guid $1 のプールが読み込まれていれば、その名前を出す
    zpool list -H -o name,guid 2>/dev/null | awk -v g="$1" '$2 == g {print $1}'
}

_zfs_import() { # guid $1 のプールを読み込み（済んでいればそのまま）、名前を出す
    if [ ! "`_zfs_pool $1`" ] && _zfs_ready; then
        zpool import -N -f $1 > /dev/null 2>&1
    fi
    _zfs_pool $1
}

_zfs_boot_pool() { # プール $1 が OS の / のプールか（bootfs がある）
    local _b=`zpool get -H -o value bootfs $1 2>/dev/null`
    [ "$_b" ] && [ "$_b" != "-" ]
}

_zfs_dataset() { # guid $1 のプールの STRAGE にするデータセット（プール名/data があればそれ、無ければプール名）
    # OS の / のプール（bootfs のある FreeBSD の zroot 等）は STRAGE にしない。ここで読み込んだのなら export して戻す
    # （2026-11-29、zroot を選んだら読み込んだまま残った。FreeBSD を起動すると別のホストが使っているプールになる）
    local _pool=`_zfs_pool $1` _imported=""
    if [ ! "$_pool" ]; then
        _pool=`_zfs_import $1`
        _imported=1
    fi
    if [ ! "$_pool" ]; then
        return 1
    elif _zfs_boot_pool $_pool; then
        if [ "$_imported" ]; then
            zpool export $_pool
        fi
        return 1
    elif zfs list -H -o name $_pool/data > /dev/null 2>&1; then
        echo $_pool/data
    else
        echo $_pool
    fi
}

_strage_fstab() { # STRAGE の /etc/fstab の行（$1: UUID、$2: マウントポイント /mnt/種類）
    # 2026-12-11、直接のユーザー提案:「NONE-KERNEL時はSTRAGEがあれば常時マウントでもいいかもね」（H67M で、マウントしていない
    # /mnt/zfs から mv しようとして「No such file」）。noauto をやめて起動の時にマウントする。nofail で、STRAGE の無い機械
    # （rescue-USB を別の機械で起動した時等）でも起動は止まらない（UUID は 10 秒で諦める）。ZFS はプールの読み込み
    # （zfs-import.target）の後で。RAM の土台の fstab からは STRAGE の行を除いている（_tmp_debian の fgrep）ので、RAMDISK は前のまま
    local _dataset
    if [ "$2" = "/mnt/zfs" ]; then
        _dataset=`_zfs_dataset $1` && echo "$_dataset $2 zfs rw,nofail,x-systemd.requires=zfs-import.target 0 0"
    else
        echo "UUID=$1 $2 `echo $2 | awk -F/ '{print $3}'` rw,nofail,x-systemd.device-timeout=10s 0 2"
    fi
}

_is_inst() { # $1（パッケージ名、完全一致）が入っていれば「ii  $1」を出力。$2が「+」なら、無い時だけ入れる
    if dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed$'; then
        if [ ! "$2" ]; then
            echo "ii  $1"
        fi
    elif [ "$2" = "+" ]; then
        echo "apt-get install -y $1"
        apt-get install -y $1
    fi
}

_cwd_in() { # $1 の中にいる（カレントディレクトリがある）プロセスの「PID(名前)」
    local _p _d
    for _p in /proc/[0-9]*
    do
        _d=`readlink $_p/cwd 2>/dev/null`
        case "$_d" in
            $1|$1/*) echo "${_p#/proc/}(`cat $_p/comm 2>/dev/null`)" ;;
        esac
    done
}

_unmount_part() {
    local _partition _PART=$1

    cd /opt
    grep -F $_PART /etc/mtab | awk '{print $1}' | \
	while read _partition
	do
	    _fs $LINENO umount $_partition
	done
}

_dd_build_img() {
    # dd で 0 を書かず、中身の無いファイルにする（mkfs.ext4 が要る所だけ書く。USB等の遅いSTRAGEで数分短くなる）
    mkdir -p $strage_opt
    echo "truncate -s $((BUILD_IMG_KB*1000)) $strage_opt/$BUILD.img"
    truncate -s $((BUILD_IMG_KB*1000)) $strage_opt/$BUILD.img
    echo "mkfs.ext4 -q $strage_opt/$BUILD.img"
    mkfs.ext4 -q $strage_opt/$BUILD.img
}

_mount_build_img() { # ビルド用イメージ（$BUILD.img）はSTRAGEにだけ置く（DEBIAN区画には置かない、圧縮した控えも作らない）
    local _build_img_kb

    _fs $LINENO mount $mnt_strage
    if [ -f $strage_opt/$BUILD.img ]; then
	_build_img_kb=$((`ls -l $strage_opt/$BUILD.img | awk '{print $5}'`/1000))
    else
	_build_img_kb=0
    fi
    if [ "$_build_img_kb" -lt "$BUILD_IMG_KB" ]; then # 無いか、BUILD_IMG_GB より小さい（壊れた、またはBUILD_IMG_GBを増やした）
	rm -f $strage_opt/$BUILD.img
	_dd_build_img
    fi
    _fs $LINENO umount $OPT_BUILD
    echo "mount -o loop $strage_opt/$BUILD.img $OPT_BUILD"
    _fs $LINENO mount -o loop $strage_opt/$BUILD.img $OPT_BUILD
}

_mount_source_img() { # 8GB より小さい RAMDISK（4GB-base）では、ソース（/usr/src）を tmpfs ではなく STRAGE の ${BUILD}_SRC.img に置く。
    # RAMDISK とソースの tmpfs で、メモリ 8GB のマシンの空きが 1GB 足らずになり、-j1 でも cc1 が OOM で落ちた（2026-12-15）
    local _img=$strage_opt/${BUILD}_SRC.img _kb=0 _want_kb=$((${SRC_IMG_GB:-3}*1000*1000))

    [ -f $_img ] && _kb=$((`ls -l $_img | awk '{print $5}'`/1000))
    if [ "$_kb" -lt "$_want_kb" ]; then
	rm -f $_img
	echo "truncate -s $((_want_kb*1000)) $_img"
	truncate -s $((_want_kb*1000)) $_img
	echo "mkfs.ext4 -q $_img"
	mkfs.ext4 -q $_img
    fi
    _fs $LINENO umount /usr/src # 前の -k の tmpfs
    echo "mount -o loop $_img /usr/src"
    _fs $LINENO mount -o loop $_img /usr/src
}

# --- -u の区切りごとの経過時間（/opt/U_update.log、マニュアルの目安用。動きには関わらない）
LAP_START=""
LAP_PREV=""
_hms() { # $1 秒 -> h:mm:ss
    printf '%d:%02d:%02d' $(($1/3600)) $(($1%3600/60)) $(($1%60))
}

_lap_start() { # $1 オプション。機械の素性を見出しにして測り始める
    LAP_START=`date +%s`
    LAP_PREV=$LAP_START
    {
	echo
	echo "=== U.sh $1 `date '+%F %T'` `hostname` (`grep -m1 'model name' /proc/cpuinfo | sed -e 's/.*: //'`, `nproc` threads, ${MEM_TOTAL_GB}GB, BUILD_IMG_GB=$BUILD_IMG_GB, STRAGE=`findmnt -no SOURCE,FSTYPE --target $mnt_strage 2>/dev/null | head -n1`) ==="
	echo "time      +lap     total    step"
    } >> /opt/U_update.log
}

_lap() { # $1 区切りの名前（_lap_start の後だけ記録）
    local _now

    if [ ! "$LAP_START" ]; then
	return
    fi
    _now=`date +%s`
    printf '%s  %s  %s  %s\n' "`date +%T`" "`_hms $((_now-LAP_PREV))`" "`_hms $((_now-LAP_START))`" "$1" | tee -a /opt/U_update.log
    LAP_PREV=$_now
}

_echo_error() {
    if [ "$2" ]; then
	echo $1 : $2
    else
	echo $1
    fi
    
}

_compile() {
    local _new_kb _new_config _new_version _src_tmpfs_size
    local _new_gb _build_img_kb _skip_config
    local _TMPFS_OPT="-o size=${TMPFS_KB}K"

    if [ "$2" = "." ]; then
	_new_kb=$((RAMDISK_GB*1000*1000))
	_new_config=config-$UNAME_R
	_new_version="+${RAMDISK_GB}gb" #_20)　カーネル名からRAMDISKサイズを取得するための変数$_new_version（｢+4gb｣）を設定
    elif [ "$2" = "-" ]; then
	_new_kb=""
	_new_config=`dpkg -l | grep linux-image | awk '{print $2}' | grep "$KERNEL_VERSION" | grep amd64 | sort -r | sed -e 's/linux\-image/config/' | head -n1`
	if [ "$3" ]; then
	    _new_version=-${3}
	elif [ "$ON_UBUNTU" ]; then
	    _new_version=-generic
	else
	    _new_version=-amd64
	fi
    elif expr "$2" : "[0-9]*$" > /dev/null; then
	_new_gb=$2
	_new_kb=$((_new_gb*1000*1000))
	_new_config=""
	_new_version="+${_new_gb}gb" #_20)　カーネル名からRAMDISKサイズを取得するための変数$_new_version（｢+4gb｣）を設定
    else
	echo "$1: Please type '. U -k (.)(-)(??)'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    _skip_config=$3
    _fs $LINENO mount $MNT_DEBIAN
    _mount_build_img
    apt update
    apt $BUILD_LIST -y 2>/tmp/error.$TMP_LABEL
    # rescue だけの土台（4GB-base 等）では、RESCUE_BASE_EXCLUDE で外した gcc の中身（cc1 等）を入れ直す。パッケージは「入っている」
    # ことになっていて build-dep では戻らない（2026-12-15）
    if [ "`gcc -print-prog-name=cc1 2>/dev/null`" = cc1 ]; then
	apt-get install -y --reinstall -o 'Dpkg::Options::=--path-exclude=/usr/share/doc/*' `grep -lE '^(/usr)?/lib(exec)?/gcc/.' /var/lib/dpkg/info/*.list | sed -e 's|.*/||' -e 's|\.list$||'`
    fi
    local _src_on_strage=""
    if [ "$ON_RAMDISK" ] && [ "$RAMDISK_GB" -lt 8 ]; then
	_src_on_strage=1
	_mount_source_img
    fi
    #_19)　buildイメージ位置（の相違による新規コンパイルを回避）を固定化するためloopデバイスとしてマウント
    # libncurses-dev も見る: 4GB-base ではソースが STRAGE に残るので、再起動の後は「ソースがある」のに menuconfig に要る
    # libncurses-dev が無かった（2026-12-15）
    if [ ! -e /usr/src/$LINUX_SOURCE ] || [ ! "`_is_inst make`" ] || [ ! "`_is_inst libncurses-dev`" ]; then
	apt update
	apt install -y fakeroot libncurses-dev
	if [ -s /tmp/error.$TMP_LABEL ] && [ "$PURGE_LIST" ]; then
	    echo "$1: `cat /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
	    dpkg --purge $PURGE_LIST
	fi
	if [ ! -e /usr/src/$LINUX_SOURCE ]; then
	    echo "cd /usr"
	    cd /usr
	    if [ ! "$_src_on_strage" ]; then
		echo "umount /usr/src"
		_fs $LINENO umount /usr/src
	    fi
	    if [ "$ON_UBUNTU" ]; then
		if [ "$MEM_TOTAL_GB" -ge 8 ] && [ ! "$_src_on_strage" ]; then
		    echo "mount -t tmpfs -o size=2200000K /dev/shm /usr/src"
		    _fs $LINENO mount -t tmpfs -o size=2200000K /dev/shm /usr/src
		fi
		if [ "`dpkg -l | grep linux-source 2>/dev/null`" ]; then
		    echo "dpkg --purge linux-source linux-source-$KERNEL_VERSION"
		    dpkg --purge linux-source linux-source-$KERNEL_VERSION
		fi
		echo "apt install -y linux-source"
		apt install -y linux-source linux-source
		echo "cd /usr/src"
		cd /usr/src
		mv $LINUX_SOURCE/$LINUX_SOURCE.tar.bz2 ..
		echo "Extracting $LINUX_SOURCE.tar.bz2 ..."
		tar xfj ../$LINUX_SOURCE.tar.bz2
		rm ../$LINUX_SOURCE.tar.bz2
	    elif [ "$ON_RAMDISK" ] || [ "$ON_WSL" ] || ( [ "$ON_NONE" ] && [ "$MEM_TOTAL_GB" -ge 8 ] ); then
		if [ ! "$_src_on_strage" ]; then
		    echo "mount -t tmpfs -o size=2200000K /dev/shm /usr/src" # Debian 13（6.12）では 1600000K では不足
		    _fs $LINENO mount -t tmpfs -o size=2200000K /dev/shm /usr/src
		fi
		if [ "`dpkg -l | grep linux-source 2>/dev/null`" ]; then
		    echo "dpkg --purge linux-source linux-source-$KERNEL_VERSION linux-config-$KERNEL_VERSION"
		    dpkg --purge linux-source linux-source-$KERNEL_VERSION linux-config-$KERNEL_VERSION
		fi
		echo "apt install -y linux-source"
		apt install -y linux-source
		echo "cd /usr/src"
		cd /usr/src
		echo "Extracting $LINUX_SOURCE.tar.xz ..."
		xzcat $LINUX_SOURCE.tar.xz | tar xf -
		xzcat $LINUX_CONFIG/$CONFIG_NONE.xz > CONFIG_NONE
		rm $LINUX_SOURCE.tar.xz $LINUX_CONFIG/$CONFIG_NONE.xz
	    fi
	fi
	df
	_lap "$LINUX_SOURCE -> /usr/src"
    fi
    echo "cd /usr/src/$LINUX_SOURCE"
    if ! cd /usr/src/$LINUX_SOURCE; then # 展開に失敗（版の食い違い等）。make 等を続けても全部失敗するだけなので止める（2026-11-25）
	echo "$1: /usr/src/$LINUX_SOURCE: No such directory : $LINENO" | tee -a /tmp/log.$TMP_LABEL
	return 1
    fi
    if [ ! -f .config ]; then
	if [ "$_new_config" ]; then
	    echo "cp $MNT_DEBIAN/boot/$_new_config .config"
	    cp $MNT_DEBIAN/boot/$_new_config .config
	else
	    if [ "$ON_UBUNTU" ]; then
		echo "cp $MNT_DEBIAN/boot/$LINUX_CONFIG .config"
		cp $MNT_DEBIAN/boot/$LINUX_CONFIG .config
	    else
		echo "cp ../CONFIG_NONE .config"
		cp ../CONFIG_NONE .config
	    fi
	    sed -i .config \
		-e "s/CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y/# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT is not set/" \
		-e s/CONFIG_BLK_DEV_RAM=m/CONFIG_BLK_DEV_RAM=y/ \
		-e s/CONFIG_EXT4_FS=m/CONFIG_EXT4_FS=y/
	fi
	if [ "$_new_kb" ]; then
	    sed -i .config -e s/`grep CONFIG_BLK_DEV_RAM_SIZE= .config`/CONFIG_BLK_DEV_RAM_SIZE=$_new_kb/
	else
	    sed -i .config \
		-e "s/CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT=y/# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT is not set/"
	fi
	if [ "$ON_UBUNTU" ]; then
	    sed -i .config \
	    -e "s/CONFIG_INPUT_EVBUG=m/CONFIG_INPUT_EVBUG=n/" \
	    -e "s/debian\/canonical\-certs\.pem//" \
	    -e "s/debian\/canonical\-revoked\-certs\.pem//" \
	    -e "s/CONFIG_DEBUG_INFO_BTF=y/CONFIG_DEBUG_INFO_BTF=n/" \
	    -e "s/CONFIG_DEBUG_INFO_DWARF5=y/CONFIG_DEBUG_INFO_DWARF5=n/"
	fi
	if [ "$_skip_config" = "/" ]; then #_21)　BASE環境構築中、新規config設定への差分（make oldconfig）および個別設定（make menuconfig）はスキップ
	    echo 'make oldconfig'
	    make oldconfig <<EOF




EOF
	else
	    if [ "$2" != "." ]; then
		echo "make oldconfig"
		make oldconfig
	    fi
	    echo "make menuconfig"
	    make menuconfig
	fi
	echo "cp .config .."
	cp .config ..
	echo "make mrproper"
	make mrproper
	echo "cp ../.config ."
	cp ../.config .
    fi
    echo "ln -sf $OPT_BUILD /usr/src"
    ln -sf $OPT_BUILD /usr/src
    echo "mv -fv .config ../build"
    mv -fv .config ../build
    # デバッグ情報排除指定（choice: NONE / TOOLCHAIN_DEFAULT / DWARF4 / DWARF5 を全部切って NONE を明示）
    echo "scripts/config --file ../build/.config --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT --disable DEBUG_INFO_DWARF4 --disable DEBUG_INFO_DWARF5 --enable DEBUG_INFO_NONE"
    scripts/config --file ../build/.config --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT --disable DEBUG_INFO_DWARF4 --disable DEBUG_INFO_DWARF5 --enable DEBUG_INFO_NONE
    # モジュールを1つずつ署名しない（MODULE_SIG_ALL、署名は1つ数百バイト）。MODULE_SIG（署名の確かめ）は残し、
    # 署名の無いモジュールも読み込む（MODULE_SIG_FORCE は元から無効。読み込むとカーネルが「tainted」になるだけ）
    echo "scripts/config --file ../build/.config --disable MODULE_SIG_ALL"
    scripts/config --file ../build/.config --disable MODULE_SIG_ALL
    if [ "$KERNEL_DISABLE" ]; then # 今では使われないもの等を外す（/lib/modules を小さく）
        echo "scripts/config --file ../build/.config --disable" $KERNEL_DISABLE
        scripts/config --file ../build/.config `for _c in $KERNEL_DISABLE; do printf -- '--disable %s ' $_c; done`
    fi
    if [ "$KERNEL_ENABLE" ]; then
        echo "scripts/config --file ../build/.config --enable" $KERNEL_ENABLE
        scripts/config --file ../build/.config `for _c in $KERNEL_ENABLE; do printf -- '--enable %s ' $_c; done`
    fi
    if [ "$ON_UBUNTU" ]; then # Ubuntu の署名鍵（debian/canonical-*.pem）はソースに含まれないので常に空にする
	echo "scripts/config --file ../build/.config --set-str SYSTEM_TRUSTED_KEYS '' --set-str SYSTEM_REVOCATION_KEYS ''"
	scripts/config --file ../build/.config --set-str SYSTEM_TRUSTED_KEYS "" --set-str SYSTEM_REVOCATION_KEYS ""
    fi
    echo "make O=../build/ olddefconfig"
    make O=../build/ olddefconfig
    # 同時に動かす数（9まで）。1つに約600MBとして空きメモリから（メモリ8GBの4GB-baseでは、-j9 で cc1 が OOM で止められた。2026-12-15）
    local _jobs=$((`awk '/^MemAvailable:/{print $2}' /proc/meminfo` / 600000))
    [ "$_jobs" -ge 1 ] || _jobs=1
    [ "$_jobs" -le 9 ] || _jobs=9
    echo "make -j$_jobs O=../build/ LOCALVERSION=$_new_version"
    make -j$_jobs O=../build/ LOCALVERSION=$_new_version
    echo "make modules -j$_jobs O=../build/ LOCALVERSION=$_new_version"
    make modules -j$_jobs O=../build/ LOCALVERSION=$_new_version
    # INSTALL_MOD_STRIP=1: モジュールのシンボルは外す（RAM-*-base.gz を小さく）。DPKG_FLAGS=-d: ビルドに要るものの確かめを
    # しない（Ubuntu で GNU 版の coreutils に入れ替えた後、dpkg-checkbuilddeps が「unmet build dependencies:
    # coreutils-from-uutils」で止まった。必須の包みの一覧が uutils の時のままらしい。要るものは BUILD_LIST の build-dep で入れてある）
    echo "make bindeb-pkg INSTALL_MOD_STRIP=1 DPKG_FLAGS=-d O=../build/ LOCALVERSION=$_new_version"
    make bindeb-pkg INSTALL_MOD_STRIP=1 DPKG_FLAGS=-d O=../build/ LOCALVERSION=$_new_version
    _lap "linux-image-*$_new_version .deb"
    if [ ! "`ls /opt/linux-image-*${_new_version}_*.deb 2>/dev/null`" ]; then # make が失敗した（印を付けない）
	echo "$1: linux-image-*${_new_version}_*.deb: not created. : $LINENO" | tee -a /tmp/log.$TMP_LABEL
	_fs $LINENO umount $OPT_BUILD
	_fs $LINENO umount $MNT_DEBIAN
	return 1
    fi
    # .deb は STRAGE へ置く（2026-12-15。SSD の /opt に置くと、-u が配布のカーネルの分と両方の土台を作り、Ubuntu の /（14G）が
    # 99% になった。使う時は SSD の /opt へ移す）。移すのは今作ったものだけ（NONE-KERNEL では /opt は SSD で、*.deb だと
    # 入れ替えて使っている他の大きさのカーネルや usilic_*.deb まで移した）
    local _debs="/opt/linux-*${_new_version}_*.deb /opt/linux-libc-dev_*.deb /opt/linux-upstream_*"
    if [ "$mnt_strage" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
	mkdir -p $strage_opt
	echo "mv $_debs $strage_opt"
	mv $_debs $strage_opt
    elif [ ! -L $MNT_DEBIAN ]; then
	echo "mv $_debs $MNT_DEBIAN/opt"
	mv $_debs $MNT_DEBIAN/opt
    fi
    _fs $LINENO umount $OPT_BUILD
    _fs $LINENO umount $MNT_DEBIAN
}

_correct_uuid() { # ファイル$1の中の、区画$2のUUIDを区画$3のUUIDへ。$4（EFI区画）があれば$1をfstabとして/boot/efiの行を作り直す
    local _uuid_1=`blkid -c /dev/null -s UUID -o value $2`
    local _uuid_2=`blkid -c /dev/null -s UUID -o value $3`

    if [ ! "$_uuid_1" ] || [ ! "$_uuid_2" ]; then
        echo "_correct_uuid: $2 $3: UUID not found. : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        return 1
    fi
    echo "sed $1 -e s/$_uuid_1/$_uuid_2/g"
    sed $1 -e "s/$_uuid_1/$_uuid_2/g" > /tmp/uuid.$TMP_LABEL
    if [ "$4" ]; then
        grep -ve /boot/efi -ve /mnt/cifs -ve /mnt/ext4 -ve /mnt/ntfs -ve /mnt/exfat -ve /mnt/zfs /tmp/uuid.$TMP_LABEL > $1
        echo "UUID=`blkid -c /dev/null -s UUID -o value $4` /boot/efi vfat umask=0077 0 1" >> $1
    else
        cat /tmp/uuid.$TMP_LABEL > $1 # mv だと40_customの実行権が消える
    fi
}

_u_base_sh() { # /etc/u-base/u-base.sh の中身（Python 版の data/u-base.sh と同じ）
    cat <<'EOF'
#!/bin/sh
# U.sh -u が作る（/etc/u-base/u-base.sh、RAM-*-loader.img の中では /usr/bin/u-base.sh）。
# 起動オプション u_base= があれば、initramfs の中で u_root= の区画をマウントし、RAM の土台（u_base=/opt/RAM-*-base。
# 拡張子が無ければ .lz4、無ければ .gz）を /dev/ram0 へ展開する。root=/dev/ram0 は、その後でいつもどおりマウントされる。
# GRUB は小さな initramfs（RAM-*-loader.img）だけを読めばよい（BIOS の GRUB 2.12 以降は initrd を約896MiBより下の
# ひと続きの空きに置くので、Sandy Bridge の機械（512MiB と 1GiB の所が予約）では土台が読めなかった。2026-12-04）

base=`sed -n 's/.*u_base=\([^ ]*\).*/\1/p' /proc/cmdline`
[ -n "$base" ] || exit 0
uuid=`sed -n 's/.*u_root=\([^ ]*\).*/\1/p' /proc/cmdline`
part=/u-part

stop() { # 起動できない: 知らせて Enter を待ち、再起動する（root=/dev/ram0 が空のまま進むと panic になる）
    echo "u-base: $1"
    echo "Press Enter to reboot."
    read _x < /dev/console
    echo b > /proc/sysrq-trigger
    sleep 60
}

[ -b /dev/ram0 ] || stop "/dev/ram0: not found (CONFIG_BLK_DEV_RAM)"
dev=/dev/disk/by-uuid/$uuid
i=0
while [ ! -b "$dev" ]; do # USB 等は見えるまで時間がかかる（60秒まで）
    i=$((i + 1))
    [ $i -le 600 ] || stop "u_root=$uuid: not found"
    sleep 0.1
done
mkdir -p $part
# 配布のカーネルでは ext4 もモジュール。initramfs-tools（Debian）の mount は自分では読み込まず「Invalid argument」になった（項目1606）
modprobe ext4 2>/dev/null
mount -t ext4 -o ro "$dev" $part || mount -o ro "$dev" $part || stop "mount $dev: failed"
f=""
stem=${base%.gz}
stem=${stem%.lz4}
# 選んだ形が無ければ、もう一方の形で（「(xz)」で .gz を STRAGE へ逃がしてあり .lz4 だけの時等。2026-12-05、直接のユーザー報告）
for c in "$base" "$stem.lz4" "$stem.gz"; do
    if [ -f "$part$c" ]; then
        f=$part$c
        break
    fi
done
if [ ! "$f" ]; then
    echo "u-base: $dev (`readlink -f $dev`):" # 何があるかを見せる（2026-12-05、見つからなかった時に調べられるように）
    ls -l $part/opt/ 2>&1 | head -n 20
    umount $part
    stop "$stem(.lz4/.gz): not found in /opt of u_root=$uuid"
fi
xz=/usr/bin/xz # busybox の xz ではなく（-T0）
[ -x $xz ] || xz=xz
lz4=/usr/bin/lz4
[ -x $lz4 ] || lz4=lz4
echo "u-base: ${f#$part} -> /dev/ram0 ..."
case $f in
*.lz4) $lz4 -dc "$f" > /dev/ram0 ;;
*) $xz -T0 -dc "$f" > /dev/ram0 2>/dev/null || gzip -dc "$f" > /dev/ram0 ;; # .gz は中身が xz（2026-12-02 より前は gzip）
esac
r=$?
umount $part
[ $r = 0 ] || stop "${f#$part}: could not be extracted to /dev/ram0"
echo "u-base: done"
exit 0
EOF
}

_u_base_module_setup() { # dracut の 98u-base/module-setup.sh
    cat <<'EOF'
#!/bin/bash
# U.sh -u が作る（dracut のモジュール 98u-base）。RAM-*-loader.img を作る時だけ組み込む（dracut --add u-base）。
# initramfs の中で RAM の土台を /dev/ram0 へ展開する（u-base.sh）

check() {
    return 255 # ふだんの initrd（/boot/initrd.img-*）には入れない
}

depends() {
    echo "systemd"
}

install() {
    inst_multiple sed mount umount mkdir sleep ls head readlink
    inst_multiple xz lz4 # 無ければ作れない（-u は「(GRUB)」の形に戻す）
    inst_multiple -o gzip
    inst_simple "$moddir/u-base.sh" /usr/bin/u-base.sh
    inst_simple "$moddir/u-base.service" "${systemdsystemunitdir}/u-base.service"
    mkdir -p "${initdir}/${systemdsystemunitdir}/initrd.target.wants"
    ln -sf ../u-base.service "${initdir}/${systemdsystemunitdir}/initrd.target.wants/u-base.service"
}
EOF
}

_u_base_service() { # dracut の 98u-base/u-base.service
    cat <<'EOF'
[Unit]
Description=Extract the RAM base (u_base=) to /dev/ram0
DefaultDependencies=no
ConditionKernelCommandLine=u_base
After=systemd-udevd.service systemd-udev-trigger.service
Before=initrd-root-device.target systemd-fsck-root.service sysroot.mount

[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutSec=0
StandardInput=tty
StandardOutput=tty
TTYPath=/dev/console
ExecStart=/usr/bin/u-base.sh
EOF
}

_u_base_hook() { # initramfs-tools の hooks/u-base
    cat <<'EOF'
#!/bin/sh
# U.sh -u が作る（initramfs-tools の hooks/u-base、RAM-*-loader.img を作る時の設定のディレクトリにだけ置く）
PREREQ=""
prereqs() { echo "$PREREQ"; }
case $1 in
prereqs) prereqs; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
copy_file script /etc/u-base/u-base.sh /usr/bin/u-base.sh
for b in /usr/bin/xz /usr/bin/lz4; do
    if [ -x $b ]; then
        copy_exec $b $b
    fi
done
manual_add_modules brd ext4 # 配布のカーネルではモジュール（読み込むのは init-premount/u-base で、u_gb= の大きさで）
exit 0
EOF
}

_u_base_premount() { # initramfs-tools の scripts/init-premount/u-base
    cat <<'EOF'
#!/bin/sh
# U.sh -u が作る（initramfs-tools の scripts/init-premount/u-base）。root=/dev/ram0 をマウントする前に土台を展開する
PREREQ="udev"
prereqs() { echo "$PREREQ"; }
case $1 in
prereqs) prereqs; exit 0 ;;
esac
gb=`sed -n 's/.*u_gb=\([0-9]*\).*/\1/p' /proc/cmdline`
if [ -n "$gb" ]; then # 配布のカーネル: brd（/dev/ram0）を u_gb= GB で（-k のカーネルは組み込みで、大きさも決めてある）
    modprobe brd rd_nr=1 rd_size=$((gb * 1000000))
    udevadm settle --timeout=10
fi
/usr/bin/u-base.sh
exit 0
EOF
}

_ram_loader() { # $1（カーネル）で、RAM の土台を /dev/ram0 へ展開する小さな initramfs（/opt/RAM-$1-loader.img）を作る
    # 2026-12-04、直接のユーザー報告・依頼: BIOS の H67M（i7-3770、Sandy Bridge）で、Ubuntu の RAM-*-base（約670MiB）が
    # 「couldn't find suitable memory target」で読めなかった。BIOS の GRUB 2.12 以降は initrd を約896MiBより下のひと続きの
    # 空きに置くが、lsmmap では 512MiB（2MiB）と 1GiB（4KiB）の所が予約されていて、一番大きな空きでも約480MiBだった
    # （Sandy Bridge の内蔵GPUのため）。GRUB にはこれ（数十MB）だけを読ませ、土台は initramfs の中でカーネルが区画から読んで
    # 展開する（u-base.sh、起動オプション u_base=）。dracut があれば dracut（Ubuntu）、無ければ initramfs-tools（Debian）で
    local _img=/opt/RAM-$1-loader.img _dir=/etc/u-base _mod=/usr/lib/dracut/modules.d/98u-base _conf _r

    mkdir -p $_dir
    _u_base_sh > /tmp/u-base.$TMP_LABEL
    if ! cmp -s /tmp/u-base.$TMP_LABEL $_dir/u-base.sh; then
        cat /tmp/u-base.$TMP_LABEL > $_dir/u-base.sh
        chmod 755 $_dir/u-base.sh
    fi
    rm -f /tmp/u-base.$TMP_LABEL
    if [ -f $_img ] && [ $_img -nt /boot/vmlinuz-$1 ] && [ $_img -nt $_dir/u-base.sh ]; then
        return
    fi
    _is_inst lz4 + # 展開に使う lz4・xz を必ず入れる（Z390UD で lz4 が入っておらず「lz4: not found」になった。2026-12-05、直接のユーザー報告）
    _is_inst xz-utils +
    if [ "`_is_inst dracut`" ]; then
        mkdir -p $_mod
        _u_base_module_setup > $_mod/module-setup.sh
        _u_base_service > $_mod/u-base.service
        cp $_dir/u-base.sh $_mod/u-base.sh
        chmod 755 $_mod/module-setup.sh $_mod/u-base.sh
        echo "dracut --force --no-hostonly --add u-base --omit \"$U_BASE_OMIT\" $_img $1"
        dracut --force --no-hostonly --add u-base --omit "$U_BASE_OMIT" $_img $1
        _r=$?
    else
        _conf=$_dir/initramfs-tools # ふだんの /etc/initramfs-tools には足さない
        rm -rf $_conf
        cp -a /etc/initramfs-tools $_conf
        mkdir -p $_conf/hooks $_conf/scripts/init-premount
        _u_base_hook > $_conf/hooks/u-base
        _u_base_premount > $_conf/scripts/init-premount/u-base
        chmod 755 $_conf/hooks/u-base $_conf/scripts/init-premount/u-base
        sed -i $_conf/initramfs.conf -e 's/^MODULES=.*/MODULES=most/' # どの機械でも（USB 等）
        echo "mkinitramfs -d $_conf -o $_img $1"
        mkinitramfs -d $_conf -o $_img $1
        _r=$?
    fi
    if [ "$_r" != 0 ] || [ ! -f $_img ]; then
        rm -f $_img
        echo "-u: $_img: not made ('RAM-$1-base' loads the base with GRUB). : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
}

_ram_entry() { # RAM-$1-base の起動項目を40_customへ（u_root= は rc.local が $MNT_DEBIAN の区画として使う）
    # Ubuntu の GRUB（2.14、UEFI）は、読み込むファイルを TPM に記録するために initrd を丸ごともう一度読み込むので、
    # RAM-*-base.gz（600MB 前後）で「out of memory」になった（Debian の GRUB では読めた）。UEFI の時は tpm を外す
    # 2026-12-01、直接のユーザー判断: RAM の土台の .lz4（RAM_BASE_MORE）があればそちらを既定にする（xz より展開が速い。Z390UD
    # で起動した）。.lz4 は xz より大きく、GRUB で読めない時のために .gz（中身は xz）を読む「RAM-$1-base (xz)」も足す
    # （_entry_titles で「RAM-*+?gb-base」を探す所には当たらない）
    # 2026-12-04: 読み込み用の initramfs（/opt/RAM-$1-loader.img、_ram_loader）があれば、GRUB はそれだけを読み、土台は
    # initramfs の中で展開する（u_base=、.lz4 が無ければ .gz）。「(xz)」は .gz を。GRUB が土台を initrd として読む前の形も
    # 「(GRUB)」として残す。無ければ前の形（「RAM-$1-base」と「(xz)」）。作るたびに、この3つを除いてから書き直す
    local _tpm="" _initrd="	if [ -f /opt/RAM-$1-base.lz4 ]; then initrd /opt/RAM-$1-base.lz4; else initrd /opt/RAM-$1-base.gz; fi"
    local _xz="RAM-$1-base (xz)" _grub="RAM-$1-base (GRUB)" _load
    # 2026-12-04、直接のユーザー報告: BIOS の H67M で Ubuntu の USB の RAM-*-base（.lz4・(xz) とも）が「error: couldn't find suitable
    # memory target.」になり、GRUB の「Press any key to continue...」は 10 秒で切れて（grub_wait_after_message()）、initrd の無い
    # まま起動して panic していた。ユーザーから依頼があった（直接）:「Press...のところで待ち続けるようにはできない？」。GRUB の待ち
    # 時間は変えられないので、initrd の行の直後で $?（直前のコマンドの終わりの値）を見て、失敗していれば Enter を待って再起動する
    # （panic まで進まない。Ctrl+Alt+Del も効く）。前に作った項目にも足す
    local _check='	if [ "$?" != 0 ]; then echo "The initrd could not be loaded. Press Enter to reboot."; read; reboot; fi'

    if [ "$ON_UBUNTU" ]; then
        # 先に insmod するのは、tpm の無い GRUB（-m の USB 等）で「no such module」と出さないため（項目1604）
        _tpm='	if [ "$grub_platform" = efi ]; then insmod tpm; rmmod tpm; fi'
    fi
    awk -v c="$_check" 'p && $0 != c {print c}
        {p = ($0 ~ /^\t(initrd\t\/opt\/RAM-.*-base\.gz$|if \[ -f \/opt\/RAM-.*-base\.lz4 \])/); print}
        END {if (p) print c}' /etc/grub.d/40_custom |
        awk -v a="menuentry 'RAM-$1-base' {" -v b="menuentry '$_xz' {" -v g="menuentry '$_grub' {" \
            '$0 == a || $0 == b || $0 == g {skip = 1} !skip {print} skip && $0 == "}" {skip = 0}' > /tmp/40.$TMP_LABEL
    if [ -f /opt/RAM-$1-loader.img ]; then
        _load="	initrd	/opt/RAM-$1-loader.img
$_check"
        _ram_entry_text "RAM-$1-base" $1 "$_load" "$_tpm" " u_base=/opt/RAM-$1-base" >> /tmp/40.$TMP_LABEL
        if [ -f /opt/RAM-$1-base.gz ]; then # .lz4 だけ（RAM_BASE_ONLY）なら作らない
            _ram_entry_text "$_xz" $1 "$_load" "$_tpm" " u_base=/opt/RAM-$1-base.gz" >> /tmp/40.$TMP_LABEL
        fi
        _ram_entry_text "$_grub" $1 "$_initrd
$_check" "$_tpm" >> /tmp/40.$TMP_LABEL
    else
        _ram_entry_text "RAM-$1-base" $1 "$_initrd
$_check" "$_tpm" >> /tmp/40.$TMP_LABEL
        if [ -f /opt/RAM-$1-base.gz ]; then
            _ram_entry_text "$_xz" $1 "	initrd	/opt/RAM-$1-base.gz
$_check" "$_tpm" >> /tmp/40.$TMP_LABEL
        fi
    fi
    if ! cmp -s /tmp/40.$TMP_LABEL /etc/grub.d/40_custom; then
        echo "RAM-$1-base (/etc/grub.d/40_custom)"
        cat /tmp/40.$TMP_LABEL > /etc/grub.d/40_custom # mv だと40_customの実行権が消える
    fi
}

_ram_entry_text() { # 起動項目 $1（カーネル $2、initrd の行 $3、tpm の行 $4、linux の行に足すもの $5）
    cat <<EOF
menuentry '$1' {
$4
	insmod part_gpt
	insmod part_msdos
	insmod ext2
	search --no-floppy --fs-uuid --set=root $DEBIAN_ROOT_UUID
	echo	'Loading base:vmlinuz-$2 from $DEBIAN_ROOT_UUID ...'
	linux	/boot/vmlinuz-$2 root=/dev/ram0 ro u_root=$DEBIAN_ROOT_UUID$5
	echo	'Loading initial ramdisk ...'
$3
	savedefault
}
EOF
}

_update_base() {
    local _new_kb _new_gb=$1 _x _k _keep
    local _new_base _new_module _new_kernel _hdr

    cd /opt
    _new_kernel=`ls -t /opt | grep linux-image | grep +${_new_gb}gb | head -n1`
    _new_module=`ls -t /lib/modules | grep +${_new_gb}gb | head -n1`
    _new_base=RAM-$_new_module-base

    _x=/opt/$_new_base.gz
    for _k in $RAM_BASE_MORE # .gz を消して .lz4 だけを置いた時も（2026-12-02）
    do
        if [ ! -f $_x ] && [ -f /opt/$_new_base.$_k ]; then
            _x=/opt/$_new_base.$_k
        fi
    done
    if [ "$RAM_BASE_ONLY" ]; then
        _x=/opt/$_new_base.$RAM_BASE_ONLY
    fi
    if [ -f "$_x" ] && [ ! "`ls -t $_x /opt/$_new_kernel | head -n1 | grep '^/opt/linux'`" ]; then
        if [ "$RAM_BASE_ONLY" ]; then
            _base_only_clean $_new_base
        else
            _base_more_or_later $_new_base
        fi
        _ram_loader $_new_module
        _ram_entry $_new_module # カーネルより新しいbaseがあれば作り直さない
        return
    fi
    echo "umount /tmp/shm0.$TMP_LABEL"
    _fs $LINENO umount /tmp/shm0.$TMP_LABEL
    echo "mount -t tmpfs -o size=${TEMPLATE_KB}K /dev/shm /tmp/shm0.$TMP_LABEL"
    _fs $LINENO mount -t tmpfs -o size=${TEMPLATE_KB}K /dev/shm /tmp/shm0.$TMP_LABEL
    if xz -l $template_opt/$TEMPLATE_BASE.gz > /dev/null 2>&1; then # 2026-12-02 から xz（前は gzip）
        _x=xzcat
    else
        _x=zcat
    fi
    echo "$_x $template_opt/$TEMPLATE_BASE.gz > /tmp/shm0.$TMP_LABEL/IMG1.img"
    $_x $template_opt/$TEMPLATE_BASE.gz > /tmp/shm0.$TMP_LABEL/IMG1.img
    echo "umount /tmp/loop1.$TMP_LABEL"
    _fs $LINENO umount /tmp/loop1.$TMP_LABEL
    echo "mount -o loop /tmp/shm0.$TMP_LABEL/IMG1.img /tmp/loop1.$TMP_LABEL"
    _fs $LINENO mount -o loop /tmp/shm0.$TMP_LABEL/IMG1.img /tmp/loop1.$TMP_LABEL
    _nvidia_module $_new_module
    _zfs_module $_new_module
    # このカーネルのモジュールとヘッダだけを写す（名前で指すので、他のものを /tmp へ逃がさなくてよい）。
    # ヘッダ（約66MB）は nvidia（dkms）を使う時だけ。rescue だけの土台（RESCUE_GB）には入れない（2026-12-03、Ubuntu も。nvidia の
    # モジュールはここで組み立てて写すので、rescue の中で dkms を使わない。EXTRA_GB と同じ大きさなら、そちらの土台として入る）
    _hdr=""
    if [ "$NVIDIA_LIST" ] && ( [ "$_new_gb" != "$RESCUE_GB" ] || [ "$_new_gb" = "$EXTRA_GB" ] ); then
        _hdr=/usr/src/linux-headers-$_new_module
    fi
    echo "tar cf - /lib/modules/$_new_module $_hdr 2>/dev/null| tar xf - -C /tmp/loop1.$TMP_LABEL"
    tar cf - /lib/modules/$_new_module $_hdr 2>/dev/null| tar xf - -C /tmp/loop1.$TMP_LABEL
    _new_kb=$((_new_gb*1000*1000))
    mkdir -p $strage_opt
    echo "truncate -s $((_new_kb*1000)) $strage_opt/IMG0.img"
    rm -f $strage_opt/IMG0.img
    truncate -s $((_new_kb*1000)) $strage_opt/IMG0.img
    echo "mkfs.ext4 -q $strage_opt/IMG0.img"
    mkfs.ext4 -q $strage_opt/IMG0.img
    echo "mount -o loop $strage_opt/IMG0.img /tmp/loop0.$TMP_LABEL"
    _fs $LINENO mount -o loop $strage_opt/IMG0.img /tmp/loop0.$TMP_LABEL
    echo "cd /tmp/loop1.$TMP_LABEL"
    cd /tmp/loop1.$TMP_LABEL
    echo "tar cf - * | tar xfp - -C /tmp/loop0.$TMP_LABEL"
    tar cf - * | tar xfp - -C /tmp/loop0.$TMP_LABEL
    if [ "$_new_gb" = "$RESCUE_GB" ] && [ "$_new_gb" != "$EXTRA_GB" ]; then # rescue だけの土台
        for _x in $RESCUE_BASE_EXCLUDE
        do
            if [ "$RESCUE_NVIDIA" ] && [ "$_x" = usr/lib/firmware/nvidia ]; then # GSP（nvidia-open が使う）
                continue
            fi
            set -f # RESCUE_BASE_KEEP の * をここでは広げない
            _keep=""
            for _k in $RESCUE_BASE_KEEP
            do
                case $_k in
                $_x/*) _keep="$_keep $_k" ;;
                esac
            done
            set +f
            if [ "$_keep" ]; then
                echo "rm -rf /tmp/loop0.$TMP_LABEL/$_x (except$_keep)"
                (cd /tmp/loop0.$TMP_LABEL && tar cf - $_keep 2>/dev/null) > /tmp/keep.$TMP_LABEL.tar
                rm -rf /tmp/loop0.$TMP_LABEL/$_x
                tar xpf /tmp/keep.$TMP_LABEL.tar -C /tmp/loop0.$TMP_LABEL
                rm -f /tmp/keep.$TMP_LABEL.tar
            else
                echo "rm -rf /tmp/loop0.$TMP_LABEL/$_x"
                rm -rf /tmp/loop0.$TMP_LABEL/$_x
            fi
        done
    fi
    echo "${_new_gb}GB-base > /tmp/loop0.$TMP_LABEL/etc/hostname"
    echo "${_new_gb}GB-base" > /tmp/loop0.$TMP_LABEL/etc/hostname
    sed -i /tmp/loop0.$TMP_LABEL/etc/hosts -e "s/$DEBIAN/${_new_gb}GB-base/"
    echo "cd /opt"
    cd /opt
    echo "umount /tmp/loop0.$TMP_LABEL /tmp/loop1.$TMP_LABEL /tmp/shm0.$TMP_LABEL"
    _fs $LINENO umount /tmp/loop0.$TMP_LABEL
    _fs $LINENO umount /tmp/loop1.$TMP_LABEL
    _fs $LINENO umount /tmp/shm0.$TMP_LABEL
    # gzip でなく xz で（GRUB は initrd を丸ごとメモリに読むので、小さいほどいい。Ubuntu の 1.13GB は UEFI で「Out of memory」、
    # BIOS で「the size of initrd is bigger than addr_max」になった）。カーネルは中身の形（xz）を見て展開する（RD_XZ）ので、
    # 名前は .gz のまま（GRUB の項目等を変えずに済む）。カーネルの xz は CRC64 を確かめられないので --check=crc32
    if [ "$RAM_BASE_ONLY" ]; then
        _base_only $_new_base
    else
        _is_inst xz-utils +
        echo "xz -T0 --check=crc32 -c $strage_opt/IMG0.img > /opt/$_new_base.gz"
        xz -T0 --check=crc32 -c $strage_opt/IMG0.img > /opt/$_new_base.gz
        _lap "$_new_base.gz"
    fi
    echo "rm -f $strage_opt/IMG0.img"
    rm -f $strage_opt/IMG0.img
    if [ ! "$RAM_BASE_ONLY" ]; then
        _base_more_or_later $_new_base
    fi
    df /
    ls -l /opt/RAM-*
    _ram_loader $_new_module
    _ram_entry $_new_module
}

_bios_initrd_max() { # $1（vmlinuz）で起動する時、BIOS の GRUB 2.12 以降が読める initrd の大きさ（バイト）。分からなければ何も出さない
    # （2026-12-03、直接のユーザー依頼。H67M-GE/HT で .lz4（1.03GB）が「the size of initrd is bigger than addr_max」で起動しなかった。
    # Debian 12 の GRUB 2.06 は 1.87GB の .bz2 でも起動する）。grub-core/loader/i386/linux.c（Debian の salsa の master と 2.06-13）:
    # grub_cmd_initrd は addr_max = min(カーネルの initrd_addr_max, GRUB_LINUX_INITRD_MAX_ADDRESS（0x37FFFFFF、約896MiB）) - 0x10000、
    # initrd を addr = (addr_max - 4KB に揃えた大きさ) & ~0xFFF に置き、addr < addr_min（カーネルを置いた所 + page_align(init_size)）なら
    # 「the initrd is too big」。2.12 は先に「addr_max < 大きさ」で「bigger than addr_max」。2.06 はその確かめが無く、引き算が
    # 桁あふれして 4GB より下のどこかに置いていた。カーネルを置く所は、relocatable なら pref_address（多くは 16MiB）、でなければ 1MiB。
    # bzImage の頭: 0x202 "HdrS"・0x206 version・0x22c initrd_addr_max・0x234 relocatable_kernel・0x258 pref_address・0x260 init_size
    local _ver _addr_max _target _init

    if [ ! -f "$1" ] || [ "`dd if=$1 bs=1 skip=514 count=4 2>/dev/null`" != "HdrS" ]; then
        return
    fi
    _ver=`od -An -tu2 -j518 -N2 $1 | tr -d ' '`
    if [ ! "$_ver" ] || [ "$_ver" -lt 522 ]; then # 0x020a より前は init_size が無い
        return
    fi
    _addr_max=`od -An -tu4 -j556 -N4 $1 | tr -d ' '`
    if [ "$_addr_max" -gt 939524095 ]; then # 0x37FFFFFF
        _addr_max=939524095
    fi
    _target=1048576
    if [ "`od -An -tu1 -j564 -N1 $1 | tr -d ' '`" != "0" ]; then
        _target=`od -An -tu8 -j600 -N8 $1 | tr -d ' '`
    fi
    _init=`od -An -tu4 -j608 -N4 $1 | tr -d ' '`
    _init=$(( (_init + 4095) / 4096 * 4096 ))
    echo $(( ((_addr_max - 65536) / 4096 * 4096) - _target - _init ))
}

_bios_initrd_check() { # -u: /opt の RAM の土台が、BIOS の GRUB 2.12 以降で読める大きさか（超えていればログに）
    local _f _m _max _size

    # STRAGE へ逃がした .gz（項目1491、入れ替えて BIOS で使う）も（2026-12-03、直接のユーザー依頼）
    for _f in /opt/RAM-*-base.gz /opt/RAM-*-base.bz2 /opt/RAM-*-base.zst /opt/RAM-*-base.lz4 $strage_opt/RAM-*-base.gz
    do
        if [ ! -f "$_f" ]; then
            continue
        fi
        _m=`basename $_f | sed -e 's/^RAM-//' -e 's/-base\.[a-z0-9]*$//'`
        # 読み込み用の initramfs（RAM-*-loader.img、項目1501）があれば GRUB は土台を読まないので、上限は関わらない
        # （2026-12-11、H67M の Ubuntu で 891MB の .lz4 にこのログが出たが、loader.img（66MB）で起動する）
        if [ -f /opt/RAM-$_m-loader.img ]; then
            continue
        fi
        _max=`_bios_initrd_max /boot/vmlinuz-$_m`
        if [ ! "$_max" ]; then
            continue
        fi
        _size=`ls -l $_f | awk '{print $5}'`
        echo "$_f: ${_size}B (BIOS GRUB 2.12-: <= ${_max}B)"
        if [ "$_size" -gt "$_max" ]; then
            echo "-u: $_f: ${_size}B > ${_max}B: BIOS (GRUB 2.12-) can't load it. : $LINENO" >> /tmp/log.$TMP_LABEL
        fi
    done
}

_base_cmd() { # 形 $1（bz2・zst・lz4）で縮めるコマンド（標準入力か引数のファイルから標準出力へ）を _cmd に。分からなければ ""
    case $1 in
    bz2) _is_inst bzip2 +; _cmd="bzip2 -9 -c" ;;
    zst) _is_inst zstd +; _cmd="zstd -T0 -19 -q -c" ;;
    lz4) _is_inst lz4 +; _cmd="lz4 -9 -l -q -c" ;; # カーネルが読めるのは古い形（-l）。「(GRUB)」の項目で使う
    *) _cmd="" ;;
    esac
}

_strage_apart() { # STRAGE が DEBIAN区画とは別の区画としてマウントされていれば真
    [ "$strage_opt" != /opt ] && [ "$strage_opt" != "$MNT_DEBIAN/opt" ] && mountpoint -q $mnt_strage
}

_base_only() { # $strage_opt/IMG0.img を RAM_BASE_ONLY の形で /opt/$1.形 に（2026-12-05）。-u で ?GB-rescue.img をこれから
    # 作る時（U_BASE_MORE_LATER）は、STRAGE に置いて img の後で /opt へ（_base_only_move）
    local _cmd _dst=/opt _f

    _base_cmd $RAM_BASE_ONLY
    if [ ! "$_cmd" ]; then
        echo "-u: RAM_BASE_ONLY: $RAM_BASE_ONLY: unknown. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ "$U_BASE_MORE_LATER" ] && _strage_apart; then
        _dst=$strage_opt
        U_BASE_MORE_LATER="$U_BASE_MORE_LATER $1"
    fi
    _f=$_dst/$1.$RAM_BASE_ONLY
    rm -f /opt/$1.$RAM_BASE_ONLY $_f
    echo "$_cmd $strage_opt/IMG0.img > $_f"
    if ! $_cmd $strage_opt/IMG0.img > $_f || [ ! -s $_f ]; then
        echo "-u: $_f: failed. : $LINENO" >> /tmp/log.$TMP_LABEL
        rm -f $_f
        return
    fi
    _lap "$1.$RAM_BASE_ONLY"
    _base_only_clean $1
}

_base_only_clean() { # RAM_BASE_ONLY の時、/opt と STRAGE の $1 の他の形（前に作った .gz・.lz4 等）を消す
    local _c

    for _c in gz bz2 zst lz4
    do
        if [ "$_c" != "$RAM_BASE_ONLY" ]; then
            if [ -f /opt/$1.$_c ] || [ -f $strage_opt/$1.$_c ]; then
                echo "rm -f /opt/$1.$_c $strage_opt/$1.$_c (RAM_BASE_ONLY=$RAM_BASE_ONLY)"
            fi
            rm -f /opt/$1.$_c
            if [ "$strage_opt" != /opt ]; then
                rm -f $strage_opt/$1.$_c
            fi
        fi
    done
}

_base_only_move() { # -u: ?GB-rescue.img の後で、STRAGE で作った土台（_base_only）を /opt へ
    local _x _f _need_kb _free_kb

    for _x in $U_BASE_MORE_LATER
    do
        _f=$strage_opt/$_x.$RAM_BASE_ONLY
        if [ "$_x" = "-" ] || [ "$strage_opt" = /opt ] || [ ! -f $_f ]; then
            continue
        fi
        _need_kb=`du -k $_f | cut -f1`
        _free_kb=`df -k /opt | sed -n 2p | awk '{print $4}'`
        if [ "$_free_kb" -lt $((_need_kb + RAMDISK_MARGIN_KB)) ]; then
            echo "-u: $_f: not moved to /opt (${_free_kb}KB free < ${_need_kb}KB). : $LINENO" >> /tmp/log.$TMP_LABEL
            continue
        fi
        echo "mv $_f /opt"
        mv $_f /opt/$_x.$RAM_BASE_ONLY
    done
}

_base_more_or_later() { # -u（update_base）では ?GB-rescue.img を作った後で（U_BASE_MORE_LATER に溜める）
    # 2026-12-02、Ubuntu の 5GB-rescue: 先に作った .lz4（5GB・8GB で約1.85GB）で DEBIAN区画の /opt の空きが足りず、img を作れなかった。
    # img を先にし、.lz4 は残りの空きで（足りなければ作らない）
    local _c

    if [ "$U_BASE_MORE_LATER" ]; then
        U_BASE_MORE_LATER="$U_BASE_MORE_LATER $1"
        if [ ! -f /opt/${RESCUE_GB}GB-rescue.img ] || [ "$U_BASE_PURGED" ]; then # これから img を作る: 前の分も消して空ける
            for _c in bz2 zst lz4
            do
                if [ -f /opt/$1.$_c ] && [ -f /opt/$1.gz ]; then # .gz を消して置いたものは消さない
                    echo "rm -f /opt/$1.$_c (after ${RESCUE_GB}GB-rescue.img)"
                    rm -f /opt/$1.$_c
                fi
            done
        fi
    else
        _base_more $1
    fi
}

_base_more() { # /opt/$1.gz（RAM の土台、xz）と同じ中身を、RAM_BASE_MORE の形でも（無いか .gz より古ければ）。$2 が replace なら
    # 並べる空きを見ずに、最初の形で .gz を置き換える（-u の後でまとめて作る時、全部を並べる空きが無ければ。1つ目を並べて置くと、
    # 2つ目は置き換える空きも無くなる）
    local _c _cmd _need_kb _free_kb _gz_kb _new_kb _x _replace=$2

    for _c in bz2 zst lz4
    do
        if [ ! "`echo \" $RAM_BASE_MORE \" | grep -F \" $_c \"`" ] && [ -f /opt/$1.$_c ]; then
            echo "rm -f /opt/$1.$_c (not in RAM_BASE_MORE)"
            rm -f /opt/$1.$_c
        fi
    done
    for _c in $RAM_BASE_MORE
    do
        if [ -s /opt/$1.$_c ] && [ ! /opt/$1.gz -nt /opt/$1.$_c ]; then
            continue
        fi
        if [ ! -f /opt/$1.gz ]; then # 前の形で置き換えた
            continue
        fi
        rm -f /opt/$1.$_c
        case $_c in
        bz2) _is_inst bzip2 +; _cmd="bzip2 -9 -c" ;;
        zst) _is_inst zstd +; _cmd="zstd -T0 -19 -q -c" ;;
        lz4) _is_inst lz4 +; _cmd="lz4 -9 -l -q -c" ;; # カーネルが読めるのは古い形（-l）
        *) echo "-u: RAM_BASE_MORE: $_c: unknown. : $LINENO" >> /tmp/log.$TMP_LABEL; continue ;;
        esac
        _gz_kb=`du -k /opt/$1.gz | cut -f1`
        _need_kb=$((_gz_kb * 2))
        _free_kb=`df -k /opt | sed -n 2p | awk '{print $4}'`
        if [ "$_replace" ] || [ "$_free_kb" -lt "$_need_kb" ]; then
            _replace=""
            if [ "$strage_opt" = /opt ] || [ "$strage_opt" = "$MNT_DEBIAN/opt" ] || ! mountpoint -q $mnt_strage; then
                echo "-u: /opt/$1.$_c: not created (${_free_kb}KB free < ${_need_kb}KB). : $LINENO" >> /tmp/log.$TMP_LABEL
                continue
            fi
            if [ -s $strage_opt/$1.$_c ] && [ ! /opt/$1.gz -nt $strage_opt/$1.$_c ]; then # 前に逃がしたもの（.gz と入れ替えた）
                echo "$strage_opt/$1.$_c (replace .gz)"
            else
                echo "xz -dc /opt/$1.gz | $_cmd > $strage_opt/$1.$_c (replace .gz)"
            fi
            if [ -s $strage_opt/$1.$_c ] && [ ! /opt/$1.gz -nt $strage_opt/$1.$_c ]; then
                :
            elif ! xz -dc /opt/$1.gz | $_cmd > $strage_opt/$1.$_c || [ ! -s $strage_opt/$1.$_c ]; then
                echo "-u: /opt/$1.$_c: failed. : $LINENO" >> /tmp/log.$TMP_LABEL
                rm -f $strage_opt/$1.$_c
                continue
            fi
            _new_kb=`du -k $strage_opt/$1.$_c | cut -f1`
            if [ $((_free_kb + _gz_kb)) -lt $((_new_kb + RAMDISK_MARGIN_KB)) ]; then
                echo "-u: /opt/$1.$_c: not created (${_free_kb}KB free + .gz ${_gz_kb}KB < ${_new_kb}KB). : $LINENO" >> /tmp/log.$TMP_LABEL
                rm -f $strage_opt/$1.$_c
                continue
            fi
            # .gz は消さずに STRAGE へ（2026-12-03、直接のユーザー依頼: BIOS（GRUB 2.12 以降）の機械では大きな .lz4 を読めない
            # ことがある。その時は入れ替えて「(xz)」で）。もう /opt に無い土台の、前に逃がした .gz は消す
            for _x in $strage_opt/RAM-*-base.gz
            do
                if [ -f "$_x" ] && [ "`basename $_x .gz`" != "$1" ] && ! ls /opt/`basename $_x .gz`.* > /dev/null 2>&1; then
                    echo "rm -f $_x (old)"
                    rm -f $_x
                fi
            done
            echo "mv /opt/$1.gz $strage_opt; mv $strage_opt/$1.$_c /opt"
            if ! mv /opt/$1.gz $strage_opt/$1.gz; then
                rm -f $strage_opt/$1.gz /opt/$1.gz
            fi
            mv $strage_opt/$1.$_c /opt/$1.$_c
            echo "-u: /opt/$1.gz -> $strage_opt, /opt/$1.$_c (no room for both). For 'RAM-*-base (xz)': mv /opt/$1.$_c $strage_opt; mv $strage_opt/$1.gz /opt : $LINENO" >> /tmp/log.$TMP_LABEL
            _lap "$1.$_c"
            continue
        fi
        echo "xz -dc /opt/$1.gz | $_cmd > /opt/$1.$_c"
        if ! xz -dc /opt/$1.gz | $_cmd > /opt/$1.$_c || [ ! -s /opt/$1.$_c ]; then
            echo "-u: /opt/$1.$_c: failed. : $LINENO" >> /tmp/log.$TMP_LABEL
            rm -f /opt/$1.$_c
            continue
        fi
        _lap "$1.$_c"
    done
}

_output_u() {
    local _u="." _diff _pkgs _pkg _try _prev
    # 記録に載せないもの。-i・-p で記録（/opt/名前.u）を読む時も同じものを除く（2026-11-25、直接のユーザー指摘: live 環境で
    # dpkg --get-selections した記録には linux-image・grub 等があり、除かないと -i で入れてしまう。あわせて「\tinstall」も消え、
    # 今の記録と同じ形になる）。casper・ubiquity・ubuntu-desktop-bootstrap・ubuntu-desktop-provision は live 環境・インストーラのもの
    local _filter="grep -ve \
       deinstall$ -ve \
       casper -ve \
       ubiquity -ve \
       ubuntu-desktop-bootstrap -ve \
       ubuntu-desktop-provision -ve \
       deinstall$ -ve \
       efibootmgr -ve \
       grub -ve \
       grub-efi-amd64 -ve \
       grub-efi-amd64-bin -ve \
       grub-efi-amd64-signed -ve \
       grub-pc -ve \
       grub-pc-bin -ve \
       grub2-common -ve \
       linux-headers -ve \
       linux-image -ve \
       linux-modules -ve \
       mokutil -ve \
       os-prober -ve \
       shim-helpers-amd64-signed -ve \
       shim-signed -ve \
       shim-signed-common -ve \
       shim-unsigned -ve \
       linux-headers -ve \
       linux-image -ve \
       ^python3 -ve \
       ^libpython3 | \
       sed -e 's/\tinstall//' -e 's/\tpurge//'"
    local _bar="dpkg --get-selections | $_filter"
    local _to_u="grep -v \
       ^+++ | \
       grep ^+ | \
       cut -c2-"
    
    _ARG="$1 $2 $3 $4 $5 $6 $7 $8 $9"
    _lineno=`echo $_ARG | awk '{print $NF}'`
    _lineno=`echo $_lineno | grep -E '^[0-9]+$'` # egrep は Debian 13 で「obsolescent」と出る
    if [ ! "$1" ] || [ "$1" = "-p" ] || [ "$1" = "-i" ] || ( [ "$1" = "." ] && ( [ "$2" = "-p" ] || [ "$2" = "-i" ] ) ); then
	echo "Please type '. U -o . or filename'[Enter] : $_lineno" >> /tmp/log.$TMP_LABEL
	return
    elif [ "$2" != "$_lineno" ]; then
	if [ "$2" ] && [ ! -f /opt/$1 ]; then
	    echo "-o : /opt/$1: not exist. : $LINENO" >> /tmp/log.$TMP_LABEL
	    return
	fi
    fi
    if [ "$1" = "BASE.u" ] && [ "$2" = "-p" ]; then # BASE へ戻す時は python3 の開発用も（記録に載らないので -p では外れない。
	_purge_python_dev                              # 2026-12-03、rescue の後でも libexpat1-dev が外れなかった）
    fi
    echo $_bar | sh > /tmp/current.$TMP_LABEL
    if [ "$2" = "-p" ] || [ "$2" = "-i" ]; then
	echo "cat /opt/$1 | $_filter" | sh > /tmp/record.$TMP_LABEL
    fi
    if [ "$2" = "-p" ]; then
	_diff="diff -ru /tmp/record.$TMP_LABEL /tmp/current.$TMP_LABEL"
	if [ "`$_diff`" ]; then
	    if [ "$1" = "BASE.u" ]; then # -u: SSD の root のデスクトップ等が外れた（update_base が ?GB-rescue.img を作り直して戻す）
		U_BASE_PURGED=y
	    fi
	    # dpkg --purge は依存関係を解かない。残す側（$1 にあるもの）が要しているもの（Depends や、mail-transport-agent の
	    # ような仮想パッケージ）は「dependency problems」で外さずに残す。外すもの同士の順番の都合で残ったものは、
	    # もう一度やれば外れるので10回まで（減らなくなったらやめる。依存が python3-pil→libraqm0→libharfbuzz0b→libgraphite2-3 のように深いと3回では残った）。それでも残ったものは、dpkg の理由（〜 depends on 〜）と一緒にログへ
	    # （記録に載せないもの（_bar の grep -v、shim-signed-common 等）が要しているものも残る。例: Debian 13 の openssl）
	    _try=0
	    _pkgs=`echo "$_diff | $_to_u | tr '\n' ' '" | sh`
	    _pkgs=`echo $_pkgs`
	    _prev=""
	    while [ "$_pkgs" ] && [ "$_pkgs" != "$_prev" ] && [ "$_try" -lt 10 ]
	    do
		echo "dpkg --purge $_pkgs"
		LC_ALL=C dpkg --purge $_pkgs 2>&1 | tee /tmp/purge.$TMP_LABEL # ログの理由を英語のまま grep するため
		echo $_bar | sh > /tmp/current.$TMP_LABEL
		_prev=$_pkgs
		_pkgs=`echo "$_diff | $_to_u | tr '\n' ' '" | sh`
		_pkgs=`echo $_pkgs`
		_try=$((_try+1))
	    done
	    if [ "$_pkgs" ]; then
		echo "-o $1 -p: not purged: $_pkgs : $_lineno" >> /tmp/log.$TMP_LABEL
		grep -e ' depends on ' -e 'error processing' /tmp/purge.$TMP_LABEL | sort -u | head -n20 >> /tmp/log.$TMP_LABEL
	    fi
	    _u="current.u"
	fi
    elif [ "$2" = "-i" ]; then
	_diff="diff -ru /tmp/current.$TMP_LABEL /tmp/record.$TMP_LABEL"
	if [ "`$_diff`" ]; then
	    _pkgs=`echo "$_diff | $_to_u | tr '\n' ' '" | sh`
	    # 入れられないもの（インストール候補が無い: 別の版の記録にしか無い、snapd のように Pin で止めている等）は
	    # 先に除く。1つでもあると apt-get が全体で止まり、1つずつ入れ直すことになって何百回もかかる
	    _ok=`LC_ALL=C apt-cache policy $_pkgs 2>/dev/null | awk '/^[^ ]/ {sub(/:$/, ""); p=$0} /^  Candidate:/ && $2 != "(none)" {print p}'`
	    if [ "$_ok" ]; then
		_none=""
		for _pkg in $_pkgs
		do
		    # apt-cache policy は bind9-libs:amd64 を「bind9-libs:」と答える（2026-11-25、:amd64 付きを全部「候補無し」とし、
		    # それに依存する gdm3・firefox 等も「unsatisfiable」で外れて、live の記録の577件が入らなかった）
		    echo "$_ok" | grep -qx -e "$_pkg" -e "$_pkg:amd64" -e "${_pkg%:amd64}" || _none="$_none $_pkg"
		done
		if [ "$_none" ]; then
		    echo "-o $1 -i: no candidate:$_none : $_lineno" >> /tmp/log.$TMP_LABEL
		    echo "no candidate:$_none"
		fi
		_pkgs=`echo $_ok`
	    fi
	    # 候補はあっても依存を満たせないもの（thunderbird のような snap へ移る移行用 deb は snapd を要する）も除く。
	    # apt-get -s（試すだけ）の「 名前 : Depends: 〜」の名前を外して、満たせるまで（記録に無いものが原因なら諦めて1つずつへ）
	    _try=0
	    while [ "$_pkgs" ] && [ "$_try" -lt 10 ]
	    do
		_bad=`LC_ALL=C apt-get install -s -y $_pkgs 2>&1 | awk '/^ [^ ]+ : / {print $1}' | sort -u`
		_left=""
		for _pkg in $_pkgs
		do
		    echo "$_bad" | grep -qx -e "$_pkg" || _left="$_left $_pkg"
		done
		_left=`echo $_left`
		if [ ! "$_bad" ] || [ "$_left" = "$_pkgs" ]; then
		    break
		fi
		echo "-o $1 -i: unsatisfiable:" $_bad ": $_lineno" >> /tmp/log.$TMP_LABEL
		echo "unsatisfiable:" $_bad
		_pkgs=$_left
		_try=$((_try+1))
	    done
	    # 設定の問い（debconf）は出さずに既定で答える。ダイアログが無いので Readline の問いになり、プロンプトも出ずに
	    # 止まって見える（2026-11-25、live の記録の kdump-tools の「既定で有効にするか」）。kdump-tools は既定が有効
	    # （起動時に crashkernel= でメモリを予約する）なので、先に無効と答えておく
	    echo "kdump-tools kdump-tools/use_kdump boolean false" | debconf-set-selections
	    echo "apt-get install -y $_pkgs"
	    if ! DEBIAN_FRONTEND=noninteractive apt-get install -y $_pkgs; then # それでも全体が止まったら、1つずつ入れる
		for _pkg in $_pkgs
		do
		    echo "apt-get install -y $_pkg"
		    DEBIAN_FRONTEND=noninteractive apt-get install -y $_pkg > /dev/null 2>&1 || echo "$_pkg: not installed. : $LINENO" >> /tmp/log.$TMP_LABEL
		done
	    fi
	    _u="current.u"
	fi
    elif [ "$2" ] && [ "$2" != "$_lineno" ]; then
	echo "$2: Please type '. U -o . or filename [-i)nstall or -p)urge]'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    else
	_u=$1
    fi
    if ( [ "$_u" = BASE.u ] && [ -f /opt/BASE.u ] ) || ( [ "$_u" = DEBIAN.u ] && [ -f /opt/DEBIAN.u ] ); then
	echo "$_option: /opt/$_u: already exist. : $LINENO" >> /tmp/log.$TMP_LABEL
	# DEBIAN.uおよびBASE.uは存在しない場合のみ作成
    else
	if [ "$_u" = "." ]; then
	    _u="`hostname`".u
	elif [ ! "`echo $_u | grep \.u$`" ]; then
	    _u=${_u}.u
	fi
	echo $_bar | sh > /opt/$_u
	echo "-> /opt/$_u"
	if [ "$ON_RAMDISK" ]; then
	    _fs $LINENO mount $MNT_DEBIAN
	    cp /opt/$_u $MNT_DEBIAN/opt
	    echo "-> $MNT_DEBIAN/opt/$_u"
	fi
    fi
}

_change_root() {
    local _dir _chroot_dir=""

    if [ ! "$2" ] || [ "$2" = "$MNT_DEBIAN" ]; then # $2が無ければ$MNT_DEBIANをマウント
        if [ ! "$ON_RAMDISK" ]; then
            echo "$1: Not on a RAMDISK." >> /tmp/log.$TMP_LABEL
            return
        else
            _fs $LINENO mount $MNT_DEBIAN
        fi
        _chroot_dir=$MNT_DEBIAN
    else
        _dir=${2%/}
        if [ -e "$_dir" ]; then
            if ! mountpoint -q "$_dir"; then
                echo "$1: $_dir: not mounted." >> /tmp/log.$TMP_LABEL
            elif [ ! -e $_dir/dev ] || [ ! -e $_dir/proc ] || [ ! -e $_dir/sys ]; then
                echo "$1: $_dir: not a root system." >> /tmp/log.$TMP_LABEL
            else
                _chroot_dir=$_dir
            fi
        else
            echo "$1: $_dir: No such directory." >> /tmp/log.$TMP_LABEL
        fi
    fi
    if [ "$_chroot_dir" ]; then
        _is_inst arch-install-scripts +
        echo "arch-chroot $_chroot_dir"
        if [ "$3" ]; then
            arch-chroot $_chroot_dir /bin/sh -c "$3"
        else
            arch-chroot $_chroot_dir
        fi
        cd /opt
        _fs $LINENO umount -R $_chroot_dir
    fi
}

_list_strage() { # $1 から番号を振って、$2（ntfs・exfat・ext4 等）の区画を出す。/tmp/strage.* に「_i=次の番号 #番号)STRAGE=/mnt/$2 UUID=〜」
    # DEBIAN区画は出さない（$U_LIST_DEBIAN があれば、/ でない時は出す。-f、2026-12-05）。マウント中の区画は外さずにそのまま空きを見る（前は外して、外したままだった）
    local _i=$1 _type=$2
    local _device _uuid _strage_gb _mp _tmp=/tmp/mount.$TMP_LABEL

    if [ "$_type" = "zfs" ]; then
	_list_zfs $_i
	return
    fi
    for _device in `blkid -o device -t TYPE=$_type 2>/dev/null | grep -v '^/dev/ram' | sort`
    do
	_uuid=`blkid -c /dev/null -s UUID -o value $_device`
	if [ ! "$_uuid" ]; then
	    continue
	fi
	_mp=`findmnt -no TARGET $_device 2>/dev/null | head -n1`
	if [ "$_uuid" = "$DEBIAN_ROOT_UUID" ] && { [ ! "$U_LIST_DEBIAN" ] || [ "$_mp" = "/" ]; }; then
	    continue
	fi
	if [ "$_mp" ]; then
	    _strage_gb=$((`df -k $_mp | sed -n 2p | awk '{print $4}'`/1000/1000))
	    _mp=" [$_mp]"
	else # 空きを見るための仮のマウント（休止したWindowsのNTFS等は読むだけで）。できなくても止めない（_fs を使わない）
	    mkdir -p $_tmp
	    umount $_tmp 2>/dev/null
	    mount -o rw UUID=$_uuid $_tmp 2>/dev/null || mount -o ro UUID=$_uuid $_tmp 2>/dev/null
	fi
	if [ "$_mp" ]; then
	    :
	elif mountpoint -q $_tmp; then
	    _strage_gb=$((`df -k $_tmp | sed -n 2p | awk '{print $4}'`/1000/1000))
	    _fs $LINENO umount $_tmp
	else
	    echo "  -)$_type $_device $_uuid (can't mount)"
	    continue
	fi
	if [ "$_i" -lt 10 ]; then
	    echo " $_i)$_type $_device $_uuid ($_strage_gb GB)$_mp"
	else
	    echo "$_i)$_type $_device $_uuid ($_strage_gb GB)$_mp"
	fi
	_i=$((_i+1))
	echo "_i=$_i #$((_i-1)))STRAGE=/mnt/$_type UUID=$_uuid" >> /tmp/strage.$TMP_LABEL
    done
}

_list_zfs() { # _list_strage の ZFS（プールごとに1行）。読み込んでいないプールは読み込まない（FreeBSD の zroot 等を
    # 一覧のためだけに読み込まない）ので、空きは「?」。選んだ時に読み込む
    local _i=$1 _device _uuid _done="" _pool _dataset _strage_gb _mp

    if [ ! "`blkid -o device -t TYPE=zfs_member 2>/dev/null`" ]; then
	return
    fi
    # モジュールの組み立て（Debian は zfs-dkms で数分〜）は、一覧の前ではなく選んだ後に（_zfs_dataset → _zfs_import → _zfs_ready）。
    # 2026-12-12、直接のユーザー報告: STRAGE の無い -u・最初の -a で、選ぶ前に組み立てを待たされ、-u を始めて離れられなかった。
    # 一覧は blkid だけで出せる（読み込んでいないプールの空きは前から「?」）。モジュールが無ければ、読み込まれたプールも無い
    if ! command -v zpool > /dev/null 2>&1 || ! modprobe zfs > /dev/null 2>&1; then
	echo "  (zfs: the ZFS module is set up after you choose it, a few minutes on Debian)"
    fi
    for _device in `blkid -o device -t TYPE=zfs_member 2>/dev/null | grep -v '^/dev/ram' | sort`
    do
	_uuid=`blkid -c /dev/null -s UUID -o value $_device`
	if [ ! "$_uuid" ] || echo " $_done " | grep -q " $_uuid "; then
	    continue
	fi
	_done="$_done $_uuid"
	_pool=`_zfs_pool $_uuid`
	_strage_gb="?"
	_mp=""
	if [ "$_pool" ] && _zfs_boot_pool $_pool; then
	    continue # OS の / のプール（読み込まれている時だけ分かる）
	elif [ "$_pool" ]; then
	    _dataset=`_zfs_dataset $_uuid`
	    _strage_gb=$((`zfs get -Hp -o value available $_dataset`/1000/1000/1000))
	    _mp=`findmnt -no TARGET -S $_dataset 2>/dev/null | head -n1`
	    if [ "$_mp" ]; then
		_mp=" [$_mp]"
	    fi
	else
	    _pool=`blkid -c /dev/null -s LABEL -o value $_device`
	fi
	if [ "$_i" -lt 10 ]; then
	    echo " $_i)zfs $_device $_uuid $_pool ($_strage_gb GB)$_mp"
	else
	    echo "$_i)zfs $_device $_uuid $_pool ($_strage_gb GB)$_mp"
	fi
	_i=$((_i+1))
	echo "_i=$_i #$((_i-1)))STRAGE=/mnt/zfs UUID=$_uuid" >> /tmp/strage.$TMP_LABEL
    done
}

_list_parts_tools() { # $1 以降の種類の区画を見る・マウントするのに要るものを、一覧を出す前に入れる（2026-12-03、直接のユーザー依頼:
    # -f・-a の一覧の途中に apt の出力が混ざって見づらかった）
    local _type

    for _type in "$@"
    do
	if [ "$_type" = "ntfs" ]; then
	    _is_inst ntfs-3g +
	elif [ "$_type" = "exfat" ]; then
	    _is_inst exfat-fuse +
	fi
    done
}

_list_parts() { # $2 以降の種類の区画を 1) から一覧に出し、番号を選んでもらう（$1 が「m」なら複数）。選んだ行（「STRAGE=/mnt/種類 UUID=〜」）を出す
    local _i=1 _n _type _sel _ok _multi=$1 _min=0

    shift
    cat /dev/null > /tmp/strage.$TMP_LABEL
    for _type in "$@"
    do
	_list_strage $_i $_type > $U_TTY
	. /tmp/strage.$TMP_LABEL
    done
    echo "  )<EXIT>" > $U_TTY
    if [ "$_multi" = "m" ]; then
	_min=1
    fi
    while :
    do
	if [ "$_multi" = "m" ]; then
	    _ask _sel "Input No (e.g. '2' or '2 5'):"
	else
	    _ask _sel "Input No:"
	fi
	_ok=y
	for _n in $_sel
	do
	    if [ ! "`echo $_n | grep -E '^[0-9]+$'`" ] || [ "$_n" -lt "$_min" ] || [ "$_n" -ge "$_i" ]; then
		_ok=""
	    fi
	done
	if [ "$_multi" != "m" ] && [ "`echo $_sel | wc -w`" -gt 1 ]; then
	    _ok=""
	fi
	if [ "$_ok" ]; then
	    break
	fi
	echo "$_sel: Invalid No. ($_min-$((_i-1)))" > $U_TTY
	if [ "$U_BATCH" ]; then # 聞き直せない
	    return
	fi
    done
    for _n in $_sel
    do
	if [ "$_n" -eq 0 ]; then
	    echo "0)"
	else
	    grep "#${_n})" /tmp/strage.$TMP_LABEL | head -n1 | awk -F\# '{print $2}'
	fi
    done
}

_release_part() { # UUID $1 の区画が $2 以外にマウントされていれば外す（-a: ntfs-3g・exfat-fuse は同じ区画を2か所にマウント
    # できず、-f の /mnt/番号 にマウントしたままの区画を STRAGE に選ぶと「already exclusively opened」で止まった）。
    # 外せなければ（使用中）1 を返す。外した -f の /mnt/番号 は RELINK に（後で STRAGE へのリンクにする）
    local _mp

    RELINK=""
    for _mp in `findmnt -rno TARGET -S UUID=$1 2>/dev/null`
    do
        if [ "$_mp" = "$2" ]; then
            continue
        fi
        echo "umount $_mp"
        umount $_mp 2>/dev/null
        if mountpoint -q $_mp; then
            echo "$_mp: busy." >> /tmp/log.$TMP_LABEL
            return 1
        fi
        case "$_mp" in
            /mnt/[0-9]*) RELINK="$RELINK $_mp" ;;
        esac
    done
}

add_strage() { # -a)
    local _opt_img _STRAGE_INFO _uuid _new _x
    local _i=1 _n STRAGE

    if [ "$ON_WSL" ]; then
	echo "$1: Not supported. : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    if [ "$mnt_strage" = "/mnt/cifs" ]; then
	echo "$1: STRAGE=/mnt/cifs." >> /tmp/log.$TMP_LABEL
	return
    fi
    grep -v ^STRAGE= /opt/U.opt > /tmp/opt.$TMP_LABEL
    _list_parts_tools ntfs exfat ext4 zfs
    echo " 0)TYPE DEVICENAME UUID (free) [mounted]"
    # 一覧に無い番号は入れられない（もう一度聞く。空なら終える）
    _STRAGE_INFO=`_list_parts - ntfs exfat ext4 zfs`
    _n=`echo $_STRAGE_INFO | awk -F\) '{print $1}'`
    echo
    if [ ! "$_n" ]; then
	return
    elif [ "$_n" = "0" ]; then
	echo "STRAGE=\"\"" >> /tmp/opt.$TMP_LABEL
	mv /tmp/opt.$TMP_LABEL /opt/U.opt
	chmod 644 /opt/U.opt
	echo "$1: STRAGE=\"\" -> /opt/U.opt" >> /tmp/log.$TMP_LABEL
    elif [ "$_n" ]; then
	cd /opt
	_uuid=`echo $_STRAGE_INFO | sed -n 's/.* UUID=//p'`
	_new=`echo $_STRAGE_INFO | sed -n 's/.*STRAGE=\([^ ]*\).*/\1/p'`
	if ! _release_part $_uuid $_new; then # 使用中なら、U.opt を書き換える前にやめる
	    echo "$1: close it (or '. U -f -'), then '. U -a' again. : $LINENO" >> /tmp/log.$TMP_LABEL
	    return
	fi
	if [ "$_new" = "/mnt/zfs" ] && ! _zfs_dataset $_uuid > /dev/null; then # 読み込めない・OS の / のプールなら、U.opt を書き換える前にやめる
	    echo "$1: $_uuid: not a STRAGE pool (cannot import, or bootfs is set). : $LINENO" >> /tmp/log.$TMP_LABEL
	    return
	fi
	if [ "$ON_RAMDISK" ]; then
	    _opt_img=$MNT_DEBIAN
	    _fs $LINENO mount $_opt_img
	else
	    _opt_img=""
	fi
	if [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
	    echo "umount $mnt_strage"
	    _fs $LINENO umount $mnt_strage
	fi
	_STRAGE_INFO=`echo $_STRAGE_INFO | awk -F\) '{print $2}'`
	echo $_STRAGE_INFO | sed -e 's/"//g' >> /tmp/opt.$TMP_LABEL # $STRAGEおよび$UUIDの新規設定値を保存
	mv /tmp/opt.$TMP_LABEL /opt/U.opt
	chmod 644 /opt/U.opt
	echo "$_STRAGE_INFO -> /opt/U.opt" >> /tmp/log.$TMP_LABEL
	UUID=""
	DEVICE=""
	if [ "$_opt_img" ]; then
	    cp /opt/U.opt $_opt_img/opt
	fi
	. /opt/U.opt
	mnt_strage=$STRAGE
	_set_strage_opt
	if [ ! -d "$mnt_strage" ]; then
	    mkdir $mnt_strage
	fi
	if [ "$UUID" ]; then
	    grep -ve /mnt/ext4 -ve /mnt/ntfs -ve /mnt/exfat -ve /mnt/zfs -ve ^$ /etc/fstab > /tmp/fstab.$TMP_LABEL
	    _strage_fstab $UUID $mnt_strage >> /tmp/fstab.$TMP_LABEL
	    mv /tmp/fstab.$TMP_LABEL /etc/fstab
	    systemctl daemon-reload
	fi
	_fs $LINENO mount $mnt_strage
	for _x in $RELINK # 外した -f の /mnt/番号 は、STRAGE へのリンクに
	do
	    rmdir $_x 2>/dev/null && ln -s $mnt_strage $_x && echo "ln -s $mnt_strage $_x"
	done
	if [ ! -d "$strage_opt" ]; then
	    mkdir -p $strage_opt
	fi
	_old_strage_opt
	df
	if [ "$((`df $mnt_strage | grep $mnt_strage | awk '{print $4}'`/1000/1000))" -gt 10 ]; then
	    if [ -f $_opt_img/opt/$BUILD.img ]; then
		echo "cp -iuv $_opt_img/opt/$BUILD.img $strage_opt"
		cp -iuv $_opt_img/opt/$BUILD.img $strage_opt
	    fi
	fi
	echo
	echo "STRAGE($strage_opt):"
	ls -l $strage_opt/ | grep -v total
	echo
    fi
}

change_root() { # -c)
    if ( [ "$ON_NONE" ] || [ "$ON_WSL" ] ) && [ ! "$2" ]; then
	echo "$1: Not on a RAMDISK. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    _change_root $1 $2
}

make_usb() { # -m)
    local _SRC_DISK _DST_DISK _DST_EFI_PART _DST_ROOT_PART _DST_STRAGE_PART
    local _need _root_end _root_kb _src_kb _code _rescue_entry _yn

    if [ ! "$ON_RAMDISK" ]; then
        echo "$1: Not on a RAMDISK. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ ! "$2" ] || ( [ "$3" ] && [ "$3" != "-" ] ); then
        echo "$1: Please type '. U -m devicename'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL # 「-」は前のファイルごとのコピーとの区別（今は dd だけなので無くてもよい）
        return
    fi
    if [ ! "`echo $2 | grep '^sd[a-z][a-z]*$'`" ]; then
        echo "$1: $2: sd? only. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _DST_DISK=/dev/$2
    if [ ! -b "$_DST_DISK" ]; then
        echo "$1: $_DST_DISK: No such device. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _SRC_DISK=/dev/`lsblk -no pkname $DEBIAN_ROOT_PART | head -n1`
    if [ "$_SRC_DISK" = "$_DST_DISK" ]; then
        echo "$1: $_DST_DISK: $DEBIAN_ROOT_PART is on it. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _DST_EFI_PART=${_DST_DISK}1
    _DST_ROOT_PART=${_DST_DISK}3
    _DST_STRAGE_PART=${_DST_DISK}4
    cd /opt
    _fs $LINENO umount $MNT_DEBIAN
    _unmount_part $_SRC_DISK
    _unmount_part $_DST_DISK
    if mountpoint -q $MNT_DEBIAN || [ "`grep -F $_DST_DISK /etc/mtab`" ]; then
        echo "$1: $MNT_DEBIAN or $_DST_DISK: Busy. : $LINENO" >> /tmp/log.$TMP_LABEL
        # 写す前に外せない時、$MNT_DEBIAN の中にいるもの（2026-11-26、直接のユーザー依頼: -v の後に /mnt/ubuntu で
        # シェルを開いてマウントを保っていると、ここで止まる）
        if mountpoint -q $MNT_DEBIAN && [ "`_cwd_in $MNT_DEBIAN`" ]; then
            echo "$1: in $MNT_DEBIAN: `_cwd_in $MNT_DEBIAN | tr '\n' ' '`-> 'cd', then '. U -m $2'" >> /tmp/log.$TMP_LABEL
        fi
        return
    fi
    # EFI(100MiB)・BIOS boot(1MiB)・ルート(ROOT_GB)・STRAGE(残り)。残りが512MiBに満たなければ、ルートを残り全部にする
    # 区画ごと dd で写すので、ルートはDEBIAN区画より小さくできない。DEBIAN区画の方が大きければそれ（MiB単位に切り上げ＋1MiB）にする
    # （ファイルごとの tar は16GBのUSBメモリで1時間以上かかったので止めた。dd は15分）
    _root_kb=$((ROOT_GB*1024*1024))
    _src_kb=$((`blockdev --getsize64 $DEBIAN_ROOT_PART`/1024))
    if [ "$_src_kb" -gt "$_root_kb" ]; then
        _root_kb=$(( (_src_kb+2047)/1024*1024 ))
    fi
    # 足りなければ、消す前にやめる（EFI・BIOS boot・GPT の分）
    if [ "`blockdev --getsize64 $_DST_DISK`" -lt "$(( (_src_kb + 103*1024) * 1024 ))" ]; then
        echo "$1: $_DST_DISK: too small for $DEBIAN_ROOT_PART ($((_src_kb/1024))MiB). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _need=$(( (_root_kb + (101 + 512)*1024) * 1024 ))
    if [ "`blockdev --getsize64 $_DST_DISK`" -lt "$_need" ]; then
        _root_end=0
        _DST_STRAGE_PART=""
    else
        _root_end=+${_root_kb}K
    fi
    lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL $_DST_DISK
    if [ "$_DST_STRAGE_PART" ]; then
        echo "-> ${_DST_DISK}1:EFI(100MiB) ${_DST_DISK}2:BIOS boot(1MiB) $_DST_ROOT_PART:/($((_root_kb/1024))MiB) $_DST_STRAGE_PART:STRAGE($DST_STRAGE_FS)"
    else
        echo "-> ${_DST_DISK}1:EFI(100MiB) ${_DST_DISK}2:BIOS boot(1MiB) $_DST_ROOT_PART:/(rest)"
    fi
    _ask _yn "Erase $_DST_DISK and copy $DEBIAN_ROOT_PART? (Y/N): " N
    if [ "$_yn" != "Y" ] && [ "$_yn" != "y" ]; then
        return
    fi
    _is_inst gdisk +
    _is_inst dosfstools +
    echo "sgdisk -Z $_DST_DISK"
    sgdisk -Z $_DST_DISK > /dev/null 2>&1
    case "$DST_STRAGE_FS" in
        ext4) _code=8300 ;;
        *) _code=0700 ;;
    esac
    if [ "$_DST_STRAGE_PART" ]; then
        echo "sgdisk -n 1:0:+100M -t 1:ef00 -n 2:0:+1M -t 2:ef02 -n 3:0:$_root_end -t 3:8300 -n 4:0:0 -t 4:$_code $_DST_DISK"
        sgdisk -n 1:0:+100M -t 1:ef00 -n 2:0:+1M -t 2:ef02 -n 3:0:$_root_end -t 3:8300 -n 4:0:0 -t 4:$_code $_DST_DISK
    else
        echo "sgdisk -n 1:0:+100M -t 1:ef00 -n 2:0:+1M -t 2:ef02 -n 3:0:0 -t 3:8300 $_DST_DISK"
        sgdisk -n 1:0:+100M -t 1:ef00 -n 2:0:+1M -t 2:ef02 -n 3:0:0 -t 3:8300 $_DST_DISK
    fi
    if [ $? -ne 0 ]; then
        echo "$1: $_DST_DISK: sgdisk failed. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    udevadm settle
    sleep 2
    cat /dev/null > /tmp/error.$TMP_LABEL
    if [ "`blockdev --getsize64 $DEBIAN_ROOT_PART`" -gt "`blockdev --getsize64 $_DST_ROOT_PART`" ]; then
        echo "$1: $_DST_ROOT_PART is smaller than $DEBIAN_ROOT_PART. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    # 大きな塊で順に書くので、ファイルごと（小さなファイルが多い）より速い。空き領域も書くので、時間は区画の大きさで決まる
    # 先頭の4MiB（ext4 のスーパーブロック＝UUID がある）は最後に書き、すぐ UUID を変える。途中で止まっても（USBの不良・
    # 停電等）USB側に同じ UUID の ext4 が無いので、SSD の GRUB（search --fs-uuid）が USB の書きかけを選ばない
    echo "dd if=/dev/zero of=$_DST_ROOT_PART bs=4M count=1 conv=fsync" # 前に途中で止まった時の残り
    dd if=/dev/zero of=$_DST_ROOT_PART bs=4M count=1 conv=fsync 2>/dev/null
    echo "dd if=$DEBIAN_ROOT_PART of=$_DST_ROOT_PART bs=4M skip=1 seek=1 conv=fsync status=progress"
    if ! dd if=$DEBIAN_ROOT_PART of=$_DST_ROOT_PART bs=4M skip=1 seek=1 conv=fsync status=progress; then
        echo "dd failed." > /tmp/error.$TMP_LABEL
    else
        echo "dd if=$DEBIAN_ROOT_PART of=$_DST_ROOT_PART bs=4M count=1 conv=fsync; tune2fs -U random $_DST_ROOT_PART"
        if dd if=$DEBIAN_ROOT_PART of=$_DST_ROOT_PART bs=4M count=1 conv=fsync 2>/dev/null; then
            echo y | tune2fs -U random $_DST_ROOT_PART # 確かめ（e2fsck）は後。先にやると同じ UUID の時間が延びる
            e2fsck -f -p $_DST_ROOT_PART
            echo "resize2fs $_DST_ROOT_PART"
            resize2fs $_DST_ROOT_PART
        else
            echo "dd failed (first 4MiB)." > /tmp/error.$TMP_LABEL
        fi
    fi
    if [ -s /tmp/error.$TMP_LABEL ]; then
        echo "$1: `cat /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        return
    fi
    e2fsck -f -p $_DST_ROOT_PART
    echo "mkfs.vfat -F 32 -n EFI $_DST_EFI_PART"
    mkfs.vfat -F 32 -n EFI $_DST_EFI_PART > /dev/null
    if [ "$_DST_STRAGE_PART" ]; then
        echo "mkfs($DST_STRAGE_FS) $_DST_STRAGE_PART"
        case "$DST_STRAGE_FS" in
            ext4) mkfs.ext4 -q -F -L STRAGE $_DST_STRAGE_PART ;;
            vfat) mkfs.vfat -F 32 -n STRAGE $_DST_STRAGE_PART > /dev/null ;;
            exfat) _is_inst exfatprogs +; mkfs.exfat -n STRAGE $_DST_STRAGE_PART ;;
            ntfs) _is_inst ntfs-3g +; mkfs.ntfs -Q -L STRAGE $_DST_STRAGE_PART ;;
            *) wipefs -a $_DST_STRAGE_PART ;;
        esac
    fi
    udevadm settle
    _fs $LINENO mount $_DST_ROOT_PART /mnt/usb
    mkdir -p /mnt/usb/boot/efi
    _correct_uuid /mnt/usb/etc/fstab $DEBIAN_ROOT_PART $_DST_ROOT_PART $_DST_EFI_PART || return
    sed -i /mnt/usb/etc/fstab -e '/^[^#].*[[:space:]]swap[[:space:]]/s/^/#/' # SSDのスワップはUSBには無い
    _usb_interfaces /mnt/usb/etc/network/interfaces
    _correct_uuid /mnt/usb/etc/grub.d/40_custom $DEBIAN_ROOT_PART $_DST_ROOT_PART || return
    rm -f /mnt/usb/opt/U.opt /mnt/usb/opt/U.diff # U.diff は以前の版が残したもの
    printf 'STRAGE=""\nNEXT%s=%sGB-rescue\nSH=%s\n' $RESCUE_GB $RESCUE_GB $SH > /mnt/usb/opt/U.opt
    # FSTAB_ADD（_fstab_add、複数行のこともある）は引き継ぐ
    awk '/^FSTAB_ADD=/ {f = 1} f {print} f && /"$/ && !/^FSTAB_ADD="$/ {f = 0}' /opt/U.opt >> /mnt/usb/opt/U.opt
    _fs $LINENO mount $_DST_EFI_PART /mnt/usb/boot/efi
    _rescue_entry=`_entry_titles /mnt/usb | grep "^RAM-.*+${RESCUE_GB}gb-base$" | tail -n1`
    # BIOS（MBR＋BIOS boot区画）とUEFI（EFI/BOOT/BOOTX64.EFI）の両方。grub.cfg は共用。--no-nvram で今の機械の起動設定には触らない
    _change_root $1 /mnt/usb "
dpkg -s grub-pc-bin > /dev/null 2>&1 || apt-get install -y grub-pc-bin
dpkg -s grub-efi-amd64-bin > /dev/null 2>&1 || apt-get install -y grub-efi-amd64-bin
sed -i '/^#*GRUB_DISABLE_OS_PROBER=/d' /etc/default/grub; echo GRUB_DISABLE_OS_PROBER=true >> /etc/default/grub
update-grub 2> /dev/null
grub-install --target=i386-pc $_DST_DISK
grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram --no-uefi-secure-boot
grub-editenv /boot/grub/grubenv set 'saved_entry=$_rescue_entry'
"
    echo "-> $_DST_DISK (BIOS/UEFI, $_rescue_entry)"
}

desktop_select() { # -d)
    local _list=/tmp/desktop.$TMP_LABEL _sel _n _i _task _name _line _pairs="" _yn _from="" _opt
    # 使う RAMDISK の大きさ: RESCUE_GB（4GB）では最小の xfce4 でも収まらないので、EXTRA_GB（8GB、-u が作る）
    local _gb=${EXTRA_GB:-$((RESCUE_GB*2))}
    # debconf の問い（既定のディスプレイマネージャ等）・設定ファイルを置き換えるかの問いで止まらないように（既定の答え／今のファイルを残す）
    # （. U で読むので export せず、apt-get ごとに付ける。export は ( ) の中だけ）
    local _apt="env DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"

    if [ ! "$ON_RAMDISK" ] || [ ! "`hostname | grep GB-`" ] || [ "$RAMDISK_GB" -lt "$_gb" ]; then
        # SSD の上（RAMDISK_GB は RESCUE_GB）や 4GB-base で「Please boot 4GB-base」と出していた
        echo "$1: Please boot ${_gb}GB-base (RAM-*+${_gb}gb-base, '. U -n'; ${RESCUE_GB}GB is too small for a desktop). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ ! "`hostname | grep GB-base$`" ]; then # デスクトップ等のホスト（8GB-KDE 等）: BASE.u へ戻してから入れる（起動し直さなくていい）
        if [ "`_in_gui`" ]; then
            # 戻すとデスクトップ（とその中の端末）ごと消えるので、テキストのコンソール（Ctrl+Alt+F3 等）か ssh から
            echo "$1: On `hostname`: log in on a text console (Ctrl+Alt+F3) and type '. U -d' there. : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
        if [ ! -f /opt/BASE.u ]; then
            echo "$1: /opt/BASE.u: not exist. : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
        _from=`hostname`
    fi
    _fs $LINENO mount $MNT_DEBIAN
    _fs $LINENO mount $mnt_strage
    if [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
        echo "$1: Strage-area needed ('. U -a'). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    # 一覧（1行に「パッケージ 名前」）
    if [ "$ON_UBUNTU" ]; then
        echo $DESKTOP_LIST | tr ' ' '\n' | tr ':' ' ' > $_list
    else
        LANG=C tasksel --list-tasks | awk -F'\t' '{split($1, a, " "); if (a[2] ~ /.-desktop$/) {d = $2; gsub(/[^A-Za-z0-9]+/, "-", d); print a[2], d}}' > $_list
    fi
    if [ ! -s $_list ]; then
        echo "$1: No desktop list. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    echo " No)NAME (package) [image already in STRAGE]"
    _n=1
    while read _task _name
    do
        # 括弧の中は主のパッケージだけ（2026-11-25、直接のユーザー指摘: GNOME の「,」で足した端末等まで並べると、
        # 中身が多いように見える）。「+」は推奨も入れる
        _label=`echo ${_task#+} | sed -e 's/,.*//'`
        case "$_task" in
            +*) _label="$_label +recommends" ;;
        esac
        if [ -f $strage_opt/${RAMDISK_GB}GB-$_name.img ]; then
            echo " $_n)$_name ($_label) [${RAMDISK_GB}GB-$_name.img]"
        else
            echo " $_n)$_name ($_label)"
        fi
        _n=$((_n+1))
    done < $_list
    echo "  )<EXIT>"
    _ask _sel "Input No (e.g. '2' or '2 5'):"
    for _i in $_sel
    do
        if [ ! "`echo $_i | grep -E '^[0-9]+$'`" ] || [ "$_i" -lt 1 ] || [ "$_i" -ge "$_n" ]; then
            echo "$1: $_i: Invalid No. : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
        _line=`sed -n ${_i}p $_list | tr ' ' ':'`
        case " $_pairs " in
            *" $_line "*) ;; # 同じ番号を2回
            *) _pairs="$_pairs $_line" ;;
        esac
    done
    if [ ! "$_pairs" ]; then
        return
    fi
    echo
    for _line in $_pairs
    do
        if [ -f $strage_opt/${RAMDISK_GB}GB-${_line#*:}.img ]; then # 既にあれば上書き（一覧の [] に出ているもの）
            echo "-> $strage_opt/${RAMDISK_GB}GB-${_line#*:}.img (already exists: overwrite)"
        else
            echo "-> $strage_opt/${RAMDISK_GB}GB-${_line#*:}.img (new)"
        fi
    done
    if [ "$_from" ]; then
        echo "($_from -> BASE.u: the desktop stops now)"
    fi
    _ask _yn "Install and save? (Y/N): " N
    if [ "$_yn" != "Y" ] && [ "$_yn" != "y" ]; then
        return
    fi
    if [ "$_from" ]; then
        echo "systemctl isolate multi-user.target"
        systemctl isolate multi-user.target # ディスプレイマネージャとデスクトップを止める
        _output_u BASE.u -p $LINENO
        $_apt autoremove --purge < /dev/null
        if [ "$ON_UBUNTU" ]; then
            _desktop_ubuntu off
        fi
    fi
    if [ ! "`_on_line`" ]; then
        _net_restart
    fi
    cd /opt
    echo "apt-get update -y"
    apt-get update -y
    echo "apt-get upgrade -y"
    $_apt upgrade < /dev/null
    (export DEBIAN_FRONTEND=noninteractive; _install_standard < /dev/null)
    echo "apt-get install -y $JP_LIST"
    $_apt install $JP_LIST < /dev/null
    _output_u JP.u $LINENO # デスクトップを入れる前（2つ目からはここまで戻してから入れる）
    _n=0
    for _line in $_pairs
    do
        _task=${_line%%:*}
        _name=${_line#*:}
        if [ "$_n" -gt 0 ]; then
            _output_u JP.u -p $LINENO
            $_apt autoremove --purge < /dev/null
            if [ "$ON_UBUNTU" ]; then
                _desktop_ubuntu off
            fi
            if [ ! "`_on_line`" ]; then
                _net_restart
            fi
        fi
        echo "HOST:${RAMDISK_GB}GB-$_name"
        if [ "$ON_UBUNTU" ]; then
            case "$_task" in
                +*) _opt="" ;; # 「+」: 推奨も入れる
                *) _opt="$DESKTOP_APT_OPT" ;;
            esac
            echo "apt-get install -y $_opt `echo ${_task#+} | tr , ' '`"
            $_apt install $_opt `echo ${_task#+} | tr , ' '` < /dev/null # < /dev/null: 抜けた問いがあっても待たずにエラーで終わる
            _desktop_ubuntu on
        else
            echo "apt-get install -y task-$_task"
            $_apt install task-$_task < /dev/null
            _nvidia_desktop
        fi
        # 保存する前に、起動の時（-r）と同じ設定（swapcaps の kxkbrc・dconf 等）と usilic を入れておく
        # （起動の時に書くだけだと、自動ログインがそれより先だと最初のログインで効かない）
        rm -f /tmp/dot_files.$TMP_LABEL
        DOT_FILES
        _put_usilic $1
        _save_host $1 $_name . # STRAGEの ?GB-名前.img（あれば上書き）
        _n=$((_n+1))
    done
    rm -f /opt/JP.u $MNT_DEBIAN/opt/JP.u
    echo "$1:$_pairs : $LINENO" >> /tmp/log.$TMP_LABEL
    # 最後に入れたもの（今の RAMDISK の中身）は -n で選んで起動し直す（2026-11-26、直接のユーザー依頼）。前は
    # 「Start ?GB-名前 now?」と聞き、Y ならそのまま graphical.target にしていたが、デスクトップは出ても音が鳴らなかった
    echo "$1: '. U -n' to boot. : $LINENO" | tee -a /tmp/log.$TMP_LABEL
}

_usilic_libs() { # $2 の usilic に足りないライブラリ（ldd の not found）を、DEBIAN区画の dpkg の記録（/var/lib/dpkg/info/*.list）から引いて入れる（$1 オプション）
    local _lib _pkg _pkgs="" _missing=""

    for _lib in `ldd $2 | awk '/=> not found/ {print $1}'`
    do
        _pkg=`grep -l "/$_lib\$" $MNT_DEBIAN/var/lib/dpkg/info/*.list 2>/dev/null | head -n1 | sed -e 's@.*/@@' -e 's/\.list$//'`
        if [ ! "$_pkg" ]; then
            # DEBIAN区画に無ければ（-u が BASE.u へ戻した時に外れる）名前から推して、apt にあれば
            # （libSDL2_ttf-2.0.so.0 -> libsdl2-ttf-2.0-0、libfoo.so.6 -> libfoo6）
            _pkg=`echo $_lib | tr 'A-Z_' 'a-z-' | sed -e 's/\.so\.\([0-9]*\)$/-\1/' -e 's/^\(.*[a-z]\)-\([0-9]*\)$/\1\2/'`
            apt-cache show $_pkg > /dev/null 2>&1 || _pkg=""
        fi
        if [ "$_pkg" ]; then
            _pkgs="$_pkgs $_pkg"
        else
            _missing="$_missing $_lib"
        fi
    done
    if [ "$_missing" ]; then
        echo "$1:$_missing: package not found. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    if [ "$_pkgs" ]; then
        if [ ! "`_on_line`" ]; then
            _net_restart
        fi
        echo "apt-get install -y$_pkgs"
        if ! apt-get install -y $_pkgs; then
            apt-get update -y
            apt-get install -y $_pkgs
        fi
        apt-get clean
    fi
}

_put_usilic() { # DEBIAN区画でビルドした usilic（~/.local）を RAMDISK のホームへ入れる（$1 オプション）。ライブラリが足りなければ入れる
    local _home=/home/$USR _src=$MNT_DEBIAN/home/$USR _rc _i _tools="" _libs _deb _ver
    local _line='PATH=$HOME/.local/bin:$PATH; export PATH'
    local _files=".local/bin/usilic .local/lib/usilic .local/share/applications/usilic.desktop .local/usilic-web"
    local _bin=$_home/.local/bin/usilic _desktop=$_home/.local/share/applications/usilic.desktop

    if [ ! "$ON_RAMDISK" ] || ! mountpoint -q $MNT_DEBIAN; then
        return
    fi
    # 2026-11-25、直接のユーザー依頼（16GB-KDE に g++ が無く、usilic を入れ直せなかった）: DEBIAN区画で make deb した
    # usilic_*.deb（/opt、無ければリポジトリの src/cpp/build）があれば、新しいものを apt で入れる（依存も入る）。
    # 入っている版と同じなら入れない。前に ~/.local へ写したもの（PATH で /usr/bin より先）は消す
    _deb=`ls -t $MNT_DEBIAN/opt/usilic_*.deb $_src/git/usilic/src/cpp/build/usilic_*.deb 2>/dev/null | head -n1`
    if [ "$_deb" ]; then
        _ver=`dpkg-deb -f $_deb Version 2>/dev/null`
        if [ "`dpkg-query -W -f='${Version}' usilic 2>/dev/null`" != "$_ver" ]; then
            for _i in `seq 1 30` # rc.local はネットにつながる前に動くことがある
            do
                if [ "`_on_line`" ]; then
                    break
                fi
                sleep 2
            done
            echo "apt-get install -y $_deb"
            if ! apt-get install -y $_deb < /dev/null; then
                apt-get update -y
                apt-get install -y $_deb < /dev/null
            fi
            echo "$1: usilic -> $_deb : $LINENO" >> /tmp/log.$TMP_LABEL
        fi
        if [ -e $_home/.local/bin/usilic ] && [ -x /usr/bin/usilic ]; then
            echo "rm -rf $_home/.local/bin/usilic $_home/.local/lib/usilic $_desktop"
            rm -rf $_home/.local/bin/usilic $_home/.local/lib/usilic $_desktop
        fi
        _bin=/usr/bin/usilic
        _desktop=/usr/share/applications/usilic.desktop
    elif [ ! -x $_src/.local/bin/usilic ]; then
        return
    elif [ ! -x $_home/.local/bin/usilic ]; then # 前に入れて保存したもの（イメージの中）があれば、そのまま
        cd $_src
        echo "cd $_src; tar cf - $_files | tar xfp - -C $_home"
        tar cf - `ls -d $_files 2>/dev/null` | tar xfp - -C $_home
        # tar はファイルだけを写すので、途中のディレクトリ（.local・.local/bin・.local/share 等）は root で作られる
        # （2026-11-25、16GB-KDE で xfe が ~/.local へ書けなかった）
        chown -R $USR:$USR $_home/.local
        cd /opt
        for _rc in .profile .bashrc
        do
            if [ ! "`grep -xF "$_line" $_home/$_rc 2>/dev/null`" ]; then
                echo "$_line" >> $_home/$_rc
                chown $USR:$USR $_home/$_rc
            fi
        done
        command -v update-desktop-database > /dev/null 2>&1 && update-desktop-database $_home/.local/share/applications
        echo "$1: usilic -> $_home/.local : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    # ログインした時に usilic（-g）を出す（デスクトップによって端末が出たり出なかったりするので、usilic は必ず）
    if [ -f $_desktop ]; then
        mkdir -p $_home/.config/autostart
        cp $_desktop $_home/.config/autostart
        chown $USR:$USR $_home/.config # 無ければ mkdir -p が root で作る
        chown -R $USR:$USR $_home/.config/autostart
    fi
    for _i in $USILIC_TOOLS
    do
        # 新しい版（Ubuntu 26.10 等）では p7zip-full は無く 7zip。起動のたびに入れ直そうとし、ネットが無いと 60秒待った
        if [ ! "`_is_inst $_i`" ] && { [ "$_i" != "p7zip-full" ] || [ ! "`_is_inst 7zip`" ]; }; then
            _tools="$_tools $_i"
        fi
    done
    _libs=`ldd $_bin 2>/dev/null | grep 'not found'`
    if [ "$_tools" ] || [ "$_libs" ]; then
        # （アイコンから起動すると、端末からと違って「shared libraries」のメッセージも出ずに何も起きない）
        for _i in `seq 1 30` # rc.local はネットにつながる前に動くことがある
        do
            if [ "`_on_line`" ]; then
                break
            fi
            sleep 2
        done
    fi
    if [ "$_tools" ]; then
        echo "$1: usilic:$_tools -> install : $LINENO" >> /tmp/log.$TMP_LABEL
        echo "apt-get install -y$_tools"
        if ! apt-get install -y $_tools < /dev/null; then
            apt-get update -y
            apt-get install -y $_tools < /dev/null
        fi
        apt-get clean
    fi
    if [ "$_libs" ]; then
        echo "$1: usilic: missing libraries -> install : $LINENO" >> /tmp/log.$TMP_LABEL
        _usilic_libs $1 $_bin
    fi
}

_has_desktop() { # デスクトップ（X11 か Wayland のセッション）が入っていれば「desktop」
    if [ "`ls /usr/share/xsessions /usr/share/wayland-sessions 2>/dev/null | grep '\.desktop$'`" ]; then
        echo desktop
    fi
}

_in_gui() { # この U.sh がデスクトップの中（の端末）から動いていれば「gui」（祖先のプロセスの DISPLAY・WAYLAND_DISPLAY を見る。sudo は消すので）
    local _p=$$

    while [ "$_p" ] && [ "$_p" -gt 1 ]
    do
        if tr '\0' '\n' < /proc/$_p/environ 2>/dev/null | grep -qE '^(DISPLAY|WAYLAND_DISPLAY)='; then
            echo gui
            return
        fi
        _p=`awk '/^PPid:/ {print $2}' /proc/$_p/status 2>/dev/null`
    done
}

erase_base() { # -e)
    local _SSD_PART _SHM_PART _mounted_part _pkgs _yn _option=$1

    if [ ! "$ON_NONE" ] && [ ! "$ON_WSL" ]; then
        echo "$_option: Not on a NONE-KERNEL. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ ! -f /opt/BASE.u ]; then
        echo "$_option: BASE.u: No such file.  Please type 'sudo touch /opt/BASE.u'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _ask _yn "Delete base? (Y/N): " N
    if [ "$_yn" != "Y" ] && [ "$_yn" != "y" ]; then
        return
    fi
    if cd /usr/src; then
        rm -f build CONFIG_NONE
        rm -rf linux-source-$KERNEL_VERSION linux-config-$KERNEL_VERSION
    fi
    cd /opt
    _fs $LINENO umount $OPT_BUILD
    _fs $LINENO umount $mnt_strage
    if [ "`_is_inst light-locker`" ] && [ "`ps auxw | grep light-locker | grep -v grep`" ]; then
        killall light-locker
    fi
    _pkgs=`dpkg -l | awk '$1 == "ii" && $2 ~ /^linux-image/ {print $2}' | grep -E '[+][0-9]+gb$'`
    if [ "$_pkgs" ]; then
        dpkg --purge $_pkgs
    fi
    _SSD_PART=`grep ^/dev /etc/mtab | grep -ve $DEBIAN_ROOT_PART -ve ^/dev/shm | awk '{print $1}'`
    _SHM_PART=`grep ^/dev/shm /etc/mtab | awk '{print $2}'`
    for _mounted_part in $_SSD_PART $_SHM_PART
    do
        _fs $LINENO umount $_mounted_part
    done
    _SSD_PART=`grep ^/dev /etc/mtab | grep -ve $DEBIAN_ROOT_PART -ve ^/dev/shm | awk '{print $1}'`
    _SHM_PART=`grep ^/dev/shm /etc/mtab | awk '{print $2}'`
    if [ "$_SSD_PART" ] || [ "$_SHM_PART" ]; then
        echo "$_option: $_SSD_PART $_SHM_PART: Busy! : $LINENO" >> /tmp/log.$TMP_LABEL
    else
        _output_u DEBIAN.u -p $LINENO
        echo "rm -f /opt/BASE.u"
        rm -f /opt/BASE.u
        echo "apt-get clean"
        apt-get clean
        echo "rm -rf /home/$USR/.cache"
        rm -rf /home/$USR/.cache
        echo "cp -fv /opt/grub.ORG /etc/default/grub"
        cp -fv /opt/grub.ORG /etc/default/grub
        head -n5 /etc/grub.d/40_custom > /tmp/40_custom.$TMP_LABEL
        cat /tmp/40_custom.$TMP_LABEL > /etc/grub.d/40_custom
        mkdir -p /tmp/bak.$TMP_LABEL
        cd /opt || return
        # カーネルの.deb（linux-image-*+??gb 等）も消す（-u でビルドし直す。ビルド用イメージはSTRAGEに残るので初回の1/4ほどで済む）
        echo "mv -fv *.sh U.opt DEBIAN.u grub.ORG U_update.log /tmp/bak.$TMP_LABEL"
        mv -fv *.sh U.opt DEBIAN.u grub.ORG U_update.log /tmp/bak.$TMP_LABEL 2>/dev/null
        echo "rm -rf /opt/* /usr/local/bin/U"
        rm -rf /opt/* /usr/local/bin/U
        cd /tmp/bak.$TMP_LABEL || return
        echo "mv -fv *.sh U.opt DEBIAN.u grub.ORG U_update.log /opt"
        mv -fv *.sh U.opt DEBIAN.u grub.ORG U_update.log /opt 2>/dev/null
        cd /opt
        echo "update-grub"
        update-grub
        _output_u . $LINENO
        echo "Please type 'sudo bash (or dash) /opt/U.sh'[Enter]" >> /tmp/log.$TMP_LABEL
    fi
    ls -l /opt | grep -v total
}

kernel_remake() { # -k)
    if ( [ "$ON_NONE" ] || [ "$ON_RAMDISK" ] ) && [ "$mnt_strage" = "$MNT_DEBIAN" ]; then # $BUILD.img を展開する場所
        echo "$1: Strage-area needed ('. U -a'). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ "$ON_WSL" ] && [ "$2" = "." ]; then # WSL用カーネルのカレント設定はパス
        echo "$1: Please type '. U -k ??(GB)'[Enter]" >> /tmp/log.$TMP_LABEL
        return
    fi
    _is_inst openssl +
    if ! _compile $1 $2 $3 $4; then
        return
    fi
    # 印（KERNEL_K=、Python 版の kernel_remake と同じ）。-u は、印のある大きさで .deb が SSD の /opt にあるカーネルの土台を作り、
    # その大きさでは配布のカーネルの土台を作らない（2026-12-15。前は印を付けず、/opt へ移しても使われなかった）
    local _gb="" _marks _f
    if [ "$2" = "." ]; then
        _gb=$RAMDISK_GB
    elif expr "$2" : "[0-9][0-9]*$" > /dev/null; then
        _gb=$2
    fi
    if [ ! "$_gb" ]; then
        return
    fi
    _marks=`(sed -n 's/^KERNEL_K="*\([^"]*\)"*$/\1/p' /opt/U.opt; echo $_gb) | tr ' ' '\n' | grep . | sort -nu | tr '\n' ' ' | sed -e 's/ $//'`
    if [ "$ON_RAMDISK" ]; then
        _fs $LINENO mount $MNT_DEBIAN
    fi
    for _f in /opt/U.opt `[ "$ON_RAMDISK" ] && echo $MNT_DEBIAN/opt/U.opt`
    do
        grep -v '^KERNEL_K=' $_f > /tmp/opt.$TMP_LABEL 2>/dev/null
        echo "KERNEL_K=\"$_marks\"" >> /tmp/opt.$TMP_LABEL
        cat /tmp/opt.$TMP_LABEL > $_f
    done
    rm -f /tmp/opt.$TMP_LABEL
    echo "KERNEL_K=\"$_marks\" -> /opt/U.opt"
    if [ "$mnt_strage" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
        echo "To use this kernel instead of the distribution's for ${_gb}GB: 'mv $strage_opt/linux-*+${_gb}gb_*.deb /opt' on the NONE-KERNEL (SSD) and '. U -u'."
    else
        echo "To make 'RAM-*+${_gb}gb-base' with this kernel: '. U -u' on the NONE-KERNEL."
    fi
}

_entry_titles() { # $1/etc/grub.d/40_custom の起動項目名（1行に1つ）
    grep "^menuentry '" $1/etc/grub.d/40_custom 2>/dev/null | sed -e "s/^menuentry '\([^']*\)'.*/\1/"
}

next_host() { # -n)
    local _list=/tmp/next.$TMP_LABEL _entry _name _line _gb _n=1 _yn

    if [ "$ON_WSL" ]; then
        echo "$1: Not supported. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _fs $LINENO mount $MNT_DEBIAN
    _fs $LINENO mount $mnt_strage
    cat /dev/null > $_list
    # ホスト（?GB-*.img と ?GB-base）: その大きさの RAM-*+?gb-base で起動し、rc.local が .img を展開する
    for _name in `ls $strage_opt $MNT_DEBIAN/opt 2>/dev/null | grep '^[0-9][0-9]*GB-.*\.img$' | sed -e 's/\.img$//' | sort -u` \
                 `_entry_titles $MNT_DEBIAN | sed -n 's/^RAM-.*+\([0-9][0-9]*\)gb-base$/\1GB-base/p' | sort -u`
    do
        _gb=${_name%%GB-*}
        if [ "$_gb" -gt "$MEM_TOTAL_GB" ] || [ ! "`_entry_titles $MNT_DEBIAN | grep "^RAM-.*+${_gb}gb-base$"`" ]; then
            continue # メモリが足りないか、そのカーネルが無い
        fi
        echo "H:$_name" >> $_list
    done
    _entry_titles $MNT_DEBIAN | grep -v '^RAM-' | sed -e 's/^/E:/' >> $_list
    while read _line
    do
        echo " $_n)${_line#*:}"
        _n=$((_n+1))
    done < $_list
    echo "  )<EXIT>"
    _ask _n "Input No:"
    case "$_n" in
        ''|*[!0-9]*) return ;;
    esac
    _line=`sed -n "${_n}p" $_list`
    if [ ! "$_line" ]; then
        return
    fi
    _name=${_line#*:}
    if [ "${_line%%:*}" = H ]; then
        _gb=${_name%%GB-*}
        grep -v "^NEXT${_gb}=" /opt/U.opt > /tmp/opt.$TMP_LABEL
        echo "NEXT${_gb}=$_name" >> /tmp/opt.$TMP_LABEL
        cat /tmp/opt.$TMP_LABEL > /opt/U.opt
        if [ "$ON_RAMDISK" ]; then
            cp /opt/U.opt $MNT_DEBIAN/opt
        fi
        echo "NEXT${_gb}=$_name -> /opt/U.opt"
        _name=`_entry_titles $MNT_DEBIAN | grep "^RAM-.*+${_gb}gb-base$" | tail -n1`
    fi
    # GRUB_DEFAULT=saved（-u で設定）なので、update-grub せず grubenv の saved_entry だけ書き換える
    echo "grub-editenv $MNT_DEBIAN/boot/grub/grubenv set saved_entry=$_name"
    grub-editenv $MNT_DEBIAN/boot/grub/grubenv set "saved_entry=$_name"
    if [ ! "`grep '^GRUB_DEFAULT=saved' $MNT_DEBIAN/etc/default/grub`" ]; then
        echo "$1: GRUB_DEFAULT is not 'saved' in $MNT_DEBIAN/etc/default/grub. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    _ask _yn "Reboot now? (Y/n): " n
    if [ ! "$_yn" ] || [ "$_yn" = "Y" ] || [ "$_yn" = "y" ]; then
        cd /opt
        # STRAGE も外してから（exFAT・NTFS（FUSE）は、再起動の時に systemd が外すのを待たされることがある）
        if [ "$mnt_strage" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
            _fs $LINENO umount $mnt_strage
        fi
        _fs $LINENO umount $MNT_DEBIAN
        sync
        reboot
    fi
}

_u_bak() { # -o 名前（-i・-p 無し）: DEBIAN区画の /opt に同じ名前の記録があれば 名前.u.bak へ写してから書く
    # （2026-11-25、「-o 名前.u -i」のつもりで -i を忘れ、よそで取った記録を今のホストの記録で上書きし、RAMDISK では
    # DEBIAN区画の控えまで上書きしてしまった。-i・-p は別のオプションにした）
    local _u=$1 _dir=/opt

    if [ ! "$_u" ] || [ "$2" ]; then
	return
    fi
    if [ "$_u" = "." ]; then
	_u="`hostname`".u
    elif [ ! "`echo $_u | grep \.u$`" ]; then
	_u=${_u}.u
    fi
    if [ "$ON_RAMDISK" ]; then
	_fs $LINENO mount $MNT_DEBIAN
	_dir=$MNT_DEBIAN/opt
    fi
    if [ -f $_dir/$_u ]; then
	cp -p $_dir/$_u $_dir/$_u.bak
	echo "-o: $_dir/$_u: already exist -> $_dir/$_u.bak : $LINENO" | tee -a /tmp/log.$TMP_LABEL
    fi
}

output_u() { # -o)
    _u_bak $2 $3
    _output_u $2 $3 $4
}

input_u() { # -i) 記録にあって今無いものを入れる（もとの「-o 名前 -i」）
    if [ ! "$2" ] || [ "$2" = "." ]; then
	echo "$1: Please type '. U -i filename'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    _output_u $2 -i
}

purge_u() { # -p) 記録に無いものを外す（もとの「-o 名前 -p」）
    if [ ! "$2" ] || [ "$2" = "." ]; then
	echo "$1: Please type '. U -p filename'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    _output_u $2 -p
}

_enabled_units() { # 有効なサービス（init.d スクリプトから systemd が生成したもの＝generated を含む）
    systemctl list-unit-files --type=service --state=enabled,generated --no-legend | awk '{print $1}' | grep -v '@\.service$'
}

_start_rc() { # next_host でホストイメージを展開した後、systemd で全サービスを初期化
    local _BASE_UNITS=`cat $MNT_DEBIAN/opt/rc_systemd.txt 2>/dev/null | tr '\n' ' '`
    local _unit

    cat /dev/null > /tmp/error.$TMP_LABEL
    if [ ! "$ON_UBUNTU" ] && [ -f "$NETWORK_MANAGER_CONF" ]; then # Debian: ifupdown から NetworkManager へ
	echo "systemctl stop networking.service"
	systemctl stop networking.service 2>/dev/null
	sed -i /etc/network/interfaces -e "s/allow-hotplug/#allow-hotplug/" -e "s/iface/#iface/" -e "s/#iface lo/iface lo/"
	if [ "`grep -F 'managed=false' $NETWORK_MANAGER_CONF`" ]; then
	    sed -i $NETWORK_MANAGER_CONF -e "s/managed=false/managed=true/"
	fi
	systemctl enable NetworkManager.service 2>/dev/null
    fi
    echo "systemctl daemon-reload"
    systemctl daemon-reload # 展開したイメージのユニット（init.d スクリプト分も含む）を読み込み直す
    # D-Bus にも、展開した許可の設定（/usr/share/dbus-1/system.d）を。自分でも読み直すが、間に合わないと、足したサービスが
    # 「not allowed to own the service」で倒れ、Debian 14 の Xfce で polkit・NetworkManager・lightdm が動かなかった（項目1607）
    echo "systemctl reload dbus.service"
    systemctl reload dbus.service 2>> /tmp/error.$TMP_LABEL
    if [ "$ON_UBUNTU" ] && command -v netplan > /dev/null 2>&1; then
        # Ubuntu: イメージの netplan（デスクトップでは 90-U-network-manager.yaml でレンダラが NetworkManager）を反映する。
        # しないと、NetworkManager を入れたイメージ（GNOME-Live 等）で、networkd が持っていた enp5s0 の IP アドレスが無くなった
        _netplan_ether # 作った機械と有線の名前が違っても（2026-12-05）
        echo "netplan apply"
        netplan apply 2>> /tmp/error.$TMP_LABEL
        # 展開は上書きだけなので、イメージで切った networkd が、土台の側のリンクで有効のまま残る。有線は NetworkManager のものに
        # なり、wait-online が時間切れ（2分）まで待って失敗した（項目1602）
        if [ -f "$NETPLAN_NM" ] && [ -f "$NETWORK_MANAGER_CONF" ]; then
            echo "systemctl disable --now systemd-networkd"
            systemctl disable --now systemd-networkd-wait-online.service systemd-networkd.service systemd-networkd.socket 2> /dev/null
        fi
    fi
    for _unit in `_enabled_units`
    do
	case "$_unit" in
	    rc-local.service|display-manager.service|gdm*|lightdm*|sddm*|wdm*|xdm*) # 自分自身（rc.local）と DM は除外
		continue ;;
	    dbus.service|dbus-broker.service|systemd-logind.service|systemd-journald*) # システムのバスは再起動しない
		# （再起動すると logind がバスから切れて応えなくなり、lightdm が「Failed to get list of logind seats:
		# Timeout was reached」で25秒待った。バスは設定の変化を自分で読み直す）
		continue ;;
	esac
	case " $_BASE_UNITS " in
	    *" $_unit "*) # BASE にもあるもの: 動いていれば再起動（設定がイメージ側に変わっているため）
		systemctl try-restart --no-block $_unit 2>> /tmp/error.$TMP_LABEL ;;
	    *) # イメージで追加されたもの: この起動中に一度も起動していなければ起動
		if [ "`systemctl show -p ExecMainStartTimestampMonotonic --value $_unit 2>/dev/null`" = "0" ]; then
		    echo "systemctl start $_unit"
		    systemctl start --no-block $_unit 2>> /tmp/error.$TMP_LABEL
		fi ;;
	esac
    done
    if [ -f "$NETWORK_MANAGER_CONF" ]; then
	echo "systemctl start NetworkManager.service"
	systemctl start --no-block NetworkManager.service 2>> /tmp/error.$TMP_LABEL
    fi
    # キーボードの設定（/etc/default/keyboard の XKBOPTIONS 等）を udev に読み直させてから X を起動する。
    # udev が起動の時に読んだのは土台（BASE）の /etc/default/keyboard で、イメージ側の ctrl:swapcaps が X の既定に入らなかった
    echo "udevadm trigger --subsystem-match=input --action=change"
    udevadm trigger --subsystem-match=input --action=change 2>> /tmp/error.$TMP_LABEL
    udevadm settle --timeout=10 2>/dev/null
    if [ -L /etc/systemd/system/display-manager.service ]; then # DM は最後に
	echo "systemctl start display-manager.service"
	systemctl start --no-block display-manager.service 2>> /tmp/error.$TMP_LABEL
    elif [ "`systemctl get-default`" = "graphical.target" ]; then
	echo "systemctl start graphical.target"
	systemctl start --no-block graphical.target 2>> /tmp/error.$TMP_LABEL
    fi
    if [ -s /tmp/error.$TMP_LABEL ]; then
	echo "`cat /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
    fi
}

_tmp_debian() {
    if [ -d /tmp/$DEBIAN.$TMP_LABEL ]; then
	return
    fi
    if [ ! "$DEBIAN_ROOT_UUID" ]; then
	DEBIAN_ROOT_UUID=`grep -F -e 'remount-ro' /etc/fstab | awk -F= '{print $2}' | awk '{print $1}'`
    fi
    echo "mkdir /tmp/$DEBIAN.$TMP_LABEL"
    mkdir /tmp/$DEBIAN.$TMP_LABEL
    echo "cd /tmp/$DEBIAN.$TMP_LABEL"
    cd /tmp/$DEBIAN.$TMP_LABEL
    echo "mkdir -p $RAM_DIR_LIST"
    mkdir -p $RAM_DIR_LIST
    echo "mknod dev/console c 5 1"
    mknod dev/console c 5 1
    echo "chmod 600 dev/console"
    chmod 600 dev/console
    echo "mknod dev/null c 1 3"
    mknod dev/null c 1 3
    echo "chmod 666 dev/null"
    chmod 666 dev/null
    echo "chmod 777 tmp"
    chmod 777 tmp
    echo "ln -sf usr/bin usr/lib usr/lib64 usr/sbin ."
    ln -sf usr/bin usr/lib usr/lib64 usr/sbin .
    if [ ! "$1" ] || [ "$1" = "+" ]; then
	echo "mkdir etc"
	mkdir etc
	echo 'grep -F -ve /mnt/debian -ve $MNT_DEBIAN -ve /boot/efi -ve /mnt/ext4 -ve /mnt/ntfs -ve /mnt/exfat -ve /mnt/zfs /etc/fstab | awk (/ -> /dev/ram, swap file -> #) > etc/fstab'
	# ルートの行は「/dev/ram / ext4 errors=remount-ro」（ON_RAMDISK はこれで見分ける。Ubuntu の fstab は /dev/disk/by-uuid/〜 で
	# errors=remount-ro も無い）。ルートの区画の中のスワップファイル（Ubuntu の /swap.img）は RAMDISK に無いので外す
	grep -F -ve /mnt/debian -ve $MNT_DEBIAN -ve /boot/efi -ve /mnt/ext4 -ve /mnt/ntfs -ve /mnt/exfat -ve /mnt/zfs /etc/fstab | \
	    awk '$1 !~ /^#/ && $2 == "/" {print "/dev/ram / ext4 errors=remount-ro 0 1"; next} $1 ~ /^\// && $1 !~ /^\/dev\// && $3 == "swap" {print "#" $0; next} {print}' > etc/fstab
	echo 'echo "UUID=$DEBIAN_ROOT_UUID $MNT_DEBIAN ext4 rw,noauto	    0 1" >> etc/fstab'
	echo "UUID=$DEBIAN_ROOT_UUID $MNT_DEBIAN ext4 rw,noauto	    0 1" >> etc/fstab
	if [ "$1" = "+" ]; then
	    echo "mkdir bin.usr-is-merged lib.usr-is-merged sbin.usr-is-merged"
	    mkdir bin.usr-is-merged lib.usr-is-merged sbin.usr-is-merged
	fi
    fi
    echo "cd -"
    cd -
}

_ramdisk_update_grub() { # RAMDISK: update-grub を、DEBIAN区画の中で本物の update-grub をするもの（/usr/local/sbin/update-grub）に
    # 2026-12-05、直接のユーザー指摘:「RAMDISK上でupdate-grubをやると/boot/grub/grub.cfgのrootがRAMDISKのUUIDとなって起動不能となる。」（ユーザー判断で、止めるのではなく DEBIAN区画の中で実行する。grub の包みの更新で走る時も、dpkg の PATH は /usr/local/sbin が先）
    if [ ! "$ON_RAMDISK" ]; then
        return
    fi
    mkdir -p /usr/local/sbin
    sed -e "s|@MNT@|$MNT_DEBIAN|g" > /usr/local/sbin/update-grub <<'EOF'
#!/bin/sh
# U.sh -r が RAMDISK の時に置く（/usr/local/sbin/update-grub、再起動すれば無くなる）。RAMDISK の / のまま update-grub すると、
# grub.cfg の root が /dev/ram0 の UUID になって起動できなくなるので、DEBIAN区画（@MNT@）の中で本物の update-grub をする
mnt=@MNT@
m=""
if ! mountpoint -q $mnt; then
    if ! mount $mnt; then
        echo "update-grub: $mnt: can't mount (on RAMDISK, update-grub runs in the DEBIAN partition)." >&2
        exit 1
    fi
    m=y
fi
echo "update-grub in $mnt (RAMDISK)"
if command -v arch-chroot > /dev/null 2>&1; then
    arch-chroot $mnt update-grub "$@"
    r=$?
else
    for d in dev proc sys; do mount --bind /$d $mnt/$d; done
    chroot $mnt update-grub "$@"
    r=$?
    for d in sys proc dev; do umount $mnt/$d; done
fi
if [ "$m" ]; then
    umount $mnt
fi
exit $r
EOF
    chmod 755 /usr/local/sbin/update-grub
    # grub-install はしない（2026-12-05、直接のユーザー判断:「RAMDISK稼働ではgrub-installを何か（シェルスクリプト等）に置き換えておけば、RAMDISKでは実行不能、とかなんとかメッセージを出して終了でいいいのでは？」）
    cat > /usr/local/sbin/grub-install <<'EOF'
#!/bin/sh
# U.sh -r が RAMDISK の時に置く（/usr/local/sbin/grub-install、再起動すれば無くなる）。RAMDISK の / のまま grub-install すると、
# EFI 等の GRUB が /dev/ram0 の UUID を探すようになって起動できなくなるので、しない。終わりの値は 0（grub の包みの更新の
# postinst が失敗にならないように）
echo "grub-install: not run on RAMDISK (boot from the SSD etc. and run it there)." >&2
exit 0
EOF
    chmod 755 /usr/local/sbin/grub-install
}

rc_local_only() { # -r)
    local _shm _next_host _img _need_kb _cap_kb _x
    local _TMPFS_OPT="-o size=${TMPFS_KB}K"

    if [ -f "/opt/BASE.u" ]; then
        return
    fi
    timedatectl set-local-rtc 0
    # RAMDISK（ram0）の ext4 は root 用の予約（mkfs.ext4 の既定で5%、4GB で約210MB）を持たない。RAMDISK では使い道が無い
    if [ -b /dev/ram0 ]; then
        echo "tune2fs -m 0 /dev/ram0"
        tune2fs -m 0 /dev/ram0 > /dev/null
    fi
    if [ "$SHM_LIST" ] && [ "$MEM_TOTAL_GB" -ge "$RESCUE_GB" ]; then
        cd /
        mkdir -p /opt/shm.$TMP_LABEL
        for _shm in $SHM_LIST
        do
            mkdir -p /opt/shm.$TMP_LABEL/$_shm
            # 「.*」は「.」「..」も含む。uutils（Ubuntu 26.04 の rust-coreutils）の mv は「/home/.」を /home そのものとして
            # 写し、/home/home ができた。隠しファイルは「.[!.]*」「..?*」で（合うものが無ければ、そのまま mv のエラーになるだけ）
            mv /$_shm/* /$_shm/.[!.]* /$_shm/..?* /opt/shm.$TMP_LABEL/$_shm 2>/dev/null
            _fs_try $LINENO mount -t tmpfs $_TMPFS_OPT /dev/shm /$_shm # できなければ、元のディレクトリへ戻すだけ
            mv /opt/shm.$TMP_LABEL/$_shm/* /opt/shm.$TMP_LABEL/$_shm/.[!.]* /opt/shm.$TMP_LABEL/$_shm/..?* /$_shm 2>/dev/null
        done
    fi
    # 起動の時なので、マウントできなくても止めない（イメージが見つからず ?GB-base のまま起動する）
    _fs_try $LINENO mount $MNT_DEBIAN
    _fs_try $LINENO mount $mnt_strage
    cp $MNT_DEBIAN/opt/BASE.u /opt
    cd /opt
    _next_host=`grep "^NEXT${RAMDISK_GB}=" /opt/U.opt | tail -n1 | sed -e "s/^NEXT${RAMDISK_GB}=//"`
    if [ ! "$_next_host" ]; then
        _next_host=${RAMDISK_GB}GB-base
    fi
    if [ ! "`echo $_next_host | grep base$`" ]; then # ホストのイメージを展開（rescue はDEBIAN区画とSTRAGEの新しい方、それ以外はSTRAGEを先に探す）
        # rescue は _save_host がDEBIAN区画に置く（rescue-USB でSTRAGEがある時だけSTRAGE、2026-12-29）。両方あれば新しい方
        # （STRAGEにある古いものは、前の版の U.sh が置いたもの）
        if [ "$_next_host" = "${RAMDISK_GB}GB-rescue" ]; then
            if [ -f $MNT_DEBIAN/opt/$_next_host.img ]; then
                _img=$MNT_DEBIAN/opt/$_next_host.img
            fi
            if [ -f $strage_opt/$_next_host.img ] && ( [ ! "$_img" ] || [ $strage_opt/$_next_host.img -nt "$_img" ] ); then
                _img=$strage_opt/$_next_host.img
            fi
        elif [ -f $strage_opt/$_next_host.img ]; then
            _img=$strage_opt/$_next_host.img
        elif [ -f $MNT_DEBIAN/opt/$_next_host.img ]; then
            _img=$MNT_DEBIAN/opt/$_next_host.img
        fi
        if [ ! "$_img" ]; then
            echo "-r: $_next_host.img: not exist (booted as ${RAMDISK_GB}GB-base). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            _next_host=${RAMDISK_GB}GB-base
        fi
    fi
    if [ "$_img" ]; then
        echo "tar xfp $_img -> /"
        if _fs_try $LINENO mount -o loop,ro $_img /tmp/loop0.$TMP_LABEL; then
            # 収まるか（2026-11-27）。収まらないまま展開すると途中で場所が尽き、書きかけのライブラリ（libacl.so.1 等が
            # 「file too short」）で rc.local が止まって、getty も ssh も出なかった（_save_host の最後の確かめと同じ式）
            _need_kb=`df -k /tmp/loop0.$TMP_LABEL | sed -n 2p | awk '{print $3}'`
            for _x in $SHM_LIST
            do
                if [ -d /tmp/loop0.$TMP_LABEL/$_x ]; then
                    _need_kb=$((_need_kb - `du -skx /tmp/loop0.$TMP_LABEL/$_x | cut -f1`))
                fi
            done
            _need_kb=$((_need_kb + `du -skc /usr/lib/modules/* 2>/dev/null | tail -n1 | cut -f1` + RAMDISK_MARGIN_KB))
            _cap_kb=`df -k / | sed -n 2p | awk '{print $2}'`
            if [ "$_need_kb" -gt "$_cap_kb" ]; then
                echo "-r: $_next_host.img: ${_need_kb}KB > RAMDISK ${_cap_kb}KB (booted as ${RAMDISK_GB}GB-base). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
                _fs $LINENO umount /tmp/loop0.$TMP_LABEL
                _next_host=${RAMDISK_GB}GB-base
                _img=""
            else
                cd /tmp/loop0.$TMP_LABEL
                # 起動中のRAMDISKのもの（fstab は rc.local が u_root= で書いた）とtar自身は上書きしない。イメージ自体は書き換えない
                # 読む側の失敗も知らせる（2026-12-31、SATA の BadCRC・I/O error で一部が読めないまま展開され、lightdm が黒いままだった）
                { tar cf - --exclude=etc/fstab --exclude=etc/rc.local --exclude=etc/network/interfaces --exclude=usr/bin/tar --exclude=usr/local/lib/usilic-py *; echo $? > /tmp/tar_status.$TMP_LABEL; } | tar xfp - -C / # usilic-py: rc.local が写した DEBIAN区画の新しいもの（項目1587）
                _tar_status=`cat /tmp/tar_status.$TMP_LABEL 2>/dev/null`
                if [ "${_tar_status:-0}" != 0 ]; then
                    echo "-r: $_next_host.img: read error (tar $_tar_status): check the disk and its cable (dmesg: I/O error). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
                fi
                cd /opt
                _fs $LINENO umount /tmp/loop0.$TMP_LABEL
            fi
        else
            _next_host=${RAMDISK_GB}GB-base
            _img=""
        fi
    fi
    _ramdisk_update_grub # イメージを展開した後で（イメージの /usr/local/sbin に負けない）
    _fstab_add # イメージの /etc/fstab は展開しないので、その後で
    DOT_FILES
    cat <<EOF > /tmp/hosts.$TMP_LABEL
127.0.0.1	localhost
127.0.1.1	$_next_host
EOF
    if [ "$BAK_HOST" ]; then
        echo $BAK_HOST|tr ' ' '\t' >> /tmp/hosts.$TMP_LABEL
        grep -ve "127.0.0.1" -ve "127.0.1.1" -ve "`echo $BAK_HOST|awk '{print $1}'`" /etc/hosts >> /tmp/hosts.$TMP_LABEL
    else
        grep -ve "127.0.0.1" -ve "127.0.1.1" /etc/hosts >> /tmp/hosts.$TMP_LABEL
    fi
    cp /tmp/hosts.$TMP_LABEL /etc/hosts
    if [ "$_img" ]; then
        echo $_next_host > /etc/hostname # /opt/U.optの「NEXT?=」の値をホスト名に設定
        hostnamectl set-hostname $_next_host
        _start_rc
    fi
    if [ "`_has_desktop`" ]; then # -i（取り込み）は廃止。デスクトップのあるホストには、無ければ入れる
        _put_usilic -r
    fi
    cd /opt
}

_fstab_add() { # -r: /opt/U.opt の FSTAB_ADD（/etc/fstab の行、1行に1つ）を /etc/fstab へ足す。同じマウントポイントの行は置き換える
    # （2026-12-29、直接のユーザー依頼: 4GB-rescue で録画マシンのディレクトリを cifs でマウントする /etc/fstab の行が
    # ベースイメージの中にあって変えにくい。U.opt で書き換えられるように）。例（U.opt、複数なら改行で区切る）:
    #   FSTAB_ADD="//192.168.3.90/rec /mnt/rec cifs rw,user=usilic,pass=U,_netdev,nofail 0 0"
    # noauto の無い行はここでマウントする（起動の後なので、systemd は fstab を読み終えている）
    local _line _mp

    if [ ! "$FSTAB_ADD" ]; then
        return
    fi
    echo "$FSTAB_ADD" | while read -r _line
    do
        case "$_line" in
            ""|"#"*) continue ;;
        esac
        _mp=`echo "$_line" | awk '{print $2}'`
        awk -v m="$_mp" '$1 ~ /^#/ || $2 != m' /etc/fstab > /tmp/fstab_add.$TMP_LABEL
        echo "$_line" >> /tmp/fstab_add.$TMP_LABEL
        cat /tmp/fstab_add.$TMP_LABEL > /etc/fstab
        echo "$_line -> /etc/fstab (FSTAB_ADD)"
        mkdir -p $_mp
        if [ "`echo "$_line" | awk '{print $3}'`" = cifs ]; then
            _is_inst cifs-utils +
        fi
    done
    rm -f /tmp/fstab_add.$TMP_LABEL
    systemctl daemon-reload
    echo "$FSTAB_ADD" | while read -r _line
    do
        case "$_line" in
            ""|"#"*) continue ;;
        esac
        _mp=`echo "$_line" | awk '{print $2}'`
        if ! echo "$_line" | awk '{print $4}' | tr ',' '\n' | grep -qx noauto && ! mountpoint -q $_mp; then
            echo "mount $_mp"
            if ! timeout 60 mount $_mp; then # ネットが無い等。起動は止めない
                echo "-r: mount $_mp: failed (FSTAB_ADD). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            fi
        fi
    done
}

_save_host() {
    local _new_host _host_list _ram_img_kb _used_kb _free_kb _plus _bak="" _excl _x _dst _bld
    local _work_area=$WORK_AREA
    local _shm_kb _cap_kb _mod_kb _need_kb

    if [ "`hostname | grep GB-base$`" ] && [ "$2" = "." ]; then
        echo "$1: Can't save to base-host. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _fs $LINENO mount $MNT_DEBIAN
    _fs $LINENO mount $mnt_strage
    if [ "$ON_UBUNTU" ] && [ ! "$ON_RAMDISK" ] && [ ! "$ON_NONE" ]; then
        _new_host=`hostname`
        if [ ! "`echo $_new_host|grep -F ${RAMDISK_GB}GB`" ]; then
            _new_host=${RAMDISK_GB}GB-$_new_host
        fi
        if [ "$2" = "+" ]; then
            _plus=+
        fi
    elif [ "$2" = "." ]; then
        _new_host=`hostname`
    elif [ "$ON_NONE" ]; then
        _new_host=${RAMDISK_GB}GB-rescue
    elif [ "$2" ] && [ "$3" = "." ]; then
        _new_host=${RAMDISK_GB}GB-${2#${RAMDISK_GB}GB-}
    elif [ "$2" ]; then
        _host_list=`ls -r $strage_opt $MNT_DEBIAN/opt 2>/dev/null | grep "^${RAMDISK_GB}GB-.*\.img$" | sed -e 's/\.img$//' | sort -u`
        _new_host=${RAMDISK_GB}GB-${2#${RAMDISK_GB}GB-}
        if [ "`echo "$_host_list" | grep -x "$_new_host"`" ]; then
            echo "$1: $_new_host: already exist. To overwrite, type '. U $1 $2 .'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
    fi
    if [ ! "$_new_host" ]; then
        echo "$1: Please type '. U $1 name' or '. U $1 .'[Enter] : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    # STRAGEが無い（DEBIAN区画に保存する）時は、rescue の上書きだけ
    if ( [ ! "$ON_UBUNTU" ] || [ "$ON_RAMDISK" ] ) && [ "$mnt_strage" = "$MNT_DEBIAN" ] && [ "$_new_host" != "${RAMDISK_GB}GB-rescue" ]; then
        echo "$1: $_new_host: Strage-area needed ('. U -a'). Without it, only ${RAMDISK_GB}GB-rescue can be saved. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    # rescue-USB（DEBIAN区画がUSBメモリ）でSTRAGEが無い: USBメモリの上で4GBのイメージを作り、控えも置くと1時間以上かかるので、
    # 先にSTRAGEを設定してもらう（STRAGEがあれば、作るのも控えもSTRAGEで、USBメモリへは出来たイメージを1回写すだけ）
    # RAMDISK の上（rescue-USB で起動した時）だけ。USB の外付け SSD に入れた Debian の -u（ON_NONE）は、STRAGE がまだ無くても
    # 速いので止めない（2026-12-29、Z390UD の外付け SSD に入れ直した Debian 13 の -u がここで止まった。直接のユーザー報告）
    if [ "$ON_RAMDISK" ] && [ "$mnt_strage" = "$MNT_DEBIAN" ] && [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ] && [ "`_on_usb`" ]; then
        echo "$1: $_new_host: on a USB memory, Strage-area needed (too slow without it). Type '. U -a', then '. U $1 $2'. : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        return
    fi
    if [ "$4" = "-" ] || [ "$ON_NONE" ] || ( [ "$ON_UBUNTU" ] && [ ! "$ON_RAMDISK" ] ); then
        _work_area=opt
    fi
    echo "HOST:$_new_host"
    _fs $LINENO umount /usr/src
    if [ "`grep -F /usr/src /etc/mtab`" ]; then
        echo "$1: /usr/src: Busy. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    cd $mnt_strage
    echo "apt-get clean"
    apt-get clean
    if [ "$ON_NONE" ] || ( [ "$ON_UBUNTU" ] && [ ! "$ON_RAMDISK" ] ); then
        # 使用量（カーネルのモジュールと IMG_EXCLUDE を除く）の NUMERATOR/10 倍＋100MB
        # （RAMDISKに入るかは、作った後にイメージの中身の実際の使用量で確かめる）
        cd /
        _used_kb=`du -skxc [e-h]* root srv usr var 2>/dev/null | tail -n1 | cut -f1`
        _used_kb=$((_used_kb - `du -skxc usr/lib/modules $IMG_EXCLUDE 2>/dev/null | tail -n1 | cut -f1`))
        if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ]; then # rescue は RESCUE_EXCLUDE も入れない（2026-12-02、Ubuntu の 5GB-rescue で
            # /usr/src 等まで数えて、DEBIAN区画の /opt の空きが足りないと止まった）
            _used_kb=$((_used_kb - `du -skxc $RESCUE_EXCLUDE 2>/dev/null | tail -n1 | cut -f1`))
        fi
        _ram_img_kb=$((_used_kb*NUMERATOR/10 + 100000))
        echo "used: ${_used_kb}KB -> img: ${_ram_img_kb}KB"
    else
        _ram_img_kb=`df | grep \/$ | awk '{print $3}'`
        _ram_img_kb=$((`_tmpfs_size $_ram_img_kb | tail -n1`*11/10)) # ルートシステム長の1.1倍
    fi
    # 保存先: rescue はDEBIAN区画（-m でUSBへそのまま写り、STRAGEが無くても起動できる）、それ以外はSTRAGE。
    # ただし rescue-USB（DEBIAN区画がUSBメモリ）でSTRAGEがあれば、rescue もSTRAGEへ（2026-12-29、直接のユーザー依頼「USBメモリは
    # 容量に乏しく書き込みも非常に遅いのでSTRAGEへ保存してほしい。マシンが替われば起動できないのはやむなしでいい」。
    # 8GB-rescue を作って -s したら、STRAGE を設定した後でも USB メモリの /mnt/debian/opt へ写そうとして失敗した）。
    # -r は rescue をDEBIAN区画とSTRAGEの新しい方から起動する（STRAGEが無いマシンでは USB メモリの方）。
    # RAMDISK の上だけ（-u は DEBIAN区画の /opt の rescue を使う。USB の外付け SSD の -u も DEBIAN区画へ）
    # 4GB（RESCUE_GB）以外の rescue（8GB-rescue）も、RAMDISK の上でSTRAGEがあればSTRAGEへ（2026-12-31、直接のユーザー依頼。
    # 内蔵SSDの8GB-rescue が DEBIAN区画へ入っていた。-u が作り -m が写すのは RESCUE_GB の rescue だけなので、それは DEBIAN区画のまま）
    if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ] && ( [ ! "$ON_RAMDISK" ] || [ "$mnt_strage" = "$MNT_DEBIAN" ] || ( [ ! "`_on_usb`" ] && [ "$RAMDISK_GB" = "$RESCUE_GB" ] ) ); then
        _dst=$MNT_DEBIAN/opt
    else
        _dst=$strage_opt
    fi
    # イメージを作る場所: rescue でSTRAGEがあればSTRAGE（出来てから保存先へ写す）、それ以外は保存先
    _bld=$_dst
    if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
        _bld=$strage_opt
    fi
    mkdir -p $_dst $_bld
    # rescue の上書き: 今のイメージを控えてから消す（失敗したらそこから戻す）。
    # STRAGEがあれば、STRAGEへ .BAK.img としてそのまま写す（圧縮しない。保存先（USBメモリ等）に控えを置かない）。
    # STRAGEが無ければ、保存先に .BAK.gz を圧縮して置く
    if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ] && [ -f $_dst/$_new_host.img ]; then
        if [ "$_bld" != "$_dst" ]; then
            echo "cp $_dst/$_new_host.img $_bld/$_new_host.BAK.img"
            if cp $_dst/$_new_host.img $_bld/$_new_host.BAK.img; then
                _bak=$_bld/$_new_host.BAK.img
            else
                rm -f $_bld/$_new_host.BAK.img
            fi
        else
            echo "gzip -c $_dst/$_new_host.img > $_dst/$_new_host.BAK.gz"
            if gzip -c $_dst/$_new_host.img > $_dst/$_new_host.BAK.gz; then
                _bak=$_dst/$_new_host.BAK.gz
            else
                rm -f $_dst/$_new_host.BAK.gz
            fi
        fi
        if [ ! "$_bak" ]; then
            echo "$1: $_new_host.BAK: failed (no space?). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            cd /opt
            return
        fi
        rm -f $_dst/$_new_host.img
        ls -l $_bak
    fi
    # 保存先（と作る場所）にイメージを置く空きがあるか
    for _x in `echo $_dst $_bld | tr ' ' '\n' | sort -u`
    do
        if [ "$_x" = "$_dst" ] && [ "$_bld" != "$_dst" ]; then # 別の所で作るなら、保存先は作った後に実際の大きさで（下の mv の前）
            continue # （2026-12-02、Ubuntu の 5GB-rescue: 見積もり 4611201KB > 空き 4373380KB で止まったが、前の実際は約 4.1GB）
        fi
        _free_kb=`df -k $_x/ | sed -n 2p | awk '{print $4}'`
        echo "free: ${_free_kb}KB ($_x)"
        if [ "$_ram_img_kb" -gt "$_free_kb" ]; then
            echo "$1: $_new_host: img ${_ram_img_kb}KB > free ${_free_kb}KB ($_x). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            _restore_bak $_bak $_dst/$_new_host.img
            cd /opt
            return
        fi
    done
    if [ "$_work_area" = "opt" ] || [ $_ram_img_kb -gt "`_tmpfs_size | tail -n1`" ]; then # _ram_img_kbが/dev/shmの空きよりも大きい
        # dd で 0 を書かず、中身の無いファイルにする（空きは上で確かめた）
        echo "truncate -s $((_ram_img_kb*1000)) $_bld/IMG0.img"
        rm -f $_bld/IMG0.img
        truncate -s $((_ram_img_kb*1000)) $_bld/IMG0.img 2>/tmp/error.$TMP_LABEL
        if [ $? -ne 0 ]; then
            echo "$1: IMG0.img: `tail -n1 /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            rm -f $_bld/IMG0.img
            _restore_bak $_bak $_dst/$_new_host.img
            cd /opt
            return
        fi
        mkfs.ext4 -q -m 0 $_bld/IMG0.img # root 用の予約（既定の5%）は要らない（展開するだけ。予約があると df が 100% に見えた）
        echo "mount -o loop $_bld/IMG0.img /tmp/loop0.$TMP_LABEL"
        _fs $LINENO mount -o loop $_bld/IMG0.img /tmp/loop0.$TMP_LABEL
    else
        _fs $LINENO umount /tmp/loop0.$TMP_LABEL
        echo "mount -t tmpfs -o size=${_ram_img_kb}K /dev/shm /tmp/shm0.$TMP_LABEL"
        _fs $LINENO mount -t tmpfs -o size=${_ram_img_kb}K /dev/shm /tmp/shm0.$TMP_LABEL
        echo "truncate -s $((_ram_img_kb*1000)) /tmp/shm0.$TMP_LABEL/IMG0.img"
        truncate -s $((_ram_img_kb*1000)) /tmp/shm0.$TMP_LABEL/IMG0.img
        mkfs.ext4 -q -m 0 /tmp/shm0.$TMP_LABEL/IMG0.img
        echo "mount -o loop /tmp/shm0.$TMP_LABEL/IMG0.img /tmp/loop0.$TMP_LABEL"
        _fs $LINENO mount -o loop /tmp/shm0.$TMP_LABEL/IMG0.img /tmp/loop0.$TMP_LABEL
    fi
    cd /
    # カーネルのモジュールは入れない（RAMの土台の側にある）。tar で外す（前は /tmp へ mv していたが、Debian 13 の /tmp は
    # tmpfs なので、途中で止まったり停電したりすると SSD の /usr/lib/modules が無くなった）
    _excl=""
    if [ "$_plus" = "+" ]; then # 今のカーネルのものだけ入れる
        for _x in usr/lib/modules/*
        do
            if [ "${_x##*/}" != "$UNAME_R" ]; then
                _excl="$_excl --exclude=$_x"
            fi
        done
    else
        _excl="--exclude=usr/lib/modules/*"
    fi
    for _x in $IMG_EXCLUDE # 「--exclude=home/*/…」はファイル名に当たらないので展開されない
    do
        _excl="$_excl --exclude=$_x"
    done
    if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ]; then
        set -f # 「--exclude=usr/src/*」を展開させない
        for _x in $RESCUE_EXCLUDE
        do
            _excl="$_excl --exclude=$_x"
        done
        set +f
    fi
    echo "tar cf - $_excl [e-h]* root srv usr var | tar xfp - -C /tmp/loop0.$TMP_LABEL"
    tar cf - $_excl [e-h]* root srv usr var | tar xfp - -C /tmp/loop0.$TMP_LABEL 2>/tmp/error.$TMP_LABEL
    _tmp_debian $_plus
    cd /tmp/$DEBIAN.$TMP_LABEL
    tar cf - * | tar xfp - -C /tmp/loop0.$TMP_LABEL
    cd /opt
    if [ "$_new_host" = "${RAMDISK_GB}GB-rescue" ] && [ "$RESCUE_DOC_LINK" ] && [ "$RESCUE_GB" != "$EXTRA_GB" ]; then
        mkdir -p /tmp/loop0.$TMP_LABEL/etc/dpkg/dpkg.cfg.d
        echo "# U.sh -u: $RESCUE_DOC_LINK -> $MNT_DEBIAN (RESCUE_DOC_LINK)" > /tmp/loop0.$TMP_LABEL/etc/dpkg/dpkg.cfg.d/U-rescue-doc
        for _x in $RESCUE_DOC_LINK
        do
            echo "ln -s $MNT_DEBIAN/$_x /tmp/loop0.$TMP_LABEL/$_x"
            rm -rf /tmp/loop0.$TMP_LABEL/$_x
            ln -s $MNT_DEBIAN/$_x /tmp/loop0.$TMP_LABEL/$_x
            echo "path-exclude=/$_x/*" >> /tmp/loop0.$TMP_LABEL/etc/dpkg/dpkg.cfg.d/U-rescue-doc
        done
    fi
    df /tmp/loop0.$TMP_LABEL
    _used_kb=`df -k /tmp/loop0.$TMP_LABEL | sed -n 2p | awk '{print $3}'` # イメージの中身の実際の使用量
    # そのうちRAMDISK（ram0）に入る分（SHM_LIST のディレクトリは、-r で tmpfs の方に入る）
    _shm_kb=0
    for _x in $SHM_LIST
    do
        if [ -d /tmp/loop0.$TMP_LABEL/$_x ]; then
            _shm_kb=$((_shm_kb + `du -skx /tmp/loop0.$TMP_LABEL/$_x | cut -f1`))
        fi
    done
    _fs $LINENO umount /tmp/loop0.$TMP_LABEL
    if [ -s /tmp/error.$TMP_LABEL ]; then
        echo "$1: `cat /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        rm -f $_bld/IMG0.img
        _fs $LINENO umount /tmp/shm0.$TMP_LABEL
        _restore_bak $_bak $_dst/$_new_host.img
        return
    fi
    if [ -f $_bld/IMG0.img ] && [ "$_bld" != "$_dst" ]; then # 中身の無い所は場所を取らない（mv も穴のまま写す）
        _x=`du -k $_bld/IMG0.img | cut -f1`
        _free_kb=`df -k $_dst/ | sed -n 2p | awk '{print $4}'`
        echo "img: ${_x}KB, free: ${_free_kb}KB ($_dst)"
        if [ "$_x" -gt "$_free_kb" ]; then
            echo "$1: $_new_host: img ${_x}KB > free ${_free_kb}KB ($_dst). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            rm -f $_bld/IMG0.img
            _fs $LINENO umount /tmp/shm0.$TMP_LABEL
            _restore_bak $_bak $_dst/$_new_host.img
            return
        fi
    fi
    if [ -f $_bld/IMG0.img ]; then
        echo "mv $_bld/IMG0.img $_dst/$_new_host.img"
        if ! mv $_bld/IMG0.img $_dst/$_new_host.img; then
            echo "$1: $_new_host.img: failed (no space?). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            rm -f $_dst/$_new_host.img $_bld/IMG0.img
            _restore_bak $_bak $_dst/$_new_host.img
            return
        fi
    else
        echo "mv /tmp/shm0.$TMP_LABEL/IMG0.img $_dst/$_new_host.img"
        if ! mv /tmp/shm0.$TMP_LABEL/IMG0.img $_dst/$_new_host.img; then #_44)
            echo "$1: $_new_host.img: failed (no space?). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            rm -f $_dst/$_new_host.img
            _fs $LINENO umount /tmp/shm0.$TMP_LABEL
            _restore_bak $_bak $_dst/$_new_host.img
            return
        fi
        _fs $LINENO umount /tmp/shm0.$TMP_LABEL
    fi
    ls -l $_dst/${RAMDISK_GB}GB* $_bak
    df $_dst/
    # RAMDISKに収まるか（最後のチェック）。収まらなくてもイメージは残す（中を見て削るものを決められるように）
    # RAMDISKに入るのは「中身 − SHM_LIST の分 ＋ カーネルのモジュール（RAMの土台の側にある）＋ 余裕」。
    # RAMDISK の容量は ${RAMDISK_GB}GB ではなく、同じ大きさで mkfs.ext4 した時の df の大きさ（4GB で 3764096KB）
    _cap_kb=`_ramdisk_cap_kb $RAMDISK_GB`
    _mod_kb=`du -skc /usr/lib/modules/*+${RAMDISK_GB}gb 2>/dev/null | tail -n1 | cut -f1`
    _need_kb=$((_used_kb - _shm_kb + ${_mod_kb:-0} + RAMDISK_MARGIN_KB))
    echo "$_new_host.img: used ${_used_kb}KB - $SHM_LIST ${_shm_kb}KB + modules ${_mod_kb}KB + margin ${RAMDISK_MARGIN_KB}KB = ${_need_kb}KB / RAMDISK ${_cap_kb}KB"
    if [ ! "$_plus" ] && [ "$_cap_kb" ] && [ "$_need_kb" -gt "$_cap_kb" ]; then
        echo "$1: $_new_host.img: ${_need_kb}KB > ${RAMDISK_GB}GB RAMDISK ${_cap_kb}KB (over $((_need_kb - _cap_kb))KB, can't boot). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        echo "mount -o loop,ro $_dst/$_new_host.img /mnt; du -sh /mnt/* /mnt/usr/* /mnt/usr/share/*" >> /tmp/log.$TMP_LABEL
    fi
    cd /opt
}

_ramdisk_cap_kb() { # $1 GB の RAMDISK（_update_base と同じ大きさで mkfs.ext4）に入る量（KB、df の大きさ）
    # /tmp に作る（RAMDISKでは /opt は ram0 の中で、空きが少ないと mkfs.ext4 のジャーナル等が書けない。/tmp は tmpfs）
    local _img=/tmp/cap.$TMP_LABEL.img _mnt=/tmp/cap.$TMP_LABEL _kb=""

    rm -f $_img
    if truncate -s $(($1*1000*1000*1000)) $_img && mkfs.ext4 -q $_img; then # 中身の無いファイル（実際の場所はほとんど使わない）
        mkdir -p $_mnt
        if mount -o loop,ro $_img $_mnt; then
            _kb=`df -k $_mnt | sed -n 2p | awk '{print $2}'`
            umount $_mnt
        fi
        rmdir $_mnt
    fi
    rm -f $_img
    echo $_kb
}

_restore_bak() { # $1（.BAK.gz か .BAK.img）があれば $2 へ戻す
    if [ "$1" ] && [ -f "$1" ]; then
        case "$1" in
            *.gz)
                echo "zcat $1 > $2"
                zcat $1 > $2 ;;
            *)
                echo "cp $1 $2"
                cp $1 $2 ;;
        esac
    fi
}

_on_usb() { # DEBIAN区画がUSBのディスク（USBメモリ等）にあれば「usb」と出す
    local _disk

    _disk=`lsblk -ndo PKNAME $DEBIAN_ROOT_PART 2>/dev/null`
    if [ "$_disk" ]; then
        lsblk -ndo TRAN /dev/$_disk 2>/dev/null | grep -x usb
    fi
}

save_host() { # -s)
    if [ ! "$ON_RAMDISK" ] && ( [ ! "$ON_UBUNTU" ] || [ "$ON_NONE" ] || [ "$ON_TORAM" ] ); then
        echo "$1: Not on a RAMDISK. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    _save_host $1 $2 $3 $4
}

file_system() { # -f) マウントできる区画（-a と同じ一覧＋vfat）から番号を選んで /mnt/番号 へ。'. U -f -' で全部外す
    # fstab は書き換えない（再起動すれば無くなる）。もうどこかにマウントされている区画は、/mnt/番号 をそこへのリンクにする
    local _sel=/tmp/sel.$TMP_LABEL _line _n _uuid _dev _dir _mp _src

    if [ "$ON_WSL" ]; then
	echo "$1: Not supported. : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    cd /opt
    if [ "$2" = "-" ]; then
	for _dir in `ls -d /mnt/[0-9]* 2>/dev/null`
	do
	    if [ -L $_dir ]; then
		echo "rm $_dir"
		rm -f $_dir
	    else
		echo "umount $_dir"
		_fs $LINENO umount $_dir
		if ! _is_mounted $_dir; then
		    rmdir $_dir 2>/dev/null
		fi
	    fi
	done
	# '. U' が終える時に外さなくなったもの（2026-12-03）: DEBIAN区画（RAMDISK の時）・/boot/efi・ビルド用イメージ・STRAGE
	for _dir in $OPT_BUILD $mnt_strage
	do
	    if [ "$_dir" != "$MNT_DEBIAN" ] && _is_mounted $_dir; then
		echo "umount $_dir"
		_fs $LINENO umount $_dir
	    fi
	done
	if [ "$ON_RAMDISK" ]; then
	    for _dir in /boot/efi $MNT_DEBIAN
	    do
		if _is_mounted $_dir; then
		    echo "umount $_dir"
		    _fs $LINENO umount $_dir
		fi
	    done
	fi
	_umount_disks
	for _dir in $mnt_strage $MNT_DEBIAN
	do
	    if mountpoint -q $_dir 2>/dev/null && [ "`_cwd_in $_dir`" ]; then
		echo "$1 -: in $_dir: `_cwd_in $_dir | tr '\n' ' '`-> 'cd', then '. U -f -' : $LINENO" >> /tmp/log.$TMP_LABEL
	    fi
	done
	return
    elif [ "$2" ]; then
	echo "$1 $2: Invalid option ('. U -f' or '. U -f -'). : $LINENO" >> /tmp/log.$TMP_LABEL
	return
    fi
    _list_parts_tools ntfs exfat ext4 vfat
    echo " No)TYPE DEVICENAME UUID (free) [mounted]"
    # DEBIAN区画も（RAMDISK の時。2026-12-05、直接のユーザー報告: Ubuntu の USB（sdc3）で起動した H67M で、その区画が一覧に出ず選べなかった）
    U_LIST_DEBIAN=y
    _list_parts m ntfs exfat ext4 vfat > $_sel
    U_LIST_DEBIAN=""
    echo
    while read _line
    do
	_n=${_line%%)*}
	_uuid=`echo $_line | sed -n 's/.* UUID=//p'`
	_dev=`blkid -U $_uuid`
	_dir=/mnt/$_n
	_mp=`findmnt -no TARGET $_dev 2>/dev/null | head -n1`
	# 前の /mnt/番号（番号は区画の増減で変わる）は外す
	if [ -L $_dir ]; then
	    rm -f $_dir
	elif _is_mounted $_dir; then
	    _src=`findmnt -no SOURCE $_dir`
	    if [ "$_src" != "$_dev" ]; then
		echo "umount $_dir ($_src)"
		_fs $LINENO umount $_dir
	    fi
	fi
	if [ "$_mp" = "$_dir" ]; then
	    echo "$_dir: $_dev (already mounted)"
	elif [ "$_mp" ]; then
	    rmdir $_dir 2>/dev/null
	    echo "ln -s $_mp $_dir"
	    ln -s $_mp $_dir
	else
	    mkdir -p $_dir
	    # 休止したWindows（高速スタートアップ）のNTFS等は読み書きではマウントできないので、読むだけで
	    if mount -o rw UUID=$_uuid $_dir 2>/tmp/error.$TMP_LABEL || mount -o ro UUID=$_uuid $_dir 2>>/tmp/error.$TMP_LABEL; then
		echo "mount $_dev $_dir (`findmnt -no FSTYPE,OPTIONS $_dir | cut -d, -f1`)"
	    else
		echo "$1: $_dev: can't mount. `head -n1 /tmp/error.$TMP_LABEL` : $LINENO" >> /tmp/log.$TMP_LABEL
		rmdir $_dir 2>/dev/null
	    fi
	fi
    done < $_sel
    rm -f $_sel
}

_umount_disks() { # -f -: 他にマウントされている /dev/sd*・/dev/nvme* も全部外す（手で mount したもの等）。/ と、fstab で起動の時に
    # マウントするもの（noauto でないもの、SSD から起動した時の /boot/efi 等）は除く。外せなければログへ（止めない）
    # 2026-12-05、直接のユーザー依頼:「`-f -`でも残ってしまうので、同オプションでは、現状マウント状態の/dev/sd*（および/dev/nvme*）があれば全てアンマウントでよろしく。」（-f で選べなかった USB の区画を手で /tmp/sdc3 にマウントしていた）
    local _dir

    findmnt -rn -o TARGET,SOURCE | awk '$2 ~ /^\/dev\/(sd|nvme)/ {print $1}' | sort -r | while read _dir
    do
	if [ "$_dir" = "/" ] || [ "`awk -v d="$_dir" '$1 !~ /^#/ && $2 == d && $4 !~ /noauto/' /etc/fstab`" ]; then
	    continue
	fi
	echo "umount $_dir (`findmnt -no SOURCE $_dir | head -n1`)"
	if ! umount $_dir 2>/tmp/error.$TMP_LABEL; then
	    echo "-f -: $_dir: can't umount. `head -n1 /tmp/error.$TMP_LABEL` : $LINENO" >> /tmp/log.$TMP_LABEL
	fi
    done
}

_list_mnt_no() { # -v: -f でマウントした /mnt/番号 の素性と中身
    local _dir _real _info

    for _dir in `ls -d /mnt/[0-9]* 2>/dev/null`
    do
	_real=`readlink -f $_dir`
	if _is_mounted $_real; then
	    _info=`findmnt -no SOURCE,FSTYPE $_real`
	    _info="$_info `blkid -c /dev/null -s UUID -o value ${_info%% *}` (`findmnt -no OPTIONS $_real | cut -d, -f1`)"
	else
	    _info="(not mounted)"
	fi
	if [ "$_real" != "$_dir" ]; then
	    _info="$_info -> $_real"
	fi
	echo
	echo "$_dir: $_info"
	ls -l $_dir/ | grep -v '^total'
    done
}

_other_usilic_py() { # Arch・Fedora・openSUSE: Python 版の U.sh を用意する（入れたばかりの時と、-u のたび。2026-12-14、docs/CHANGES.md 項目1610・1611）。
    # Debian・Ubuntu と同じ「sudo bash /opt/U.sh -u」で始められるように。最小構成の Fedora には git も tar も無い
    local _src=/home/$USR/git/usilic/src/python

    if ! command -v git > /dev/null 2>&1 || ! command -v python3 > /dev/null 2>&1 || ! command -v tar > /dev/null 2>&1; then
        case "$DEBIAN" in
            arch) pacman -S --needed --noconfirm git python tar ;;
            fedora) dnf install -y git python3 tar ;;
            opensuse) zypper --non-interactive install git python3 tar ;;
        esac
    fi
    if [ ! -d /home/$USR/git/usilic ]; then
        echo "git clone https://github.com/haa15030/usilic.git /home/$USR/git/usilic"
        su $USR -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'
    elif [ -d /home/$USR/git/usilic/.git ]; then # 2 回目からの -u: リポジトリの新しいものに（下で毎回写す。項目1611）
        su $USR -c 'cd ~/git/usilic && git pull --ff-only'
    fi
    if [ -f $_src/ush.py ] && [ -f $_src/usilic/ush/data/rc.local ]; then
        echo "$_src -> /usr/local/lib/usilic-py"
        rm -rf /usr/local/lib/usilic-py
        mkdir -p /usr/local/lib/usilic-py
        cp -r $_src/ush.py $_src/usilic.py $_src/usilic /usr/local/lib/usilic-py/
    fi
}

_get_usilic_repo() { # usilic のリポジトリ（~/git/usilic）を取る・新しくする
    local _home=`getent passwd "$USR" | cut -d: -f6`

    _is_inst git +
    if [ ! -d "$_home/git/usilic" ]; then
        echo "git clone https://github.com/haa15030/usilic.git $_home/git/usilic"
        su "$USR" -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic' || return 1
    else
        echo "git pull ($_home/git/usilic)"
        su "$USR" -c 'cd ~/git/usilic && git pull --ff-only'
    fi
}

_install_usilic_py() { # Python 版の usilic（src/python、RESCUE の ^J^R で U.sh を使う）を /usr/local/lib/usilic-py へ、usilic-py で起動
    # （RAM-*-base.gz を作る前に入れるので、?GB-base・rescue・デスクトップのどのホストにもある。python3 は _output_u が外さない）
    local _src=`getent passwd "$USR" | cut -d: -f6`/git/usilic/src/python

    _is_inst python3 +
    if [ ! -f $_src/usilic.py ]; then
        echo "-u: $_src/usilic.py: not exist (usilic-py not installed). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    if [ ! -f $_src/ush.py ] || [ ! -f $_src/usilic/ush/data/rc.local ]; then # リポジトリ（GitHub）のものが古い（Python 版の U.sh が
        # まだ無い）時は、入れ替えない（前は消してから写したので、今のもの・動いている ush.py の data/ も消えた）
        echo "-u: $_src: old (no ush.py), /usr/local/lib/usilic-py not replaced. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    rm -rf /usr/local/lib/usilic-py
    mkdir -p /usr/local/lib/usilic-py
    (cd $_src && tar cf - --exclude=__pycache__ usilic.py ush.py usilic) | tar xf - -C /usr/local/lib/usilic-py # ush.py: U.sh の Python 版
    printf '#!/bin/sh\nexec python3 /usr/local/lib/usilic-py/usilic.py "$@"\n' > /usr/local/bin/usilic-py
    chmod 755 /usr/local/bin/usilic-py
    echo "usilic-py -> /usr/local/lib/usilic-py (RESCUE: ^J^R)"
}

_setup_usilic() { # usilicの環境（tools/setup-debian.sh）を作り、ビルドにだけ要るもの（RESCUE_DEV_PURGE）を外す
    local _home=`getent passwd "$USR" | cut -d: -f6`
    local _bin _lib _pkgs

    _get_usilic_repo || return 1
    if [ "$ON_UBUNTU" ]; then # setup-debian.sh が入れる firefox を snap でなく Mozilla の apt リポジトリから（snap の
        _no_snap_ubuntu       # firefox は snap store から落とすので長く、RAMDISK には snapd も要る）
    fi
    sh "$_home/git/usilic/tools/setup-debian.sh" "$USR" $SETUP_OPT || return 1
    _bin=$_home/.local/bin/usilic
    if [ "$RESCUE_DEV_PURGE" ] && [ -x "$_bin" ]; then
        # usilicが使うライブラリ（libSDL2等）は、-dev を外しても autoremove で消えないよう手動で入れた扱いにする
        _pkgs=`ldd $_bin | awk '$2 == "=>" && $3 ~ /^\// {print $3}' | \
            while read _lib
            do
                dpkg -S $_lib 2>/dev/null || dpkg -S /usr$_lib 2>/dev/null
            done | cut -d: -f1 | sort -u`
        echo "apt-mark manual $_pkgs"
        apt-mark manual $_pkgs > /dev/null
        echo "apt-get purge -y $RESCUE_DEV_PURGE"
        apt-get purge -y $RESCUE_DEV_PURGE
        apt-get autoremove --purge -y
    fi
}

_toram_setup() { # Ubuntu（dracut）: GRUBの「TORAM」（起動オプション toram）で起動した時だけ、ルートの区画を tmpfs へコピーしてそこで動かす（26.04で動いた99ramdisk-rootの作り）
    local _mod=/usr/lib/dracut/modules.d/99ramdisk-root
    local _root_uuid=`findmnt -no UUID /`

    if [ ! "`_is_inst dracut`" ]; then
        echo "$1: dracut is not installed (initramfs-tools?). : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    echo "create $_mod"
    mkdir -p $_mod
    cat <<'EOF' > $_mod/module-setup.sh
#!/bin/sh
# U.sh -u が作る。initrd の中で、ルートの区画（/sysroot）を tmpfs へコピーして差し替える（ramdisk-root.sh）

check() {
    return 0  # 常に組み込む（カーネルが更新されても入る。動くのは起動オプション toram がある時だけ）
}

depends() {
    echo "systemd"  # systemd モジュールに依存
}

install() {
    inst_multiple cp sed grep cat mkdir mount umount df du
    # スクリプトを initramfs に配置
    inst_simple "$moddir/ramdisk-root.sh" /bin/ramdisk-root.sh

    # systemd unit を initramfs に配置して有効化
    inst_simple "$moddir/ramdisk-root.service" \
        "${systemdsystemunitdir}/ramdisk-root.service"

    # initrd-switch-root.target の wants に追加
    mkdir -p "${initdir}/${systemdsystemunitdir}/initrd-switch-root.target.wants"
    ln -sf ../ramdisk-root.service \
        "${initdir}/${systemdsystemunitdir}/initrd-switch-root.target.wants/ramdisk-root.service"
}
EOF
    cat <<'EOF' > $_mod/ramdisk-root.service
[Unit]
Description=Copy rootfs to tmpfs and switch root to RAM
DefaultDependencies=no
After=initrd-root-fs.target
Before=initrd-switch-root.target
Wants=initrd-switch-root.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/ramdisk-root.sh

[Install]
WantedBy=initrd-switch-root.target
EOF
    cat <<'EOF' > $_mod/ramdisk-root.sh
#!/bin/sh
# rootfs を tmpfs にコピーして switch_root 先を差し替える（U.sh -u が作る）
# 起動オプション toram がある時だけ動く（無ければ区画のまま起動。カーネルが更新されて initramfs が作り直されても同じ）。
# toram.size=（既定は80%）で tmpfs の上限。/etc/toram.skip に書いたトップの名前（1行に1つ、swap.img等）はコピーしない。
# tmpfs に入りきらない（コピーした後の空きが toram.free=（MB、既定1024）に満たない）時や、コピーに失敗した時は区画のまま起動する。

NEWROOT="/sysroot"   # dracut では $rootmnt の代わりに /sysroot を使う
RAMROOT="/ramroot"

if ! grep -qw toram /proc/cmdline; then
    exit 0
fi
size=`sed -n 's/.*toram\.size=\([^ ]*\).*/\1/p' /proc/cmdline`
[ -n "$size" ] || size=80%
free_mb=`sed -n 's/.*toram\.free=\([0-9]*\).*/\1/p' /proc/cmdline`
[ -n "$free_mb" ] || free_mb=1024

echo "=== ramdisk-root: start ($size) ==="
mkdir -p ${RAMROOT}
mount -t tmpfs -o size=$size,mode=0755 none ${RAMROOT} || exit 0

# 入りきるか: 区画の使用量（toram.skip の分を引く）＋toram.free ≦ tmpfs の大きさ
set -- `df -k ${NEWROOT} | sed -n 2p`
used_kb=$3
for name in `cat ${NEWROOT}/etc/toram.skip 2>/dev/null`; do
    if [ -e "${NEWROOT}/$name" ]; then
        set -- `du -skx "${NEWROOT}/$name"`
        used_kb=$((used_kb - $1))
    fi
done
set -- `df -k ${RAMROOT} | sed -n 2p`
ram_kb=$2
if [ $((used_kb + free_mb * 1024)) -gt $ram_kb ]; then
    echo "=== ramdisk-root: rootfs ${used_kb}KB + ${free_mb}MB > tmpfs ${ram_kb}KB, booting from disk ==="
    umount ${RAMROOT}
    exit 0
fi

echo "=== ramdisk-root: copying rootfs to RAM ==="
for d in ${NEWROOT}/* ${NEWROOT}/.[!.]*; do
    [ -e "$d" ] || [ -L "$d" ] || continue
    name=${d##*/}
    if grep -qx "$name" ${NEWROOT}/etc/toram.skip 2>/dev/null; then
        if [ -d "$d" ] && [ ! -L "$d" ]; then mkdir -p "${RAMROOT}/$name"; fi
        continue
    fi
    if ! cp -a "$d" ${RAMROOT}/; then
        echo "=== ramdisk-root: copy failed ($name), booting from disk ==="
        umount ${RAMROOT}
        exit 0
    fi
done

# コピーしていないスワップファイルの行は外す（tmpfs上のファイルはどのみちスワップにできない）
sed -i -e 's@^\(/[^[:space:]]*[[:space:]][[:space:]]*none[[:space:]][[:space:]]*swap[[:space:]]\)@#\1@' ${RAMROOT}/etc/fstab

mkdir -p ${RAMROOT}/usr/local/sbin
cat > ${RAMROOT}/usr/local/sbin/update-grub <<'EOS'
#!/bin/sh
echo "[INFO] tmpfs環境のため update-grub はスキップされました"
exit 0
EOS
chmod +x ${RAMROOT}/usr/local/sbin/update-grub

echo "=== ramdisk-root: switching /sysroot to RAM ==="
# /sysroot を tmpfs に差し替え（区画はその下に隠れたまま残る）
# initrd-switch-root.service がここを switch_root するので
mount --make-rprivate /
mount --move ${RAMROOT} ${NEWROOT}

echo "=== ramdisk-root: done ==="
EOF
    chmod 755 $_mod/module-setup.sh $_mod/ramdisk-root.sh
    chmod 644 $_mod/ramdisk-root.service
    if [ ! -f /etc/toram.skip ]; then
        printf 'swap.img\nlost+found\n' > /etc/toram.skip
    fi
    echo "dracut --force --kver $UNAME_R"
    dracut --force --kver $UNAME_R || return
    if [ ! "`grep -F "menuentry 'TORAM'" /etc/grub.d/40_custom`" ]; then # tmpfs で起動する項目（/boot/vmlinuz は最新のカーネル）
        cat <<EOF >> /etc/grub.d/40_custom
menuentry 'TORAM' {
	insmod part_gpt
	insmod part_msdos
	insmod ext2
	search --no-floppy --fs-uuid --set=root $_root_uuid
	echo	'Loading vmlinuz (toram) ...'
	linux	/boot/vmlinuz root=UUID=$_root_uuid ro toram
	echo	'Loading initial ramdisk ...'
	initrd	/boot/initrd.img
}
EOF
        chmod 755 /etc/grub.d/40_custom
    fi
    if [ "`grep '^GRUB_TIMEOUT_STYLE=hidden' /etc/default/grub`" ]; then # メニューを出す
        sed -i /etc/default/grub -e 's/^GRUB_TIMEOUT_STYLE=hidden/GRUB_TIMEOUT_STYLE=menu/' -e 's/^GRUB_TIMEOUT=0$/GRUB_TIMEOUT=5/'
    fi
    update-grub
    df -h /
    free -h
    echo "$1: Select 'TORAM' to run on tmpfs (from another GRUB: 'e' -> add 'toram' to the linux line -> Ctrl-x). : $LINENO" >> /tmp/log.$TMP_LABEL
}

_purge_ubuntu() { # Ubuntu: BASE.u を記録する前に、RAMDISK では要らないもの（UBUNTU_PURGE_LIST）を外す
    local _pkgs _keep

    if [ ! "$ON_UBUNTU" ] || [ ! "$UBUNTU_PURGE_LIST" ]; then
        return
    fi
    set -f # linux-tools-* 等を、ファイル名でなく dpkg-query の型として
    _pkgs=`dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' $UBUNTU_PURGE_LIST 2>/dev/null | awk '$1 == "ii" {print $2}'`
    set +f
    if [ ! "$_pkgs" ]; then
        return
    fi
    echo "apt-get purge -y" $_pkgs
    apt-get purge -y $_pkgs
    # ubuntu-server-minimal 等のメタが一緒に外れると、それが入れたもの（netplan.io・chrony・sudo-rs 等、残すもの）まで
    # autoremove で消えるので、今残っているものは手で入れた扱いに
    _keep=`apt-get -s autoremove 2>/dev/null | awk '$1 == "Remv" {print $2}'`
    if [ "$_keep" ]; then
        echo "apt-mark manual" $_keep
        apt-mark manual $_keep > /dev/null
    fi
}

_purge_python_dev() { # python3 の開発用（*-dev）を外す（2026-12-02、直接のユーザー判断）。記録（BASE.u 等）は python3 を外さない
    # ように ^python3・^libpython3 を載せないので（項目1345）、rescue・カーネルのビルド等が入れた python3-dev 等は「BASE.u -p」で
    # 外れず、それが要るもの（gcc・libc6-dev・libexpat1-dev 等）も残る。usilic の Python 版は python3 の本体だけで動く。
    # 外した後の「BASE.u -p」で、それが要っていたものも外れる。_output_u が「BASE.u -p」の始めに呼ぶ（Ubuntu の TEMPLATE が 2.2G あった）
    local _x

    _x=`dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 2>/dev/null | awk '$1 == "ii" && $2 ~ /^(lib)?python3(\.[0-9]+)?-dev$/ {print $2}' | tr '\n' ' '`
    if [ "$_x" ]; then
        echo "apt-get purge -y $_x"
        env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_x < /dev/null
    fi
}

_purge_ubuntu_tools() { # Ubuntu: UBUNTU_TOOLS_PURGE と、それだけが要っていたものを外し、/opt/BASE.u があればその記録からも消す
    # （記録に残ると「BASE.u -p」で外れず、-i で戻る）。_purge_ubuntu と違い、autoremove の候補に新しく加わったもの（libclang 等）も外す
    local _pkgs _auto _x

    if [ ! "$ON_UBUNTU" ] || [ ! "$UBUNTU_TOOLS_PURGE" ]; then
        return
    fi
    set -f
    _pkgs=`dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' $UBUNTU_TOOLS_PURGE 2>/dev/null | awk '$1 == "ii" {print $2}' | tr '\n' ' '`
    set +f
    if [ ! "$_pkgs" ]; then
        return
    fi
    set -f
    _x=`dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' $UBUNTU_TOOLS_KEEP 2>/dev/null | awk '$1 == "ii" {print $2}' | tr '\n' ' '`
    set +f
    if [ "$_x" ]; then
        echo "apt-mark manual $_x (UBUNTU_TOOLS_KEEP)"
        apt-mark manual $_x
    fi
    dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 2>/dev/null | awk '$1 == "ii" {print $2}' | sort > /tmp/tools0.$TMP_LABEL
    apt-get -s autoremove 2>/dev/null | awk '$1 == "Remv" {print $2}' | sort > /tmp/tools1.$TMP_LABEL
    echo "apt-get purge -y $_pkgs"
    if ! env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_pkgs < /dev/null; then
        # 一つでも外せない（他が要する）と apt は全体を断るので、一つずつ
        for _x in $_pkgs
        do
            echo "apt-get purge -y $_x"
            env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_x < /dev/null
        done
    fi
    _auto=`apt-get -s autoremove 2>/dev/null | awk '$1 == "Remv" {print $2}' | sort | comm -13 /tmp/tools1.$TMP_LABEL - | tr '\n' ' '`
    if [ "$_auto" ]; then
        echo "apt-get purge -y $_auto (only for UBUNTU_TOOLS_PURGE)"
        env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_auto < /dev/null
    fi
    # 外れたもの全部（apt が一緒に外したメタ等も）を記録から
    _x=`dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 2>/dev/null | awk '$1 == "ii" {print $2}' | sort | comm -23 /tmp/tools0.$TMP_LABEL - | tr '\n' ' '`
    echo "UBUNTU_TOOLS_PURGE: removed: $_x"
    if [ "$_x" ] && [ -f /opt/BASE.u ]; then
        echo "BASE.u: -$_x"
        awk -v r=" $_x " '{n = $1; sub(/:.*/, "", n); if (index(r, " " n " ") == 0) print}' /opt/BASE.u > /tmp/tools2.$TMP_LABEL
        chmod 644 /opt/BASE.u
        cat /tmp/tools2.$TMP_LABEL > /opt/BASE.u
        chmod 444 /opt/BASE.u
    fi
    rm -f /tmp/tools0.$TMP_LABEL /tmp/tools1.$TMP_LABEL /tmp/tools2.$TMP_LABEL
}

_apt_nvidia_components() { # Debian: NVIDIA の GPU があれば、純正ドライバのある contrib・non-free を apt の取得元に（2026-11-26）。
    # ZFS を使う時も（zfs-dkms・zfsutils-linux は contrib、2026-11-28）
    local _f=/etc/apt/sources.list.d/debian.sources

    if ( [ ! "$NVIDIA_LIST" ] || ! _nvidia_gpu ) && ( [ ! "$ZFS_LIST" ] || ! _zfs_wanted ); then
        return
    fi
    if [ -f $_f ]; then # deb822 の形（Components: 行）
        if grep '^Components:' $_f | grep -v ' contrib' > /dev/null || grep '^Components:' $_f | grep -v ' non-free\( \|$\)' > /dev/null; then
            echo "sed -i $_f (contrib, non-free)"
            sed -i $_f -e '/^Components:/{/ contrib/!s/$/ contrib/}' -e '/^Components:/{/ non-free\( \|$\)/!s/$/ non-free/}'
            apt update -y
        fi
    else
        _f=/etc/apt/sources.list
        if grep '^deb' $_f | grep -v ' contrib' > /dev/null || grep '^deb' $_f | grep -v ' non-free\( \|$\)' > /dev/null; then
            echo "sed -i $_f (contrib, non-free)"
            sed -i $_f -e '/^deb/{/ contrib/!s/ main/ main contrib/}' -e '/^deb/{/ non-free\( \|$\)/!s/ main/ main non-free/}'
            apt update -y
        fi
    fi
}

_nvidia_gpu() { # NVIDIA の GPU があるか（PCI のベンダー 0x10de）
    cat /sys/bus/pci/devices/*/vendor 2>/dev/null | grep -qx 0x10de
}

_nvidia_off() { # NVIDIA_LIST が空（Debian）: 前に入れた純正ドライバ（nvidia-*・dkms）と nouveau を止める設定を外す（2026-11-27）
    local _p

    if [ "$NVIDIA_LIST" ] || [ "$ON_UBUNTU" ]; then
        return
    fi
    if [ -f /etc/modprobe.d/U-nouveau.conf ]; then
        echo "rm -f /etc/modprobe.d/U-nouveau.conf"
        rm -f /etc/modprobe.d/U-nouveau.conf
    fi
    if ! grep -qE '^((lib)?nvidia-|dkms[[:space:]])' /opt/BASE.u 2>/dev/null; then
        return
    fi
    # BASE.u から除いて戻し（外れる）、依存で入った gcc 等も autoremove で外してから、その状態を BASE.u に
    chmod 644 /opt/BASE.u
    cp -p /opt/BASE.u /opt/BASE.u.bak
    grep -vE '^((lib)?nvidia-|dkms[[:space:]])' /opt/BASE.u.bak > /opt/BASE.u
    _output_u BASE.u -p $LINENO
    apt-get autoremove --purge -y
    rm -f /opt/BASE.u
    _output_u BASE.u $LINENO
    chmod 444 /opt/BASE.u
}

_nvidia_base() { # NVIDIA_LIST（純正ドライバのカーネル側）を BASE に。BASE.u を作った後でも足す
    local _p _missing="" _keep

    if [ ! "$NVIDIA_LIST" ] || ! _nvidia_gpu; then
        return
    fi
    # apt に無ければ nouveau のまま先へ（2026-12-29、直接のユーザー報告: Debian 14（testing）で「E: パッケージ
    # nvidia-open-kernel-dkms が見つかりません」。testing では nvidia の物がよく一時的に外れる）
    if [ ! "`_is_inst ${NVIDIA_LIST%% *}`" ] && ! LANG=C apt-cache policy ${NVIDIA_LIST%% *} 2>/dev/null | grep -q '^ *Candidate: [^(]'; then
        echo "-u: ${NVIDIA_LIST%% *}: not in apt (nouveau). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
        NVIDIA_NA=y
        return
    fi
    for _p in $NVIDIA_LIST
    do
        grep -q "^$_p[[:space:]]" /opt/BASE.u 2>/dev/null || _missing="$_missing $_p"
    done
    if [ ! "$_missing" ]; then
        for _p in $NVIDIA_LIST
        do
            _is_inst $_p + # BASE.u にあるのに外れていたら
        done
        return
    fi
    # BASE.u へ戻してから入れ、nouveau 用の firmware を外し、その状態を BASE.u に（依存の dkms・gcc 等も BASE.u に載り、
    # TEMPLATE を作る前の「BASE.u -p」で外れない）。前の BASE.u は BASE.u.bak に。前の版の nvidia-*・libnvidia-* は
    # BASE.u から除いてから戻す（外れる）
    chmod 644 /opt/BASE.u
    cp -p /opt/BASE.u /opt/BASE.u.bak
    grep -vE '^(lib)?nvidia-' /opt/BASE.u.bak > /opt/BASE.u
    _output_u BASE.u -p $LINENO
    echo "apt-get install -y --no-install-recommends $NVIDIA_LIST"
    if ! apt-get install -y --no-install-recommends $NVIDIA_LIST && ! _nvidia_configure; then
        echo "-u: $NVIDIA_LIST: not installed (nouveau). : $LINENO" >> /tmp/log.$TMP_LABEL
        NVIDIA_NA=y # rescue の img だけでも nouveau で作る（2026-12-29、RTX3050 の Debian 13 で 4GB-rescue.img が出来なかった）
        return
    fi
    if [ "$NVIDIA_NOUVEAU_FW" ] && [ "`_is_inst $NVIDIA_NOUVEAU_FW`" ]; then
        echo "apt-get purge -y $NVIDIA_NOUVEAU_FW"
        apt-get purge -y $NVIDIA_NOUVEAU_FW
        _keep=`apt-get -s autoremove 2>/dev/null | awk '$1 == "Remv" {print $2}'` # linux-firmware 等のメタが一緒に外れても残す
        if [ "$_keep" ]; then
            echo "apt-mark manual" $_keep
            apt-mark manual $_keep > /dev/null
        fi
    fi
    rm -f /opt/BASE.u
    _output_u BASE.u $LINENO
    chmod 444 /opt/BASE.u
}

_nvidia_none_kernel() { # Debian: 配布のカーネル（NONE-KERNEL）の nvidia のモジュールを外す（2026-12-01）
    # ZFS のために linux-headers-amd64 を入れたので、dkms が配布のカーネルにも nvidia を組み立てるようになった。SSD には描画の
    # 側（nvidia-driver）も nouveau を止める設定も無く、nvidia が先に GPU を取って、NONE-KERNEL が低い解像度の黒い画面（X 無し）
    # になった（直接のユーザー報告）。作ったカーネル（+?gb）のものは残す
    local _k

    if [ "$ON_UBUNTU" ] || [ ! "$NVIDIA_LIST" ]; then
        return
    fi
    for _k in `ls /lib/modules | grep -v '+[0-9]*gb$'`
    do
        if [ "`ls /lib/modules/$_k/updates/dkms/nvidia* 2>/dev/null`" ]; then
            echo "rm -f /lib/modules/$_k/updates/dkms/nvidia*; depmod $_k; update-initramfs -u -k $_k (NONE-KERNEL: nouveau)"
            rm -f /lib/modules/$_k/updates/dkms/nvidia*
            depmod $_k
            update-initramfs -u -k $_k
        fi
    done
}

_usb_interfaces() { # -m: USB の root（NONE-KERNEL）の ifupdown を、どの機械でも en* の有線 LAN を DHCP にする（2026-12-02）
    # 直接のユーザー報告: rescue-USB の NONE-KERNEL を別の機械で起動したら、eno1 にアドレスが無かった（SSD の interfaces は
    # Z390UD の有線 LAN の名前だけ。RAM の土台は rc.local の -r が直すが、NONE-KERNEL には無い）。ifupdown の名前の型
    # （interfaces(5) の PATTERN MATCHING INTERFACES）で。NetworkManager に任せている（#allow-hotplug）時はそのまま
    if [ "$ON_UBUNTU" ] || [ ! -f $1 ] || ! grep -qE '^(allow-hotplug|auto)[[:space:]]+[^l[:space:]]' $1; then
        return
    fi
    echo "$1: allow-hotplug /en*=en, iface en inet dhcp"
    awk '($1 == "allow-hotplug" || $1 == "auto") && $2 != "lo" {next} $1 == "iface" && $2 != "lo" {skip = 1; next}
         /^[^[:space:]]/ {skip = 0} skip {next} {print}' $1 > /tmp/interfaces.$TMP_LABEL
    printf '%s\n' "" "# U.sh -m: どの機械でも、名前が en で始まる有線 LAN を DHCP で" "allow-hotplug /en*=en" "iface en inet dhcp" >> /tmp/interfaces.$TMP_LABEL
    cat /tmp/interfaces.$TMP_LABEL > $1
    rm -f /tmp/interfaces.$TMP_LABEL
}

_zfs_wanted() { # ZFS を使うか（STRAGE が ZFS、または ZFS の区画がある）
    [ "$STRAGE" = "/mnt/zfs" ] || [ "`blkid -o device -t TYPE=zfs_member 2>/dev/null`" ]
}

_zfs_base() { # ZFS_LIST を BASE に（2026-11-28）。BASE.u を作った後でも足す（BASE.u へ戻してから入れ、その状態を BASE.u に）
    local _p _missing=""

    if [ ! "$ZFS_LIST" ] || ! _zfs_wanted; then
        return
    fi
    for _p in $ZFS_LIST
    do
        case $_p in
        linux-headers*) # _output_u は linux-headers を記録しないので、BASE.u に無くても足りない物にしない（2026-12-01。前は
            ;;          # Debian で -u のたびに「BASE.u -p」でデスクトップまで外していた。入っていなければ下の _is_inst が入れる）
        *)
            grep -q "^$_p[[:space:]]" /opt/BASE.u 2>/dev/null || _missing="$_missing $_p" ;;
        esac
    done
    if [ ! "$_missing" ]; then
        for _p in $ZFS_LIST
        do
            _is_inst $_p + # BASE.u にあるのに外れていたら
        done
        return
    fi
    chmod 644 /opt/BASE.u
    cp -p /opt/BASE.u /opt/BASE.u.bak
    _output_u BASE.u -p $LINENO
    echo "apt-get install -y --no-install-recommends $ZFS_LIST"
    # zfs-dkms のライセンスの確認画面で止まらないように。headers を入れると dkms が nvidia も組み立てるので、その失敗は
    # _nvidia_configure で直してやり直す（2026-12-29）
    if DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $ZFS_LIST || ( [ "`_is_inst dkms`" ] && [ "`ls -d /usr/src/nvidia-* 2>/dev/null`" ] && _nvidia_configure ); then
        rm -f /opt/BASE.u
        _output_u BASE.u $LINENO
    else
        echo "-u: $ZFS_LIST: not installed. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    chmod 444 /opt/BASE.u
}

_zfs_module() { # $1（作ったカーネル）向けに dkms で ZFS のモジュールを組み立てる（2026-11-28。RAM-*-base.gz へ /lib/modules ごと写る）
    local _v

    if [ ! "`_is_inst zfs-dkms`" ] || [ "`ls /lib/modules/$1/updates/dkms/zfs.ko* 2>/dev/null`" ]; then
        return
    fi
    if mountpoint -q /usr/src; then # _nvidia_module と同じ（Linux のソースの tmpfs が dkms の元を隠す）
        cd /opt
        echo "umount /usr/src"
        _fs $LINENO umount /usr/src
    fi
    if [ ! -e /lib/modules/$1/build ] && [ "`ls /opt/linux-headers-${1}_*.deb 2>/dev/null`" ]; then
        echo "dpkg -i /opt/linux-headers-${1}_*.deb"
        dpkg -i /opt/linux-headers-${1}_*.deb > /dev/null
    fi
    _v=`ls -d /usr/src/zfs-* 2>/dev/null | sed -e 's|^/usr/src/zfs-||' | sort -V | tail -n1`
    echo "dkms install -m zfs -v $_v -k $1"
    dkms install -m zfs -v $_v -k $1
    if [ ! "`ls /lib/modules/$1/updates/dkms/zfs.ko* 2>/dev/null`" ]; then
        echo "-u: /lib/modules/$1/updates/dkms/zfs.ko: not built (dkms). : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
}

_nvidia_configure() { # 入れた時の dkms の組み立てが失敗した: nv-pci.c を作ったカーネルに合わせてから、設定をやり直す（2026-11-27）
    # 入れ直した nvidia-*（/usr/src/nvidia-*）は直す前の版で、入れる時（postinst）の dkms の組み立てが 6.12.118 では通らない
    # （2026-11-27 の失敗そのものは gcc が無かったため。NVIDIA_LIST に gcc 等を足した）
    # 2026-12-29: 配布のカーネルにも（Debian 13 の 6.12.122+deb13-amd64 で同じ「4つ目」が入り、ZFS_LIST の linux-headers を
    # 入れた時の dkms の nvidia の組み立てが失敗した。直接のユーザー報告）
    local _k

    for _k in `ls /lib/modules`
    do
        _nvidia_pci_resize $_k
    done
    echo "dpkg --configure -a"
    if dpkg --configure -a; then
        return 0
    fi
    _nvidia_make_log $LINENO
    return 1
}

_nvidia_make_log() { # dkms の組み立てが失敗した時の make.log を /opt/dkms-make.log に残す（次の組み立てで上書きされるので）
    local _f

    for _f in /var/lib/dkms/nvidia*/*/build/make.log
    do
        if [ -f $_f ]; then
            cp $_f /opt/dkms-make.log
            echo "-u: $_f -> /opt/dkms-make.log : $1" >> /tmp/log.$TMP_LABEL
        fi
    done
}

_nvidia_pci_resize() { # $1（作ったカーネル）の pci_resize_resource が引数4つなら、nvidia の nv-pci.c（3つで呼ぶ）を合わせる（2026-11-26）
    # Debian 13 の linux-source 6.12.118 では4つ目（除く BAR）が増えていて（stable へ戻された変更）、trixie の 550.163.01 の
    # nv-pci.c が「too few arguments to function 'pci_resize_resource'」で組み立てられなかった。0 は「除く BAR 無し」（前と同じ動き）。
    # dkms は組み立てのたびに /usr/src/nvidia-* から写すので、そこを直す（版が上がって呼び方が変われば sed は何もしない）
    # 配布のカーネルの headers は2つに分かれていて、pci.h は linux-headers-*-common の方（/lib/modules/$1/source がそこを指す。
    # 2026-12-29、6.12.122+deb13-amd64 で linux-headers-$1 の方だけを見て、直さなかった）。宣言の「,」の数で引数を数える
    local _f _h _decl=""

    for _h in /lib/modules/$1/source/include/linux/pci.h /lib/modules/$1/build/include/linux/pci.h /usr/src/linux-headers-$1/include/linux/pci.h
    do
        if [ -f $_h ]; then
            # 「int __must_check pci_resize_resource(」（6.12.122）。1行で終わる宣言もあるので、「;」の行で終える（sed の範囲は次の行から探す）
            _decl=`awk '/^int .*pci_resize_resource\(struct pci_dev/ {f = 1} f {print} f && /;/ {exit}' $_h | tr -d '\n'`
            break
        fi
    done
    if [ "`echo "$_decl" | tr -cd ,`" != ",,," ]; then # 4つでなければ（見つからない時も）何もしない
        return
    fi
    for _f in /usr/src/nvidia-*/nvidia/nv-pci.c
    do
        if grep -q 'pci_resize_resource(pci_dev, NV_GPU_BAR1, requested_size);' $_f 2>/dev/null; then
            echo "sed -i $_f (pci_resize_resource: 4 args)"
            sed -i $_f -e 's/pci_resize_resource(pci_dev, NV_GPU_BAR1, requested_size);/pci_resize_resource(pci_dev, NV_GPU_BAR1, requested_size, 0);/'
        fi
    done
}

_nvidia_module() { # $1（作ったカーネル）向けに dkms で純正ドライバのモジュールを組み立てる（RAM-*-base.gz へ /lib/modules ごと写る）
    if [ ! "$NVIDIA_LIST" ] || [ "$NVIDIA_NA" ] || [ ! "`_is_inst dkms`" ]; then
        return
    fi
    # Debian の ${RESCUE_GB}GB（rescue）のカーネルは nouveau のまま（2026-11-27、直接のユーザー判断。他は空きに余裕がある）。
    # rescue には描画の側（nvidia-driver、約360MB）が入らず、nvidia では X が modesetting（glamor を Mesa で加速できない）に
    # なって、ログインもプログラムの起動も遅く、音も途切れた。nouveau なら Mesa で描ける。dkms がカーネルを入れた時に
    # 組み立てた分と、土台の nouveau を止める設定・GSP の firmware も外す（4GB の RAMDISK は空きが少ない）
    if [ ! "$ON_UBUNTU" ] && [ "$1" != "${1%+${RESCUE_GB}gb}" ] && [ ! "$RESCUE_NVIDIA" ]; then
        if [ "`ls /lib/modules/$1/updates/dkms/nvidia* 2>/dev/null`" ]; then # nvidia だけ（ZFS は残す、2026-11-28）
            echo "rm -f /lib/modules/$1/updates/dkms/nvidia*; depmod $1 (${RESCUE_GB}GB: nouveau)"
            rm -f /lib/modules/$1/updates/dkms/nvidia*
            depmod $1
        fi
        rm -f /tmp/loop1.$TMP_LABEL/etc/modprobe.d/U-nouveau.conf /tmp/loop1.$TMP_LABEL/usr/lib/firmware/nvidia/*/gsp_*
        return
    fi
    # カーネルを作った時の /usr/src の tmpfs（Linux のソース）を外す（2026-11-26）。付けたままだと、SSD の /usr/src の
    # dkms の元（nvidia-*）が隠れて組み立てられず（dkms status は「added」のまま）、headers も tmpfs へ入って再起動で消えた
    if mountpoint -q /usr/src; then
        cd /opt
        echo "umount /usr/src"
        _fs $LINENO umount /usr/src
    fi
    # -e は指す先を見る（tmpfs へ入って消えた headers の build -> /usr/src/linux-headers-* も入れ直す）
    if [ ! -e /lib/modules/$1/build ] && [ "`ls /opt/linux-headers-${1}_*.deb 2>/dev/null`" ]; then
        echo "dpkg -i /opt/linux-headers-${1}_*.deb"
        dpkg -i /opt/linux-headers-${1}_*.deb > /dev/null
    fi
    _nvidia_pci_resize $1
    echo "dkms autoinstall -k $1"
    dkms autoinstall -k $1
    # Ubuntu は nvidia.ko.zst、Debian は nvidia-current-open.ko.xz（名前を変えて入れる）
    if [ ! "`ls /lib/modules/$1/updates/dkms/nvidia.ko* /lib/modules/$1/updates/dkms/nvidia-current*.ko* 2>/dev/null`" ]; then
        echo "-u: /lib/modules/$1/updates/dkms/nvidia.ko: not built (dkms). : $LINENO" >> /tmp/log.$TMP_LABEL
        _nvidia_make_log $LINENO
        return
    fi
    # Debian: nouveau を止める（2026-11-26）。止める設定（nvidia-blacklists-nouveau.conf）は nvidia-driver が入れる
    # 「nvidia」の alternatives にしか無く、-d の前の RAMDISK（*-base）では nouveau が先に GPU を取って
    # 「NVRM: GPU 0000:01:00.0 is already bound to nouveau.」になった。マウント中の RAMDISK の土台へ。
    # nvidia-drm の modeset=1 fbdev=1: 無いと、nouveau の代わりにコンソールの画面を受け持つものが無く、*-base が大きな文字になった。
    # Debian はモジュールの名前を変えて入れる（modprobe・options はファイルの名前の nvidia-current-open-drm、lsmod は nvidia_drm）
    if [ ! "$ON_UBUNTU" ]; then
        printf '%s\n' "# U.sh: NVIDIA の純正ドライバを使う（nouveau が先に GPU を取ると読み込めない）" "blacklist nouveau" "options nouveau modeset=0" "options nvidia-current-open-drm modeset=1 fbdev=1" > /tmp/nouveau.$TMP_LABEL
        # SSD（NONE-KERNEL）には置かない（2026-11-28）。NONE-KERNEL のカーネル（配布のもの）には nvidia を組み立てないので、
        # 置くと nouveau も止まって低解像度になった。前に置いた分は消し、initramfs（中に modprobe.d が入る）も作り直す
        if [ -f /etc/modprobe.d/U-nouveau.conf ]; then
            echo "rm -f /etc/modprobe.d/U-nouveau.conf; update-initramfs -u -k `uname -r`"
            rm -f /etc/modprobe.d/U-nouveau.conf
            update-initramfs -u -k `uname -r`
        fi
        if [ -d /tmp/loop1.$TMP_LABEL/etc/modprobe.d ]; then
            cp /tmp/nouveau.$TMP_LABEL /tmp/loop1.$TMP_LABEL/etc/modprobe.d/U-nouveau.conf
        fi
        rm -f /tmp/nouveau.$TMP_LABEL
    fi
}

_deb_installed() { # /opt の .deb（名前_版_arch.deb）と同じ版が入っているか
    local _p=`echo $1 | cut -d_ -f1` _v=`echo $1 | cut -d_ -f2`

    dpkg-query -W -f='${Status} ${Version}\n' $_p 2>/dev/null | grep -q " ok installed $_v\$"
}

_no_swap_file() { # /etc/fstab のスワップファイル（Ubuntu のインストーラが作る /swap.img 等）を止めて消す。
    # -m は DEBIAN区画を USB へ写すので、何GBもの使わないファイルが乗る（USB のスワップは遅くて使えず、RAMDISK でも使わない）。
    # スワップの区画（/dev/〜・UUID=〜）はそのまま
    local _f

    for _f in `awk '$1 ~ /^\// && $1 !~ /^\/dev\// && $3 == "swap" {print $1}' /etc/fstab`
    do
        echo "swapoff $_f; rm -f $_f (/etc/fstab)"
        swapoff $_f 2>/dev/null
        awk -v f="$_f" '!($1 == f && $3 == "swap")' /etc/fstab > /tmp/fstab.$TMP_LABEL
        cat /tmp/fstab.$TMP_LABEL > /etc/fstab
        rm -f $_f
    done
}

_update_strage() { # -u: STRAGE を決めてマウントし、空きを確かめる（2026-12-03、直接のユーザー依頼）。TEMPLATE（項目1484 から
    # STRAGE）・カーネルのビルド用イメージ・IMG0.img・${RESCUE_GB}GB-rescue.img を作る場所なので、-u には要る。まだ決めて
    # いなければ、その場で -a（add_strage）。足りなければ 1
    local _need_kb _free_kb

    if [ ! "$mnt_strage" ] || [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
        echo "$1: STRAGE is not set -> -a"
        add_strage -a
        if [ ! "$mnt_strage" ] || [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
            echo "$1: STRAGE needed ('. U -a'). : $LINENO" >> /tmp/log.$TMP_LABEL
            return 1
        fi
    fi
    _fs $LINENO mount $mnt_strage
    if ! mountpoint -q $mnt_strage; then # 前に、マウントしていない /mnt/zfs へ書いて / が埋まった
        echo "$1: $mnt_strage: not mounted. : $LINENO" >> /tmp/log.$TMP_LABEL
        return 1
    fi
    mkdir -p $strage_opt
    # 一度に一番多く置くのは ${RESCUE_GB}GB-rescue.img を作る間（中身は ${RESCUE_GB}GB 近くまで）。ビルド用イメージ（BUILD_IMG_GB）・
    # TEMPLATE（約1GB）がまだ無ければ、その分も
    _need_kb=$((RESCUE_GB*1000*1000))
    if [ ! -f $strage_opt/$BUILD.img ]; then
        _need_kb=$((_need_kb + BUILD_IMG_GB*1000*1000))
    fi
    if [ ! -f $template_opt/$TEMPLATE_BASE.gz ]; then
        _need_kb=$((_need_kb + 1000*1000))
    fi
    _free_kb=`df -k $strage_opt | sed -n 2p | awk '{print $4}'`
    echo "STRAGE($strage_opt): ${_free_kb}KB free (need ${_need_kb}KB)"
    if [ "$_free_kb" -lt "$_need_kb" ]; then
        echo "$1: STRAGE($strage_opt): ${_free_kb}KB free < ${_need_kb}KB. : $LINENO" >> /tmp/log.$TMP_LABEL
        return 1
    fi
}

update_base() { # -u)
    local _new_gb _new_kernel _rescue_kernel _rescue_entry _k _c

    if [ ! "$ON_NONE" ]; then
        echo "$1: Not on a NONE-KERNEL. : $LINENO" >> /tmp/log.$TMP_LABEL
        return
    fi
    # -u は Python 版で（docs/CHANGES.md 項目1600: カーネルを組み立てず、配布のカーネルの brd を起動オプション u_gb= の大きさで
    # 読み込む）。まだ無ければ入れる。入れられなかった時だけ、下の前の方法（カーネルを組み立てる、STRAGE が要る）
    if [ ! -f /usr/local/lib/usilic-py/ush.py ] || [ ! "`_is_inst python3`" ]; then
        _get_usilic_repo
        _install_usilic_py
    fi
    if [ -f /usr/local/lib/usilic-py/ush.py ] && command -v python3 > /dev/null 2>&1; then
        python3 /usr/local/lib/usilic-py/ush.py "$@"
        return
    fi
    if ! _update_strage $1; then
        return
    fi
    export DEBIAN_FRONTEND=noninteractive
    _lap_start $1
    _no_swap_file
    _purge_old_kernels $1 # zfs-dkms 等が古いカーネルの分もビルドしないよう、先に（2026-12-11）
    cd /opt
    if [ ! -f /opt/BASE.u ]; then
        _output_u DEBIAN.u -p $LINENO
        _purge_ubuntu
        _purge_ubuntu_tools
        apt-get install -y $BASE_LIST #_９)　必要不可欠なパッケージ追加
        _output_u BASE.u $LINENO #_10)　BASE.u保存
        chmod 444 /opt/BASE.u
    fi
    U_BASE_PURGED=""
    U_BASE_MORE_LATER=""
    NVIDIA_NA="" # _nvidia_base: nvidia が apt に無い・入らなかった（nouveau のまま）
    _nvidia_off
    _nvidia_base
    _zfs_base
    _nvidia_none_kernel
    # Python 版の usilic（RESCUE）と python3 を、RAM-*-base.gz を作る前に（取れなくても止めない）
    _get_usilic_repo
    _install_usilic_py
    apt-get autoremove -y
    _output_u current.u $LINENO
    head -n5 /etc/grub.d/40_custom > /tmp/40_custom.$TMP_LABEL
    if [ "$GRUB_CUSTOM" ]; then
        echo "$GRUB_CUSTOM" >> /tmp/40_custom.$TMP_LABEL
    fi
    cat /tmp/40_custom.$TMP_LABEL > /etc/grub.d/40_custom
    chmod 755 /etc/grub.d/40_custom
    cd /opt
    # journald: SSD（NONE-KERNEL）は既定（/var/log/journal、前の起動の記録が残る）のまま。RAMDISK は土台の中の
    # journald.conf.d/U-ram.conf でメモリ（volatile）に。前に SSD の journald.conf を volatile にしていたら戻す
    if [ "`grep '^Storage=volatile' /etc/systemd/journald.conf 2>/dev/null`" ]; then
        echo "sed -i /etc/systemd/journald.conf -e s/^Storage=volatile/#Storage=auto/"
        sed -i /etc/systemd/journald.conf -e 's/^Storage=volatile/#Storage=auto/'
    fi
    if [ ! -f /opt/grub.ORG ]; then
        echo "cp /etc/default/grub /opt/grub.ORG"
        cp /etc/default/grub /opt/grub.ORG
    fi
    # 起動する項目は名前で選ぶ（GRUB_DEFAULT=saved、-n と -m は grubenv の saved_entry を書き換える）
    if [ ! "`grep '^GRUB_DEFAULT=saved' /etc/default/grub`" ]; then
        sed -i /etc/default/grub \
            -e "s/^GRUB_DEFAULT=.*/GRUB_DEFAULT=saved\nGRUB_SAVEDEFAULT=true/" \
            -e s/GRUB_DISABLE_OS_PROBER=false/GRUB_DISABLE_OS_PROBER=true/ \
            -e s/#GRUB_DISABLE_OS_PROBER=/GRUB_DISABLE_OS_PROBER=/ \
            -e s/#GRUB_TERMINAL=console/GRUB_TERMINAL=console/
        sed -i /etc/grub.d/30_uefi-firmware -e 's/OS_INDICATIONS=/#OS_INDICATIONS=/' 2>/dev/null
    fi
    # Ubuntu: どの有線でも DHCP で（$NETPLAN_ETHER）。インストーラの netplan は、インストールの時に有った有線の名前だけなので、
    # 後から挿した USB の有線 LAN 等が上がらない。前は -r の RAMDISK と _net_restart でしか置いていなかった
    # 2026-12-07、直接のユーザー報告「=IMG_2168.jpg」(H67MのSSDのUbuntu: /etc/netplanはインストーラの00-installer-config.yaml(enp4s0・enp5s0)だけで、USBの有線LAN enx8cae4cfddadd は networkd が unmanaged、DOWN のまま)
    if [ "$ON_UBUNTU" ] && [ ! -f $NETPLAN_ETHER ] && [ -d /etc/netplan ]; then
        _netplan_ether
        if [ -f $NETPLAN_ETHER ]; then
            echo "netplan apply"
            netplan apply 2>> /tmp/error.$TMP_LABEL
        fi
    fi
    # Ubuntu は os-prober を使う（MBR・UEFI の GRUB は Ubuntu のもので、同じ SSD の Debian をメニューに出す）
    # 2026-12-07、直接のユーザー依頼:「ubuntuの/etc/default/grubでは`GRUB_DISABLE_OS_PROBER=true`なのでfalseでよろしく。」
    if [ "$ON_UBUNTU" ] && [ ! "`grep '^GRUB_DISABLE_OS_PROBER=false' /etc/default/grub`" ]; then
        echo "/etc/default/grub: GRUB_DISABLE_OS_PROBER=false"
        sed -i /etc/default/grub -e '/^#*GRUB_DISABLE_OS_PROBER=/d'
        echo 'GRUB_DISABLE_OS_PROBER=false' >> /etc/default/grub
    fi
    _fs $LINENO umount /usr/src
    _fs $LINENO mount $mnt_strage
    if [ ! "`grep -F NONE-KERNEL /etc/grub.d/40_custom`" ]; then
        cat <<EOF >> /etc/grub.d/40_custom
menuentry 'NONE-KERNEL' {
	insmod part_gpt
	insmod part_msdos
	insmod ext2
	search --no-floppy --fs-uuid --set=root $DEBIAN_ROOT_UUID
	echo	'Loading base:vmlinuz-$UNAME_R from $DEBIAN_ROOT_UUID ...'
	linux	/boot/vmlinuz-$UNAME_R root=UUID=$DEBIAN_ROOT_UUID ro
	echo	'Loading initial ramdisk ...'
	initrd	/boot/initrd.img-$UNAME_R
	savedefault
}
EOF
    fi
    if [ "$ON_UBUNTU" ]; then # TORAM（dracut の時だけ。update-grub もする）
        _toram_setup $1
    fi
    if [ -L /usr/src/build ] && cd /usr/src; then
        rm -f build CONFIG_NONE
        rm -rf linux-source-$KERNEL_VERSION linux-config-$KERNEL_VERSION
    fi
    cd /opt
    # TEMPLATE は STRAGE（$template_opt）に置く（2026-12-02、直接のユーザー判断。土台を作る時に読むだけ。Ubuntu の 14G の区画で
    # 615MB 空ける）。前に /opt に作ったものは移す
    if [ "$template_opt" != /opt ] && [ -f /opt/$TEMPLATE_BASE.gz ]; then
        echo "mv /opt/$TEMPLATE_BASE.gz $template_opt"
        mkdir -p $template_opt
        mv /opt/$TEMPLATE_BASE.gz $template_opt/$TEMPLATE_BASE.gz
    fi
    if [ -f $template_opt/$TEMPLATE_BASE.gz ] && ! xz -l $template_opt/$TEMPLATE_BASE.gz > /dev/null 2>&1; then # 前に gzip で作ったもの（2026-12-02）
        _is_inst xz-utils +
        echo "zcat $template_opt/$TEMPLATE_BASE.gz | xz -T0 -c > $template_opt/$TEMPLATE_BASE.xz.tmp (gzip -> xz)"
        if zcat $template_opt/$TEMPLATE_BASE.gz | xz -T0 -c > $template_opt/$TEMPLATE_BASE.xz.tmp; then
            mv $template_opt/$TEMPLATE_BASE.xz.tmp $template_opt/$TEMPLATE_BASE.gz
        else
            rm -f $template_opt/$TEMPLATE_BASE.xz.tmp
        fi
    fi
    if [ ! -f $template_opt/$TEMPLATE_BASE.gz ]; then # RAMDISKの土台（BASEの状態のルート、カーネルのモジュールは除く）
        _purge_ubuntu_tools # 前に作った BASE.u にあっても（2026-12-03）
        _output_u BASE.u -p $LINENO
        free
        _fs $LINENO umount /tmp/shm0.$TMP_LABEL
        echo "mount -t tmpfs -o size=${TEMPLATE_KB}K /dev/shm /tmp/shm0.$TMP_LABEL"
        _fs $LINENO mount -t tmpfs -o size=${TEMPLATE_KB}K /dev/shm /tmp/shm0.$TMP_LABEL
        echo "truncate -s $((TEMPLATE_KB*1000)) /tmp/shm0.$TMP_LABEL/IMG1.img"
        truncate -s $((TEMPLATE_KB*1000)) /tmp/shm0.$TMP_LABEL/IMG1.img
        mkfs.ext4 -q /tmp/shm0.$TMP_LABEL/IMG1.img
        _fs $LINENO umount /tmp/loop1.$TMP_LABEL
        echo "mount -o loop /tmp/shm0.$TMP_LABEL/IMG1.img /tmp/loop1.$TMP_LABEL"
        _fs $LINENO mount -o loop /tmp/shm0.$TMP_LABEL/IMG1.img /tmp/loop1.$TMP_LABEL
        apt-get clean
        cd /
        # カーネルのモジュールとヘッダは tar で外す（/tmp へ mv すると、tmpfs なので途中で止まった時に SSD から消える）
        # ホームの git（-u が clone した usilic）・.local（前の rescue で作った usilic）・.cache は RAM の土台に要らない（167MB あった）
        # usr/src/nvidia-*・zfs-*: dkms が組み立てる元（約30MB）。組み立ては SSD でするので、RAMDISK には要らない
        echo "tar cf - --exclude='usr/lib/modules/*' --exclude='usr/src/linux-headers*' --exclude='usr/src/nvidia-*' --exclude='usr/src/zfs-*' --exclude='home/*/git' --exclude='home/*/.local' --exclude='home/*/.cache' $TEMPLATE_EXCLUDE [e-h]* root srv usr var | tar xfp - -C /tmp/loop1.$TMP_LABEL"
        tar cf - --exclude='usr/lib/modules/*' --exclude='usr/src/linux-headers*' --exclude='usr/src/nvidia-*' --exclude='usr/src/zfs-*' --exclude='home/*/git' --exclude='home/*/.local' --exclude='home/*/.cache' $TEMPLATE_EXCLUDE [e-h]* root srv usr var | tar xfp - -C /tmp/loop1.$TMP_LABEL 2>/tmp/error.$TMP_LABEL
        if [ -s /tmp/error.$TMP_LABEL ]; then
            echo "$1: `cat /tmp/error.$TMP_LABEL` : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            cd /opt
            _fs $LINENO umount /tmp/loop1.$TMP_LABEL
            _fs $LINENO umount /tmp/shm0.$TMP_LABEL
            return
        fi
        rm -rf /tmp/loop1.$TMP_LABEL/var/log/journal
        _tmp_debian
        cd /tmp/$DEBIAN.$TMP_LABEL
        echo "tar cf - * | tar xfp - -C /tmp/loop1.$TMP_LABEL"
        tar cf - * | tar xfp - -C /tmp/loop1.$TMP_LABEL
        cd /opt
        #_34)　rc.local（RAMDISK稼働用）。起動オプション u_root= のUUIDを $MNT_DEBIAN の区画としてfstabへ書く（SSDでもUSBでも同じ土台で起動できる）
        echo "create /tmp/loop1.$TMP_LABEL/etc/rc.local"
        cat <<'EOF' > /tmp/loop1.$TMP_LABEL/etc/rc.local
#!/bin/sh
MNT=@MNT_DEBIAN@
_u=`sed -n 's/.*u_root=\([^ ]*\).*/\1/p' /proc/cmdline`
if [ "$_u" ]; then
    sed -i -e "s@^[^#[:space:]]*\([[:space:]][[:space:]]*$MNT[[:space:]]\)@UUID=$_u\1@" /etc/fstab
    systemctl daemon-reload
fi
for _i in `seq 1 10`
do
    if mountpoint -q $MNT; then
        break
    fi
    mount $MNT 2>/dev/null
    sleep 1
done
cp $MNT/opt/U.sh $MNT/opt/U.opt /opt
# Python版(ush.py)もDEBIAN区画の新しいものに(土台の中のものは、-uの時のもの)
if [ -f $MNT/usr/local/lib/usilic-py/ush.py ]; then
    rm -rf /usr/local/lib/usilic-py
    cp -a $MNT/usr/local/lib/usilic-py /usr/local/lib/
fi
for _i in `seq 1 10`
do
    if ! mountpoint -q $MNT; then
        break
    fi
    umount $MNT 2>/dev/null
    sleep 1
done
# Python版があればそれで(U.optのUSH=shならU.sh(旧シェル版)で)
_ush=`grep ^USH= /opt/U.opt | awk -FUSH= '{print $2}'`
if [ "$_ush" != "sh" ] && [ -f /usr/local/lib/usilic-py/ush.py ] && command -v python3 > /dev/null 2>&1; then
    python3 /usr/local/lib/usilic-py/ush.py -r
else
    _sh=`grep ^SH= /opt/U.opt | awk -FSH= '{print $2}'`
    ${_sh:-bash} /opt/U.sh -r
fi
EOF
        sed -i /tmp/loop1.$TMP_LABEL/etc/rc.local -e "s|@MNT_DEBIAN@|$MNT_DEBIAN|"
        chmod 755 /tmp/loop1.$TMP_LABEL/etc/rc.local
        # RAMDISK のログはメモリ（/run の下、/run の 10% まで）に。/var は SHM_LIST で tmpfs なのでどちらもメモリだが、
        # apt 等が使う /var の tmpfs と取り合わない。drop-in なので、journald.conf の書き方が変わっても効く
        mkdir -p /tmp/loop1.$TMP_LABEL/etc/systemd/journald.conf.d
        printf '[Journal]\nStorage=volatile\n' > /tmp/loop1.$TMP_LABEL/etc/systemd/journald.conf.d/U-ram.conf
        # rc.local を動かすユニット（systemd の rc.local の互換（generator）より優先される）。Debian も 14（systemd 262）で互換が無くなった
        # Before=: イメージを展開し終わるまでログインさせない（systemd 258 で rc.local の互換が無くなり、getty が
        # rc-local.service を待たなくなった。展開の途中でログインすると、/home の付け替えの最中で / に出た）
        cat <<'EOF' > /tmp/loop1.$TMP_LABEL/etc/systemd/system/rc-local.service
[Unit]
Description=/etc/rc.local (U.sh -r)
ConditionFileIsExecutable=/etc/rc.local
After=network.target
Before=systemd-user-sessions.service getty.target

[Service]
Type=forking
ExecStart=/etc/rc.local
TimeoutSec=0
RemainAfterExit=yes
GuessMainPID=no

[Install]
WantedBy=multi-user.target
EOF
        mkdir -p /tmp/loop1.$TMP_LABEL/etc/systemd/system/multi-user.target.wants
        ln -sf ../rc-local.service /tmp/loop1.$TMP_LABEL/etc/systemd/system/multi-user.target.wants/rc-local.service
        _fs $LINENO umount /tmp/loop1.$TMP_LABEL
        # xz で（2026-12-02、直接のユーザー指摘「TEMPLATEがでかすぎる」。gzip では Ubuntu で 724MB。名前は .gz のまま）
        _is_inst xz-utils +
        echo "xz -T0 -c /tmp/shm0.$TMP_LABEL/IMG1.img > $template_opt/$TEMPLATE_BASE.gz"
        xz -T0 -c /tmp/shm0.$TMP_LABEL/IMG1.img > $template_opt/$TEMPLATE_BASE.gz
        _lap "$TEMPLATE_BASE.gz"
        _fs $LINENO umount /tmp/shm0.$TMP_LABEL
        df
    fi
    # RAMDISK（RESCUE_GB）用のカーネル
    _rescue_kernel=`ls -t /opt | grep linux-image | grep +${RESCUE_GB}gb | head -n1`
    if [ ! "$_rescue_kernel" ]; then #_17)　/optにRESCUE_GBカーネルパッケージが存在しない
        if [ "$mnt_strage" = "$MNT_DEBIAN" ]; then # $BUILD.img はSTRAGEにだけ置く
            echo "$1: To build linux-image-*+${RESCUE_GB}gb, Strage-area needed ('. U -a'). : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
        _compile $1 $RESCUE_GB /
        _rescue_kernel=`ls -t /opt | grep linux-image | grep +${RESCUE_GB}gb | head -n1`
        if [ ! "$_rescue_kernel" ]; then
            echo "$1: linux-image-*+${RESCUE_GB}gb: build failed. : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
    fi
    # EXTRA_GB のカーネル（無ければここでビルド。RAM-*+${EXTRA_GB}gb-base.gz は下の for で作る）
    if [ "$EXTRA_GB" ] && [ "$EXTRA_GB" != "$RESCUE_GB" ] && [ ! "`ls /opt | grep linux-image | grep +${EXTRA_GB}gb`" ]; then
        if [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
            echo "$1: To build linux-image-*+${EXTRA_GB}gb, Strage-area needed ('. U -a'). : $LINENO" >> /tmp/log.$TMP_LABEL
        else
            _compile $1 $EXTRA_GB /
            cd /opt
            if [ ! "`ls /opt | grep linux-image | grep +${EXTRA_GB}gb`" ]; then
                echo "$1: linux-image-*+${EXTRA_GB}gb: build failed. : $LINENO" >> /tmp/log.$TMP_LABEL
                return
            fi
        fi
    fi
    cd /opt
    # 入っているのが /opt の .deb と同じ版でなければ入れる（前は「+8gb のどれかが入っていれば入れない」だったので、
    # 作り直した（KERNEL_DISABLE 等）カーネルが入らず、RAM-*-base.gz は前のカーネルのモジュールのままだった）
    if ! _deb_installed $_rescue_kernel; then
        echo "dpkg -i /opt/$_rescue_kernel"
        dpkg -i /opt/$_rescue_kernel > /dev/null
    fi
    # /boot/initrd*+${RESCUE_GB}gb*（.deb を入れた時にできる）は消さない（2026-11-30、直接のユーザー依頼。前は「RAMDISK は
    # RAM-*-base.gz を initrd として使うので要らない」と消していたが、GRUB の既定の「Ubuntu」等は一番新しい +${RESCUE_GB}gb を
    # initrd 無しで起動し、外付けSSD（usb-storage・uas はモジュール）が見つからず「Unable to mount root fs on unknown-block(0,0)」）
    U_BASE_MORE_LATER=-
    _update_base $RESCUE_GB
    for _new_kernel in `ls /opt | grep linux-image | grep -E '[+][0-9]+gb_' | grep -v +${RESCUE_GB}gb`
    do
        _new_gb=`echo $_new_kernel | awk -F+ '{print $2}' | awk -F_ '{print $1}' | sed -e 's/gb//'`
        if [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
            echo "$1: To update 'RAM-*+${_new_gb}gb-base.gz', please setup strage-area. : $LINENO" >> /tmp/log.$TMP_LABEL
            continue
        fi
        if ! _deb_installed $_new_kernel; then
            echo "dpkg -i /opt/$_new_kernel"
            dpkg -i /opt/$_new_kernel > /dev/null
        fi
        _update_base $_new_gb
    done
    # この -u で「BASE.u -p」をした（_nvidia_base・_zfs_base・TEMPLATE を作る時等）なら、SSD の root からデスクトップ等が
    # 外れている。下の tools/setup-debian.sh は ${RESCUE_GB}GB-rescue.img が無い時だけなので、作り直して戻す（2026-12-01、
    # 直接のユーザー報告: img を残したまま -u したら、NONE-KERNEL が lightdm も xfce4 も無いまま残った）
    if [ "$U_BASE_PURGED" ] && [ -f /opt/${RESCUE_GB}GB-rescue.img ]; then
        echo "rm -f /opt/${RESCUE_GB}GB-rescue.img (BASE.u -p: rebuild)"
        rm -f /opt/${RESCUE_GB}GB-rescue.img
    fi
    # 止まらずに ${RESCUE_GB}GB-rescue と usilic まで作る（rescue-USB を作るのが本分。usilic を含める形を既定にする）
    if [ ! -f /opt/${RESCUE_GB}GB-rescue.img ]; then
        ls -l /opt/RAM-* /opt/linux-image-*
        df -h / $mnt_strage
    fi
    # 4GB-rescue: tools/setup-debian.sh と RESCUE_LIST で作った環境（ビルドにだけ要るものは外す）を 4GB-rescue.img に保存する。
    # DEBIAN区画（SSDのroot）はこの環境のまま残す
    if [ ! -f /opt/${RESCUE_GB}GB-rescue.img ]; then
        if [ "`_is_inst libelf-dev`" ]; then # カーネルのビルドに使ったもの（build-dep等）が残っていれば、BASEへ戻して外す
            _output_u BASE.u -p $LINENO
            apt-get autoremove --purge -y
        fi
        apt-get update -y
        apt-get upgrade -y
        if ! _setup_usilic; then
            echo "$1: tools/setup-debian.sh failed. : $LINENO" >> /tmp/log.$TMP_LABEL
            _lap "(stopped) tools/setup-debian.sh failed"
            return
        fi
        _lap "usilic (tools/setup-debian.sh)"
        echo "apt-get install -y $RESCUE_LIST"
        apt-get install -y $RESCUE_LIST
        if [ "$RESCUE_LIST_NOREC" ]; then
            echo "apt-get install -y --no-install-recommends $RESCUE_LIST_NOREC"
            apt-get install -y --no-install-recommends $RESCUE_LIST_NOREC
        fi
        if [ "$RESCUE_KERNEL_DEV" ] && [ "$BUILD_LIST" ]; then # カーネルを組み立てる環境も
            echo "apt-get $BUILD_LIST -y; apt-get install -y fakeroot libncurses-dev openssl"
            apt-get $BUILD_LIST -y
            apt-get install -y fakeroot libncurses-dev openssl
        fi
        if [ "$RESCUE_IMG_ONLY" ] && [ ! "$NVIDIA_NA" ]; then # イメージを作る間だけ入れる（下で外す）。nvidia が入らなかったら nouveau
            # 下で外すのは、ここで新しく入った物だけ（2026-12-01。前は autoremove で、前から入っていて誰も依存していない物が
            # あればそれも SSD の root から外れる）
            dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' | awk '$1 == "ii" {print $2}' | sort > /tmp/img_only0.$TMP_LABEL
            echo "apt-get install -y --no-install-recommends $RESCUE_IMG_ONLY"
            if ! env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $RESCUE_IMG_ONLY < /dev/null; then
                # 土台（RAM-*-base）は nouveau を止めて nvidia で描く形なので、描画の側が無いと X（lightdm）が出ない（2026-12-29）
                echo "-u: $RESCUE_IMG_ONLY: not installed (${RESCUE_GB}GB-rescue: no X?). : $LINENO" | tee -a /tmp/log.$TMP_LABEL
            fi
            dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' | awk '$1 == "ii" {print $2}' | sort > /tmp/img_only1.$TMP_LABEL
        fi
        if [ "$RESCUE_IMG_PURGE" ]; then # イメージを作る間だけ外す（下で戻す）
            echo "apt-get purge -y $RESCUE_IMG_PURGE"
            apt-get purge -y $RESCUE_IMG_PURGE
        fi
        _output_u ${RESCUE_GB}GB-rescue.u $LINENO # 何が入っているかの記録
        _save_host $1 rescue
        _lap "${RESCUE_GB}GB-rescue.img"
        if [ "$RESCUE_DEV_PURGE" ]; then # SSDのrootでは、またusilicをビルドできるように戻す
            echo "apt-get install -y $RESCUE_DEV_PURGE"
            apt-get install -y $RESCUE_DEV_PURGE
        fi
        if [ "$RESCUE_IMG_PURGE" ]; then
            echo "apt-get install -y $RESCUE_IMG_PURGE"
            apt-get install -y $RESCUE_IMG_PURGE
        fi
        if [ "$RESCUE_IMG_ONLY" ] && [ ! "$NVIDIA_NA" ]; then
            _x=`comm -13 /tmp/img_only0.$TMP_LABEL /tmp/img_only1.$TMP_LABEL | tr '\n' ' '`
            if [ "$_x" ]; then
                echo "apt-get purge -y $_x"
                env DEBIAN_FRONTEND=noninteractive apt-get purge -y $_x < /dev/null
            fi
            rm -f /tmp/img_only0.$TMP_LABEL /tmp/img_only1.$TMP_LABEL
        fi
        if [ ! -s $MNT_DEBIAN/opt/${RESCUE_GB}GB-rescue.img ]; then # _save_host は rescue をDEBIAN区画に置く（STRAGEではない）
            echo "$1: ${RESCUE_GB}GB-rescue.img: not created. : $LINENO" >> /tmp/log.$TMP_LABEL
            return
        fi
    fi
    # 土台を /opt へ移す前に、古い配布のカーネルとダウンロードしたパッケージを消して空きを作る（2026-12-11、H67M で手でしていたこと）
    _purge_old_kernels $1
    apt-get clean
    # 全部を .gz と並べる空きが無ければ、どれも置き換える（2026-12-02）
    _k=0
    for _x in $U_BASE_MORE_LATER
    do
        if [ "$_x" != "-" ] && [ -f /opt/$_x.gz ] && [ ! "$RAM_BASE_ONLY" ]; then
            for _c in $RAM_BASE_MORE
            do
                if [ ! -s /opt/$_x.$_c ] || [ /opt/$_x.gz -nt /opt/$_x.$_c ]; then
                    _k=$((_k + `du -k /opt/$_x.gz | cut -f1` * 2))
                fi
            done
        fi
    done
    _c=""
    if [ "`df -k /opt | sed -n 2p | awk '{print $4}'`" -lt "$_k" ]; then
        _c=replace
    fi
    if [ "$RAM_BASE_ONLY" ]; then
        _base_only_move
    else
        for _x in $U_BASE_MORE_LATER
        do
            if [ "$_x" != "-" ]; then
                _base_more $_x $_c
            fi
        done
    fi
    U_BASE_MORE_LATER=""
    _bios_initrd_check
    _nvidia_none_kernel
    rm -f /opt/current.u
    update-grub
    _lap "done"
    _rescue_entry=`_entry_titles / | grep "^RAM-.*+${RESCUE_GB}gb-base$" | tail -n1`
    if [ "$_rescue_entry" ]; then
        echo "grub-set-default '$_rescue_entry'"
        grub-set-default "$_rescue_entry"
    fi
    grep -v ^NEXT${RESCUE_GB}= /opt/U.opt > /tmp/opt.$TMP_LABEL
    echo "NEXT${RESCUE_GB}=${RESCUE_GB}GB-rescue" >> /tmp/opt.$TMP_LABEL
    cat /tmp/opt.$TMP_LABEL > /opt/U.opt
    ls -l /opt
    df /
    # 再起動するかは尋ねずプロンプトへ戻る（2026-11-30、直接のユーザー依頼。終わった後に色々確かめる・time で計るのに、毎回 n と
    # 答えるのが不便）
    if [ "$_rescue_entry" ]; then
        echo "To boot $_rescue_entry, type 'reboot'."
    fi
}

verbose() { # -v)
    echo > /tmp/mess.$TMP_LABEL
    if [ "$ON_NONE" ] || [ "$ON_WSL" ]; then
	echo "DEBIAN(/opt):" >> /tmp/mess.$TMP_LABEL
	ls -l /opt/ >> /tmp/mess.$TMP_LABEL
    else
	_fs $LINENO mount $MNT_DEBIAN
	echo "DEBIAN($MNT_DEBIAN/opt):" >> /tmp/mess.$TMP_LABEL
	ls -l $MNT_DEBIAN/opt/ >> /tmp/mess.$TMP_LABEL
    fi
    if [ "$mnt_strage" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
	mkdir -p $mnt_strage
	if [ "$UUID" ] && [ "$mnt_strage" != "/mnt/zfs" ]; then
	    if [ ! "`grep -F $mnt_strage /etc/mtab`" ]; then
		_fs $LINENO mount -o rw UUID=$UUID $mnt_strage
	    fi
	else
	    if [ ! "`grep -F $mnt_strage /etc/mtab`" ]; then
		_fs $LINENO mount $mnt_strage
	    fi
	fi
	echo >> /tmp/mess.$TMP_LABEL
	echo "STRAGE($strage_opt):" >> /tmp/mess.$TMP_LABEL
	ls -l $strage_opt/ >> /tmp/mess.$TMP_LABEL
	_old_strage_opt
	cd /opt
    fi
    _list_mnt_no >> /tmp/mess.$TMP_LABEL
    echo >> /tmp/mess.$TMP_LABEL
    df >> /tmp/mess.$TMP_LABEL
    if [ "$U_BATCH" ]; then
        cat /tmp/mess.$TMP_LABEL
    else
        _page /tmp/mess.$TMP_LABEL
    fi
}

_set_strage_opt() { # STRAGE のイメージ等（?GB-名前.img・$BUILD.img・IMG0.img）の置き場所（$strage_opt）。
    # STRAGE の区画ならディストリビューションごとに img.$DEBIAN、STRAGE が無ければ（DEBIAN区画）今までどおり /opt
    if [ "$mnt_strage" ] && [ "$mnt_strage" != "$MNT_DEBIAN" ]; then
        strage_opt=$mnt_strage/img.$DEBIAN
        template_opt=$strage_opt # TEMPLATE-*-base.gz の置き場所（2026-12-02）
    else
        strage_opt=$mnt_strage/opt
        template_opt=/opt
    fi
}

_old_strage_opt() { # 前の置き場所（STRAGE/opt）に残っているイメージを知らせる（どのディストリビューションのものか分からないので、動かさない）
    if [ "$strage_opt" = "$mnt_strage/opt" ] || ! mountpoint -q $mnt_strage 2>/dev/null; then
        return
    fi
    if [ "`ls $mnt_strage/opt 2>/dev/null | grep -e '^[0-9][0-9]*GB-.*\.img$' -e '^BUILD_.*\.img$'`" ]; then
        echo "$mnt_strage/opt: ?GB-*.img etc. -> please move to $mnt_strage/img.debian or $mnt_strage/img.ubuntu. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
}

UUID=""
temp_name=""
mnt_strage=""
strage_opt=/opt
template_opt=/opt
main() {
    local STRAGE _PART _error
    local _eth_device _ETH_DEVICE_LIST
    local _option _arg _ARG_LIST _i _n=n
    local _ARG_1 _ARG_2 _ARG_3 _ARG_4 _ARG_5
    local _numerator=$NUMERATOR
    local _NEW_KERNEL_LIST

    if [ "`stat -c %d:%i / 2>/dev/null`" != "`stat -c %d:%i /proc/1/root/. 2>/dev/null`" ]; then # arch-chroot等の中
        echo "U.sh: in chroot (kernel `uname -r`, hostname `hostname`). Please run it outside the chroot."
        return
    fi
    if [ "$TERM" = "linux" ]; then
	LANG=C # 文字化け回避
    fi
    # /usr/local/bin/U（'. U 〜' で読む）。中身が今の版と違えば書き直す（前は無い時だけ作っていた）
    cat <<'EOF' > /tmp/U.$TMP_LABEL
ARG="$1 $2 $3 $4 $5 $6 $7 $8 $9"
if [ "`id -u`" -ne 0 ]; then
    SUDO=sudo
else
    SUDO=""
fi
# 2つ以上の引数の最後が -d・-b（-dash・-bash）と同じ時だけ、U.sh を動かすシェルを切り替える（/opt/U.opt の SH=）
# （前は最後の引数に「-d」「-b」が含まれるだけで切り替わり、'. U -s test-build' 等で SH=buildash になった）
# -sh・-py は、U.sh（旧シェル版）と Python 版（/usr/local/lib/usilic-py/ush.py）を切り替える（/opt/U.opt の USH=、既定は Python 版）
SH=""
USH=""
if [ $# -ge 2 ]; then
    eval "OPTION=\${$#}"
    case "$OPTION" in
        -d|-dash) SH=dash ;;
        -b|-bash) SH=bash ;;
        -sh) USH=sh ;;
        -py) USH=py ;;
    esac
fi
if [ "$SH" ] || [ "$USH" ]; then
    if [ "$SH" ]; then
        $SUDO sed -i -e "s/^SH=.*/SH=$SH/" /opt/U.opt
    elif grep -q '^USH=' /opt/U.opt; then
        $SUDO sed -i -e "s/^USH=.*/USH=$USH/" /opt/U.opt
    else
        echo "USH=$USH" | $SUDO tee -a /opt/U.opt > /dev/null
    fi
    ARG=""
    _u_i=1
    for _u_a in "$@"
    do
        if [ $_u_i -lt $# ]; then
            ARG="$ARG $_u_a"
        fi
        _u_i=$((_u_i+1))
    done
fi
SH=`grep ^SH= /opt/U.opt | awk -FSH= '{print $2}'`
USH=`grep ^USH= /opt/U.opt | awk -FUSH= '{print $2}'`
if [ "$USH" != "sh" ] && [ -f /usr/local/lib/usilic-py/ush.py ] && command -v python3 > /dev/null 2>&1; then
    $SUDO python3 /usr/local/lib/usilic-py/ush.py $ARG
else
    $SUDO ${SH:-bash} /opt/U.sh $ARG
fi
EOF
    if ! cmp -s /tmp/U.$TMP_LABEL /usr/local/bin/U; then
        echo "-> /usr/local/bin/U"
        cat /tmp/U.$TMP_LABEL > /usr/local/bin/U
    fi
    rm -f /tmp/U.$TMP_LABEL
    if [ ! -f /opt/U.opt ]; then
	echo "STRAGE=\"\"" > /opt/U.opt
	echo "SH=$SH" >> /opt/U.opt
    fi
    if [ "$DEBIAN" = "arch" ] || [ "$DEBIAN" = "fedora" ] || [ "$DEBIAN" = "opensuse" ]; then # Arch・Fedora・openSUSE は Python 版だけ（docs/CHANGES.md 項目1578・1589・1597。pacman・dnf・zypper はそちら）
	if [ "$1" = "-u" ] || [ ! -f /usr/local/lib/usilic-py/ush.py ] || ! command -v python3 > /dev/null 2>&1; then
	    _other_usilic_py
	fi
	if [ -f /usr/local/lib/usilic-py/ush.py ] && command -v python3 > /dev/null 2>&1; then
	    python3 /usr/local/lib/usilic-py/ush.py $1 $2 $3 $4 $5 $6 $7 $8 $9
	else
	    echo "U.sh: $DEBIAN is supported only by the Python version: /usr/local/lib/usilic-py/ush.py: not exist."
	fi
	return
    fi
    case "$1" in # 記録だけ（STRAGE 等の準備の前）
	-o) output_u $1 $2 $3 $4; return ;;
	-i) input_u $1 $2; return ;;
	-p) purge_u $1 $2; return ;;
    esac
    . /opt/U.opt
    mnt_strage=$STRAGE
    _set_strage_opt
    if [ -d /tmp/modules.$TMP_LABEL ]; then # 前の版の U.sh が /tmp へ逃がしたまま止まった分（今の版は逃がさない）
	if [ -d /tmp/modules.$TMP_LABEL/modules ] && [ "`ls /tmp/modules.$TMP_LABEL/modules`" ]; then # モジュールバックアップ分（by save_host()）があればリストア
	    echo "mv /tmp/modules.$TMP_LABEL/modules/* /usr/lib/modules/ 2>/dev/null"
	    mv /tmp/modules.$TMP_LABEL/modules/* /usr/lib/modules/ 2>/dev/null
	fi
	if [ -d /tmp/modules.$TMP_LABEL/headers ] && [ "`ls /tmp/modules.$TMP_LABEL/headers`" ]; then
	    echo "mv /tmp/modules.$TMP_LABEL/headers/* /usr/src/ 2>/dev/null"
	    mv /tmp/modules.$TMP_LABEL/headers/* /usr/src/ 2>/dev/null
	fi
    fi
    if [ -d /tmp/bak.$TMP_LABEL/wsl ]; then # モジュールバックアップ分（by save_host()）があればリストア
	echo "mv /tmp/bak.$TMP_LABEL/wsl /usr/lib"
	mv /tmp/bak.$TMP_LABEL/wsl /usr/lib
    fi
    if [ -d /tmp/$DEBIAN.$TMP_LABEL ]; then
	rm -rf /tmp/$DEBIAN.$TMP_LABEL
    fi
    _fs $LINENO umount /tmp/shm0.$TMP_LABEL
    if [ ! -f "/etc/systemd/timesyncd.conf" ] && ( [ ! "$ON_UBUNTU" ] || [ ! "`_is_inst chrony`" ] ); then #_５)　時刻設定をUTCへ
	apt update -y
	apt upgrade -y
	apt install -y systemd-timesyncd
	sed -i /etc/systemd/timesyncd.conf -e s/#NTP=/NTP=ntp\.nict\.jp/
	systemctl restart systemd-timesyncd
	timedatectl set-local-rtc 0
    fi
    if [ "$ON_UBUNTU" ]; then
	_apt_sources_ubuntu
    else
	if [ -f /etc/apt/sources.list.d/debian.sources ]; then # Debian 13（deb822 の形）
	    if [ ! "`grep '^Components:.*non-free-firmware' /etc/apt/sources.list.d/debian.sources`" ] || [ ! "`grep '^Types:.*deb-src' /etc/apt/sources.list.d/debian.sources`" ]; then
		echo "sed -i /etc/apt/sources.list.d/debian.sources (non-free-firmware, deb-src)"
		sed -i /etc/apt/sources.list.d/debian.sources -e '/^Components:/{/non-free-firmware/!s/$/ non-free-firmware/}' -e 's/^Types: deb$/Types: deb deb-src/'
		apt update -y
	    fi
	else
	    if [ ! "`grep non-free-firmware /etc/apt/sources.list`" ]; then
		echo "sed -i /etc/apt/sources.list -e 's/ main/ main non-free-firmware/'"
		sed -i /etc/apt/sources.list -e 's/ main/ main non-free-firmware/'
		apt update -y
	    fi
	    if [ ! "`grep deb-src /etc/apt/sources.list`" ]; then
		sed /etc/apt/sources.list -e 's/^deb /deb-src /' > /tmp/src.$TMP_LABEL
		cat /tmp/src.$TMP_LABEL >> /etc/apt/sources.list
		apt update -y
	    fi
	fi
	_apt_nvidia_components
    fi
    cat /dev/null  > /tmp/log.$TMP_LABEL
    ln -sf /tmp/log.$TMP_LABEL /opt/U.log
    cd /opt
    cd ..
    if [ "$ON_NONE" ] && [ ! "$ON_UBUNTU" ]; then
	if [ "`dpkg -l | grep wget | grep ^ii`" ] && [ ! "`_is_inst apt-listchanges`" ]; then # wget標準システムユーティリティの有無をapt-listchanges
	    dpkg --purge wget # U.sh をゲットしたあとは不要
	fi
    fi
    if [ "$ON_UBUNTU" ] && [ "$GNU_COREUTILS" ] && [ "`_is_inst coreutils-from-uutils`" ]; then # DEBIAN.u を記録する前に GNU 版へ
	# uutils は必須（Essential）なので、apt は自分では外さない（「競合」で止まる）。名前の後ろの「-」で外すと指定する
	echo "apt-get install -y --allow-remove-essential coreutils-from-gnu coreutils-from-uutils-"
	apt-get install -y --allow-remove-essential coreutils-from-gnu coreutils-from-uutils-
    fi
    if [ "$ON_NONE" ] && [ ! -f /opt/DEBIAN.u ]; then # 入れたばかりの状態の記録（Ubuntu も。-u がここへ戻してから BASE を作る）
	# 記録の前に最新にし、古いカーネルを外す（2026-12-11、直接のユーザー依頼:「ubuntuをインストールした時点で最新にはできないの？」。
	# インストーラは最新にしない。後の -u の更新で新しいカーネルが入ると、カーネルが2つになっていた）
	if [ "`_on_line`" ]; then
	    echo "apt-get update -y; apt-get full-upgrade -y"
	    apt-get update -y
	    env DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y < /dev/null
	fi
	_purge_old_kernels U.sh
	apt-get clean
	_output_u DEBIAN.u $LINENO
    fi
    if [ ! "`ip a | grep \<BROADCAST`" ]; then # ネットに繋がってないかまたは有効なethデバイス設定が無い
	echo "Network unreachable.: $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    if [ ! "$ON_LINE" ] && [ "$ON_UBUNTU" ]; then # Ubuntu は netplan で再設定
	_net_restart
	if [ ! "`_on_line`" ]; then
	    echo "Network unreachable.: $LINENO" >> /tmp/log.$TMP_LABEL
	fi
    elif [ ! "$ON_LINE" ]; then # ネットに繋がってないかまたは有効なethデバイス設定が無い
	if [ ! -f "$NETWORK_MANAGER_CONF" ] && [ "`grep ^#allow-hotplug /etc/network/interfaces`" ]; then # network-manager がインストールされている状態で'. U BASE.u -p'（BASE構築直後の状態へ復旧）した場合、network-managerも削除されるため、同プログラムをインストールした際の対処（/etc/network/interfaces 内の設定をコメントアウト）を戻しておかないとネットに繋がらない
	    sed -i /etc/network/interfaces -e "s/#allow\-hotplug/allow-hotplug/" -e "s/#iface/iface/"
	    systemctl start networking.service
	fi
	if [ ! "`_on_line`" ]; then #_２)　それでも繋がらなければ改めて新規の設定を行う（USBデバイス等へ移行したシステムを別マシンで起動した場合等、新たなethデバイスへの対処）
#	    _ETH_DEVICE_LIST=`dmesg | grep 'renamed from eth' | awk '{print $5}' | sed -e s/:// | sort`
	    _ETH_DEVICE_LIST=`ip a | grep ^[0-9]: | grep -ve lo: | awk -F': ' '{print $2}' | awk -F: '{print $1}'`
echo _ETH_DEVICE_LIST=$_ETH_DEVICE_LIST
	    for _eth_device in $_ETH_DEVICE_LIST # イーサネットデバイスが複数ある場合
	    do
		head -n10 /etc/network/interfaces > /tmp/interfaces.$TMP_LABEL
		echo "echo 'allow-hotplug $_eth_device' >> /tmp/interfaces.$TMP_LABEL"
		echo "allow-hotplug $_eth_device" >> /tmp/interfaces.$TMP_LABEL
		echo "echo 'iface $_eth_device inet dhcp' >> /tmp/interfaces.$TMP_LABEL"
		echo "iface $_eth_device inet dhcp" >> /tmp/interfaces.$TMP_LABEL
		mv /tmp/interfaces.$TMP_LABEL /etc/network/interfaces
		echo "ifdown $_eth_device"
		ifdown $_eth_device
		echo "ifup $_eth_device"
		ifup $_eth_device
		if [ "`_on_line`" ]; then # ネットに繋がったら正式採用
		    _n=y
		    break
		fi
	    done
	    if [ $_n != "y" ]; then
		echo "Network unreachable.: $LINENO" >> /tmp/log.$TMP_LABEL
	    fi
	fi
    fi
    if [ ! -f /opt/rc_systemd.txt ]; then # BASE の有効サービス一覧（_start_rc で使用）
	_enabled_units > /opt/rc_systemd.txt
    fi
    grep -ve /mnt/cifs -ve /mnt/ntfs -ve /mnt/exfat -ve /mnt/ext4 -ve /mnt/zfs /etc/fstab > /tmp/fstab.$TMP_LABEL
    if [ "$SMBFS" ]; then
	grep -ve /mnt/cifs /etc/fstab > /tmp/fstab.$TMP_LABEL
	_is_inst cifs-utils +
	if ! _fs_try $LINENO mount -t cifs -o `echo $SMBFS | awk '{print $4}'` `echo $SMBFS | awk '{print $1}'` `echo $SMBFS | awk '{print $2}'`; then
	    mnt_strage="" # 失敗はログに書いた
	    _set_strage_opt
	else
	    mnt_strage=/mnt/cifs
	    _set_strage_opt
	    echo $SMBFS >> /tmp/fstab.$TMP_LABEL
	    _fs $LINENO umount /mnt/cifs
	fi
    fi
    if [ "$mnt_strage" != "$MNT_DEBIAN" ] && [ "$mnt_strage" != "/mnt/cifs" ]; then
	mnt_strage=$STRAGE
	_set_strage_opt
	if [ "$mnt_strage" = "/mnt/ntfs" ]; then
	    _is_inst ntfs-3g +
	elif [ "$mnt_strage" = "/mnt/exfat" ]; then
	    _is_inst exfat-fuse +
	fi
	if [ "$UUID" ] && [ "`blkid | grep $UUID`" ] && _strage_fstab $UUID $mnt_strage > /tmp/strage_fstab.$TMP_LABEL; then # STRAGEが設定されている場合はデバイスの有効性を検証
	    cat /tmp/strage_fstab.$TMP_LABEL >> /tmp/fstab.$TMP_LABEL
	    _fs $LINENO umount $mnt_strage
	else
	    mnt_strage=""
	    _set_strage_opt
	fi
    fi
    mv /tmp/fstab.$TMP_LABEL /etc/fstab
    chmod 644 /etc/fstab
    systemctl daemon-reload
    if [ ! "$mnt_strage" ]; then
	mnt_strage=$MNT_DEBIAN
	_set_strage_opt
    fi
    _NEW_KERNEL_LIST=`ls /opt | grep linux-image | grep -E '[+][0-9]+gb_' | grep -ve +${RESCUE_GB}gb`
    if [ "$_NEW_KERNEL_LIST" ] && [ "$mnt_strage" = "$MNT_DEBIAN" ]; then
	echo "To update 'RAM-`echo $_NEW_KERNEL_LIST | awk -Flinux-image- '{print $2}' | awk -F_ '{print $1}'`-base.gz', please setup strage-area."
    fi
    cat /dev/null > /tmp/mess.$TMP_LABEL
    if [ "$1" ]; then
	_option=$1
	_i=1
	for _arg in $2 $3 $4 $5
	do
	    echo "_ARG_${_i}=${_arg}" >> /tmp/mess.$TMP_LABEL
	    _i=$((_i+1))
	done
	. /tmp/mess.$TMP_LABEL
    else
	if [ "$ON_WSL" ]; then
	    echo "  -k(ernel_remake) - or $RESCUE_GB or ??" >> /tmp/mess.$TMP_LABEL
	    echo "  -o(utput_u) . or filename" >> /tmp/mess.$TMP_LABEL; echo "  -i(nstall_u) filename" >> /tmp/mess.$TMP_LABEL; echo "  -p(urge_u) filename" >> /tmp/mess.$TMP_LABEL
	elif [ "$ON_RAMDISK" ]; then
	    echo "/dev/shm : `_tmpfs_size | tail -n1`"
	    echo "img-size : $((`df | grep \/$ | awk '{print $3}'`*$_numerator/10))"
	    echo ". U [-acdfikmnopsv]"
	    echo "  -c(hange_root) [/mnt/usb]" >> /tmp/mess.$TMP_LABEL
	    echo "  -f(ile_system) [-] : /mnt/No." >> /tmp/mess.$TMP_LABEL
	    echo "  -d(esktop) : on ??GB-* (8GB~, STRAGE; on a desktop host: from a text console)" >> /tmp/mess.$TMP_LABEL
	    echo "  -k(ernel_remake) . or - or / or ?? (STRAGE)" >> /tmp/mess.$TMP_LABEL
	    echo "  -m(ake_usb) device [-]" >> /tmp/mess.$TMP_LABEL
	    echo "  -n(ext_host)" >> /tmp/mess.$TMP_LABEL
	    echo "  -o(utput_u) . or filename" >> /tmp/mess.$TMP_LABEL; echo "  -i(nstall_u) filename" >> /tmp/mess.$TMP_LABEL; echo "  -p(urge_u) filename" >> /tmp/mess.$TMP_LABEL
	    echo "  -s(ave_host) name [.] or . (without STRAGE: ${RESCUE_GB}GB-rescue only)" >> /tmp/mess.$TMP_LABEL
	    echo "  -a(dd_strage)" >> /tmp/mess.$TMP_LABEL
	elif [ "$ON_NONE" ]; then
	    if [ -f /opt/BASE.u ]; then
		echo ". U [-acefikonpuv]"
		echo "  -c(hange_root) [/mnt/usb]" >> /tmp/mess.$TMP_LABEL
		echo "  -e(rase_base)" >> /tmp/mess.$TMP_LABEL
		echo "  -k(ernel_remake) . or - or / or $RESCUE_GB or ??" >> /tmp/mess.$TMP_LABEL
		echo "  -n(ext_host)" >> /tmp/mess.$TMP_LABEL
		echo "  -o(utput_u) . or filename" >> /tmp/mess.$TMP_LABEL; echo "  -i(nstall_u) filename" >> /tmp/mess.$TMP_LABEL; echo "  -p(urge_u) filename" >> /tmp/mess.$TMP_LABEL
	    else
		echo ". U [-afuv]"
	    fi
	    echo "  -f(ile_system) [-] : /mnt/No." >> /tmp/mess.$TMP_LABEL
	    echo "  -u(pdate_base)" >> /tmp/mess.$TMP_LABEL
	    echo "  -a(dd_strage)" >> /tmp/mess.$TMP_LABEL
	elif [ "$ON_TORAM" ]; then
	    echo ". U [-iopv]"
	    echo "  -o(utput_u) . or filename" >> /tmp/mess.$TMP_LABEL; echo "  -i(nstall_u) filename" >> /tmp/mess.$TMP_LABEL; echo "  -p(urge_u) filename" >> /tmp/mess.$TMP_LABEL
	else
	    echo ". U [-afiknopuv]"
	    echo "  -f(ile_system) [-] : /mnt/No." >> /tmp/mess.$TMP_LABEL
	    echo "  -k(ernel_remake) . or - or $RESCUE_GB or ??" >> /tmp/mess.$TMP_LABEL
	    echo "  -n(ext_host)" >> /tmp/mess.$TMP_LABEL
	    echo "  -o(utput_u) . or filename" >> /tmp/mess.$TMP_LABEL; echo "  -i(nstall_u) filename" >> /tmp/mess.$TMP_LABEL; echo "  -p(urge_u) filename" >> /tmp/mess.$TMP_LABEL
	    echo "  -u(pdate_base) : TORAM (dracut)" >> /tmp/mess.$TMP_LABEL
	    echo "  -a(dd_strage)" >> /tmp/mess.$TMP_LABEL
	fi
	echo "  -v(ervose)" >> /tmp/mess.$TMP_LABEL
	sort < /tmp/mess.$TMP_LABEL
	cat /dev/null > /tmp/mess.$TMP_LABEL
	if [ "$U_BATCH" ]; then # --list: 使えるオプションの一覧だけ
	    return
	fi
	read -p "Option: -" _n
	_ARG_LIST=-${_n} # -eおよび-nがechoのためのオプションではないことを明示
	if [ "`echo $_ARG_LIST | grep -F ' '`" ]; then
	    _option=`echo $_ARG_LIST | awk '{print $1}'`
	else
	    _option=$_ARG_LIST
	fi
	_i=0
	for _arg in $_ARG_LIST
	do
	    echo _ARG_$_i=$_arg >> /tmp/mess.$TMP_LABEL
	    _i=$((_i+1))
	done
	. /tmp/mess.$TMP_LABEL
	if [ "$_ARG_0" = "\-" ]; then
	    _option="-"
	fi
    fi
    if ( [ "$ON_WSL" ] || [ "$ON_NONE" ] || ( [ "$ON_UBUNTU" ] && [ ! "$ON_RAMDISK" ] && [ ! "$ON_TORAM" ] ) ) && [ ! -L $MNT_DEBIAN ] && [ ! "$KEEP_MNT_DEBIAN" ]; then
	if [ -d $MNT_DEBIAN ]; then
	    echo "cd /opt"
	    cd /opt
	    echo "rmdir $MNT_DEBIAN"
	    rmdir $MNT_DEBIAN
	fi
	echo "ln -sf / $MNT_DEBIAN"
	ln -sf / $MNT_DEBIAN
    fi
    if [ "$_option" != "-r" ]; then
	DOT_FILES
    fi
    _c=`echo \\-${_option} | awk -F-- '{print $2}'` # 「echo -e（および-n）」を回避
    if [ "$_c" ] && [ "$_c" != "-" ] && [ "`grep -e '-.)' $U_SH | grep -ve '# -.)' -ve '-.).' | grep $_c`" ]; then    
	case "$_option" in
	    -a)
		add_strage $_option
		;;
	    -c)
		change_root $_option $_ARG_1
		;;
	    -d)
		desktop_select $_option
		;;
	    -e)
		erase_base $_option
		;;
	    -f)
		file_system $_option $_ARG_1
		;;
	    -k)
		kernel_remake $_option $_ARG_1 $_ARG_2 $_ARG_3
		;;
	    -m)
		make_usb $_option $_ARG_1 $_ARG_2
		;;
	    -n)
		next_host $_option
		;;
	    -o)
		output_u $_option $_ARG_1 $_ARG_2 $_ARG_3
		;;
	    -i)
		input_u $_option $_ARG_1
		;;
	    -p)
		purge_u $_option $_ARG_1
		;;
	    -r)
		rc_local_only $_option
		;;
	    -s)
		save_host $_option $_ARG_1 $_ARG_2 $_ARG_3
		;;
	    -u)
		update_base $_option
		;;
	    -v)
		verbose $_option
		;;
	esac
    else
	echo "$_option: Invalid option. : $LINENO" >> /tmp/log.$TMP_LABEL
    fi
    _fs $LINENO umount /tmp/shm0.$TMP_LABEL
    # 終える時に DEBIAN区画・STRAGE 等をアンマウントしない（2026-12-03、直接のユーザー依頼: -u に STRAGE（TEMPLATE）が要るように
    # なり、-u の後に STRAGE を見るのに毎回マウントし直すのが面倒）。全部外すのは '. U -f -'
    grep -v '^ : ' /tmp/log.$TMP_LABEL > /tmp/tmp.$TMP_LABEL
    sed '/^$/d' < /tmp/tmp.$TMP_LABEL > /tmp/log.$TMP_LABEL
    _save_log /tmp/log.$TMP_LABEL
}

# --- 前から使う時（usilic の RESCUE、^J^R）の引数。どこに置いてもいい（オプションの引数としては数えない）
#   --list     一覧を出して、最初の問いで止まる（選ばない・N）。オプションが無ければ、使えるオプションの一覧
#   --ans=答え  問いへの答え（問いの順に、いくつでも）。例: /opt/U.sh -f --ans=3、/opt/U.sh -n --ans=2 --ans=n
#   --batch    問いの無いオプション（-s name・-v 等）を、/dev/tty から読まず・more を使わずに（問いがあれば既定の答え）
# どちらかがあれば /dev/tty から読まず、一覧も標準エラー出力へ出す（usilic の画面を乱さない）
U_BATCH=""
U_ANS=""
U_TTY=/dev/tty
_args=""
for _x in "$@"
do
    case "$_x" in
        --list) U_BATCH=y ;;
        --batch) U_BATCH=y ;;
        --ans=*) U_BATCH=y; U_ANS="$U_ANS${_x#--ans=}|" ;;
        *) _args="$_args $_x" ;;
    esac
done
if [ "$U_BATCH" ]; then
    U_TTY=/dev/stderr
fi
set -- $_args

U_AGAIN=""
main $1 $2 $3 $4 $5
if [ "$U_AGAIN" ]; then # -v の usilic を ^J^R で終えた: 「. U」と同じ一覧へ
    exec bash $U_SH
fi
