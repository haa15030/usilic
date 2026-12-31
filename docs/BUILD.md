<!-- このファイルはsrc/BUILD_.txtからdocs/help2md.pyで作る。直す時はBUILD_.txtを直して作り直す(docs/helpfmt.py参照) -->
# usilic (C++版) ビルド手順

`src/cpp/`以下のC++移植版usilicを、何も入っていないまっさらなmacOS/Linuxマシンから実際にビルドできるようになるまでの手順。

「なぜこれが要るのか」を各所に書いてあるのは、パッケージの過不足で無反応/謎のリンクエラーになったときに原因を追いやすくするため(2026-08-24、Intel Mac実機での`SDL2_ttf`リンクエラー[docs/CHANGES.md項目419]の調査を機に整備)。

## 必要なもの(共通)

- C++17対応コンパイラ(`clang++`または`g++`)と`make`

- `git`

- `ncurses`のヘッダ/ライブラリ(`terminal_display.cpp`が`setupterm`/`tputs`/`tgoto`等のterminfo APIを使用)

- `pkg-config`

- `SDL2`と`SDL2_ttf`のヘッダ/ライブラリ

## macOS

(Sequoia・Big Surで確かめた。
下の「解説」等のdocs/CHANGES.mdの項目の番号から、確かめた時の経緯をたどれる。
)

1\. ターミナルを開き、Command Line Tools(`clang++`・`make`・`git`。
`ncurses`のヘッダとライブラリもSDKに入っている)を入れる:

```key
xcode-select --install
```

入っていなければ別のウィンドウが出る ＞ [インストール] ＞ [同意する] ＞ 「ソフトウェアをダウンロード中」 ＞ 「ソフトウェアがインストールされました。
」 ＞ [完了]。

続けて、最新の版に更新する(下はBig Surの例。
名前はmacOSの版で違う):

名前は`softwareupdate --list`で確かめる(`* Label:`の後ろ。
出なければ、もう最新の版):

```key
softwareupdate --list
```

```key
sudo softwareupdate -i "Command Line Tools for Xcode-13.2"
```

「Finding available software」 ＞ 「Downloading Command Line Tools for Xcode」 ＞ 「Installing Command Line Tools for Xcode」 ＞ 「Done.」と出ればよい。

Command Line Toolsを使うように切り替える:

```key
sudo xcode-select -s /Library/Developer/CommandLineTools
```

2\. MacPortsを入れる(入っていなければ)。
Safariで配布元のページを開く:

```key
open -a Safari https://www.macports.org/install.php
```

macOSの版に合う`.pkg`(Big Surなら`MacPorts-2.x.x-11-BigSur.pkg`)をダウンロード ＞ ダウンロードした`.pkg`をクリック ＞ 「MacPortsのインストール」[続ける] ＞ 「大切な情報」[続ける] ＞ 「使用許諾契約」[続ける] ＞ [同意する] ＞ [インストール] ＞ パスワード ＞ 「インストールが完了しました。
」 ＞ [閉じる]。

**ターミナルを開き直す**。
確かめる:

```key
which port
```

`/opt/local/bin/port`と出ればよい。

3\. ビルドに要るもの(`pkg-config`・`SDL2`・`SDL2_ttf`)を入れる:

```key
sudo port selfupdate
```

```key
sudo port install pkgconfig libsdl2 libsdl2_ttf
```

途中で「The following dependencies will be installed:」と、一緒に入れるもの(`libiconv`、`brotli`・`bzip2`・`freetype`・`libpng`・`zlib`等)を示して「Continue? [Y/n]:」と2回聞かれるので、どちらも`y`(またはそのまま[Enter])。

4\. ソースを取ってきてビルドし、入れる:

```key
mkdir -p ~/git
cd ~/git
git clone https://github.com/haa15030/usilic.git
cd usilic/src/cpp
make usilic
make install
make app
```

`make install`は`~/.local/bin/usilic`と`~/.local/lib/usilic/`に、`make app`は`/Applications/usilic.app`に入れる。

5\. 起動する。
Launchpadか`/Applications`の**usilic**をクリックする。

最初の起動では、HELPの表紙が出た後、usilicが使うもの(groff・mg・texinfo・7zip・w3m・fontconfig・IPAフォント)を入れる。
パスワードを聞かれたら入れる。
入れ終わるとHELPに戻る。

6\. ターミナルから`usilic`で起動できるように、`~/.local/bin`をPATHに足す:

```key
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zprofile
```

ターミナルを開き直す。

1.〜6.の解説:

- `softwareupdate`で更新するのは、古いCommand Line Toolsだと、コンパイラ(clang)より新しいSDKが既定になっていることがあるため。
  そのままだと`make usilic`が`mac_cursor.mm`の中で止まる(下の「Command Line ToolsのclangとSDKの版の不一致」)。
  名前が分からない時は *softwareupdate --list* の`Label:`の後を見る。

- `xcode-select -s`で切り替えるのは、Xcode本体(App Store)も入っている時のため。
  `xcode-select -p`がXcode本体(`/Applications/Xcode.app/…`)を指していて、そのライセンスにまだ同意していないと、`make usilic`が`You have not agreed to the Xcode and Apple SDKs license.`で止まる(docs/CHANGES.md項目1296)。
  Xcode本体が無くても、この切り替えは通る。
  Xcode本体を使う時は、*sudo xcode-select -s /Applications/Xcode.app/Contents/Developer* で戻し、*sudo xcodebuild -license accept* で同意する(Xcode本体が無い時にこれを打つと「tool 'xcodebuild' requires Xcode」で止まる)。

- macOSを更新した後に`port`や`make`が`invalid active developer path`等で止まる時は、Command Line Toolsが外れているので、手順1.の *xcode-select --install* で入れ直す(App StoreのXcode本体は要らない)。
  `xcode-select -p`でパスが出なければ、入っていない。

- ターミナルを開き直すのは、MacPortsが`/opt/local/bin`をPATHに足す設定(`~/.zprofile`)が、開いたままのウィンドウには効かないため。
  `sudo port …`が`sudo: port: command not found`になるのは、たいていこれ(項目1290)。
  最初からPATHにある`/usr/local/bin`は、macOSの`/etc/paths`によるもので、MacPortsとは関係ない。

- MacPortsにしているのは、macOSの版やCPU(Intel・Apple Silicon)によらず、どのMacでも同じ手順にするため(項目1266)。
  Homebrewは古いmacOS(Big Sur等)に対応しておらず、Intel Macには新しく入れられない(項目1230)。
  2027年9月以降は、Intel MacではHomebrew自体が動かなくなる予定。
  既にHomebrewで`pkgconf sdl2 sdl2_ttf`を入れてあるMacは、そのままでもビルドできる(`pkg-config`が見つけた方を使う)。

- `make test`(単体テスト一式、doctest)の実行は任意。
  テスト用のビルドと実行にかなり時間がかかる(テストは1400件近い)。
  usilicを使うだけなら要らない。

- macOSのzshは、打ち込んだ行の`#`を注釈として扱わない(`interactivecomments`が既定で無効)。
  注釈付きの行を貼ると`zsh: no matches found`等になるので、このファイルの枠には注釈を書かない。

- GitHubの公開鍵の登録は、自分の変更をGitHubに置く時だけ要る(下の「ソースを手元で変更する」の4.)。

### Command Line ToolsのclangとSDKの版の不一致

`make usilic`が次のエラーで止まる時は、Command Line Toolsのclangが、既定のSDKより古い(usilicのソースの問題ではない。
項目1232):

```
NSBundle.h:91:143: error: function does not return NSString
```

上の手順1.でCommand Line Toolsを更新すれば版が揃う。
更新できない時は、`ls /Library/Developer/CommandLineTools/SDKs/`でclangに合う版のSDKを探して指定する(Big Surのclang 12.0.5なら11.3):

```
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX11.3.sdk make usilic
```

### リンクのエラー

Makefileは、macOSでは旧リンカ(`-Wl,-ld_classic`)を使う。
Xcode 15以降の新しいリンカが、一部のSDL2の組み合わせで、ライブラリがあるのにシンボルが見つからないというエラーを出すことがあるため(項目419)。
同じようなリンクのエラーが出たら、`pkg-config --cflags --libs sdl2 SDL2_ttf`の出力、`file`・`lipo -info`でのアーキテクチャ、`nm -gU`でのシンボル、の順に見る。

## Linux (Ubuntu/Debian系)

128GBのSSD 1台に、Debian 13・Fedora・openSUSE・Arch・Gentoo・FreeBSD・Ubuntu 26.04 LTSと、STRAGE(U.shの作業とイメージの保存場所)を入れ、GUIの無い最低限のインストール(SSHだけ)から始める手順。
この順に通しで、UEFIの仮想マシン(VirtualBox、119GiBのディスク、メモリ8GB)で確かめた(2026-12-15、docs/CHANGES.md項目1615)。
要らないOSは、区画だけ切って飛ばしてよい。
BIOS(CSM)だけの機械で確かめてあるのは、Debian・Ubuntu・FreeBSDだけ(2026-12-07にZ390UDのCSM、2026-12-09にH67M)。
手で進める時は「3.〜6.を手で進める」、既にデスクトップのあるUbuntu等でビルドだけするならいちばん下の「ビルドだけ」。

手順(1.)の表記の区別(FreeBSDと同じ。
インストーラの画面の色に合わせて、設定項目名だけ色を変えてある):

- <span style="color:#e95420">設定項目名</span>

- **選択対象のハイライト表示**

- `自分で決めてよい値`

- *キー入力*

- [Enterで選択]

- 「表示文字列」

### 1. インストーラー

| 区画 | 大きさ | 名前(GPTのラベル) | 中身 |
|---|---|---|---|
| p1 | 1M | biosboot | BIOS用のGRUBの置き場所(UEFIの機械でも作っておく。1番でディスクの先頭、下の※) |
| p2 | 1G | EFI | EFIシステム区画(UEFIの起動。全部のOSで共用。BIOSだけの機械でも作っておく) |
| p3 | 14G | debian | Debian 13(ext4) |
| p4 | 14G | fedora | Fedora(ext4) |
| p5 | 14G | opensuse | openSUSE(ext4) |
| p6 | 14G | arch | Arch Linux(ext4) |
| p7 | 10G | gentoo | Gentoo(ext4。U.shのrescueは作らない) |
| p8 | 14G | ubuntu | Ubuntu 26.04 LTS(ext4) |
| p9 | 10G | fbsdroot | FreeBSD(ZFSのプール`zroot`) |
| p10 | 残り(約28G) | storage | STRAGE(ZFSのプール`storage`) |

- 大きさはGiB(sgdiskの`G`)。
  14GiBなのは、U.shの`-m`がDEBIAN区画を区画ごと16GBのUSBメモリへ写すため(`ROOT_GB=14`。
  Debianのインストーラでは「15.0 GB」と出る)。

- STRAGEをこのSSDの中に取るのは、U.shのテンプレート(`-d`・`-s`で保存したホスト等)の置き場所がSTRAGEだから(区画を全部OSで使い切ると、STRAGEを外に求めることになる)。
  `-u`はSTRAGEを使わない。
  デスクトップをたくさん作って置く時は、入れないOSの区画を省いてSTRAGEを大きくする。

- 版は、それぞれで一番使われているもの(Debianは安定版、UbuntuはLTS、openSUSEはLeap、FedoraとArchは最新)。

- 起動は**UbuntuのGRUB**で、そのメニューからほかのLinuxとFreeBSDも選ぶ。
  BIOSで起動する時は、GRUBがFreeBSDのZFSを読んで`/boot/loader`を起動する。
  DebianのGRUB(13は2.12)はそのZFSを読めず「No known filesystem detected」になり、UbuntuのGRUB(26.04・26.10は2.14)は読める(2026-12-07、Z390UDのCSMで確かめた)。
  そのため**Ubuntuを最後に**入れる。

- スワップは作らない。
  Ubuntuのインストーラは`/swap.img`を作るが、U.shの`-u`が片付ける(RAMでもrescue-USBでも使わないため、docs/CHANGES.md項目1388)。

#### 区画を全部切る

UbuntuのServer版のISOのUSB(下でUbuntuを入れるのと同じUSB)で起動する。
`sgdisk`の行は長く打ち間違えやすいので、**別のマシン(macOS等)からsshで入り、このページ(BUILD.html)からコピペする**。
Liveにユーザー`ubuntu`が無いので、rootで直接入れるようにする:

※sshの画面で打つ時は、別のマシンの日本語入力を切って(macOSなら「英数」)から打つ。
日本語入力のままだと、空白や記号が全角で送られ、コマンドにならない(インストーラ等の画面では、全角の空白では「( )」を選べない)。

※画面が黒いまま進まない(ログインの画面もインストーラも出ない)時は、<span style="color:#e95420">GNU GRUB</span>のメニューで *e* を押し、`linux`の行の`---`の前に` nomodeset`を足して *Ctrl+X*(または *F10*)で起動する(2026-12-29、RTX 3050のマシンでUbuntu 26.04のServer版とDebian 14(テスト版)のUSB)。

<span style="color:#e95420">GNU GRUB</span> ＞ **Try or Install Ubuntu Server** ＞ 最初の画面で *↑* で右上の **[Help]** へ移って *Enter* ＞ *↓* で **Enter shell** ＞ *Enter*。
出たシェル(root)で:

```key
apt-get update
```

```key
apt-get install -y ssh
```

(`apt-get update`をしないと、ssh が見つからない(Liveのパッケージの一覧は空))

```key
ip -4 addr
```

(`inet`のIPアドレスを見る)

```key
passwd
```

(rootのパスワードを決める)

```key
echo 'PermitRootLogin yes' > /etc/ssh/sshd_config.d/root.conf
```

(sshは元の設定ではrootのパスワードでのログインを受け付けない。
この時のキーボードはUS配列なので、JP106では`'`は「*:\**」のキー、`_`はShift+「*-=*」のキー)

```key
systemctl restart ssh
```

別のマシンから *ssh root@<IP>* で入る(パスワードは今決めたもの)。

以下はこのページからコピペする:

```key
lsblk -o NAME,SIZE,TRAN,MODEL
```

**入れるSSDの名前をここで必ず確かめる。
以下の`/dev/sda`を間違えると、そのディスク(Windowsの内蔵SSD・USBのメモリ等)の中身が全部消える**。
大きさ(128GBなら`119.2G`等)・TRAN(`sata`・`usb`・`nvme`)・MODELで見分ける。
`sda`でなければ、下の4つの行の`/dev/sda`をその名前に直してから実行する(NVMeなら`nvme0n1`で、区画は`nvme0n1p1`等)。

```key
sgdisk -Z /dev/sda
```

```key
sgdisk -n 1:0:+1M -t 1:ef02 -c 1:biosboot -n 2:0:+1G -t 2:ef00 -c 2:EFI -n 3:0:+14G -t 3:8300 -c 3:debian -n 4:0:+14G -t 4:8300 -c 4:fedora -n 5:0:+14G -t 5:8300 -c 5:opensuse /dev/sda
sgdisk -n 6:0:+14G -t 6:8300 -c 6:arch -n 7:0:+10G -t 7:8300 -c 7:gentoo -n 8:0:+14G -t 8:8300 -c 8:ubuntu -n 9:0:+10G -t 9:a504 -c 9:fbsdroot -n 10:0:0 -t 10:a504 -c 10:storage /dev/sda
```

```key
mkfs.vfat -F 32 -n EFI /dev/sda2 && sgdisk -p /dev/sda
```

(`a504`はFreeBSDのZFSの区画の種類。
区画をLinuxで切るのは、前にFreeBSDのgpartで書いた時、USBが切れて書いた内容が消えたため)

```key
reboot
```

(USBを抜いてDebianのUSBで起動する)

※biosbootは**1番の区画で、ディスクの先頭**に置く。
UbuntuのServer版のインストーラ(subiquity)は、BIOSで起動した時、既にある区画は**番号の順**に見て、1番目の区画が`bios_grub`(biosboot)でなければ、SSDの行の **Use As Boot Device** を薄字にして選ばせず(またはInfo・Reformatだけ)、[Done]も選べない(2026-12-09、subiquityの`get_boot_device_plan_bios()`と、既定の`storage_version`1の`find_disk_gaps_v1()`)。
ディスクの上で先頭にあっても、番号が2の場合は使えない。

#### Debian 13(netinstのISO)

**全部のOSを、同じ方(UEFIかBIOS)で起動して入れる**。
7つ全部を入れて確かめたのはUEFI(Debian・Ubuntu・FreeBSDだけなら、BIOS(CSM)でも確かめてある)。
BIOSで入れる時は、マザーボードの設定でCSMを有効にし、USBの起動メニューで「UEFI:」の付かない方を選ぶ。
UEFIで入れる時は、**ほかのディスクを外してから**入れる。
UEFIのインストーラは、入れる先とは別のディスク(Windowsの内蔵SSD等)でも既にあるEFIシステム区画へGRUBを書き、`/boot/efi`もそこになる(2026-11-16、USBの外付けSSDへ入れて、GRUBが内蔵SSDのEFI区画へ入った。
2026-12-07も同じ)。
もう一方での起動は、後でUbuntuから足せる(下の「BIOSとUEFIの両方で起動できるようにする」)。

ISOは**netinst**(`debian-13.x.0-amd64-netinst.iso`、14のテスト版なら`debian-testing-amd64-netinst.iso`)を使う。
ネットブート用の小さな`mini.iso`は中にカーネルしか無く、ファイルシステムのモジュールとファームウェアをインストール中にネットから取るため、`mini.iso`のカーネルとアーカイブのカーネルの版がずれていると、パーティショニングの「利用方法:」に**ext4が出ず**先へ進めない。
最初に「見つからないファームウェアファイル: rtl_nic/rtl8125b-2.fw」等と聞かれるのも`mini.iso`だから(2026-11-18、i5-9400Fの機械で13.7・14とも)。

インストーラは**日本語**の**テキストのインストーラ(Install)**で進める。
選ぶ所は *↑*・*↓* で動いて *Enter*、[戻る]・[続ける]等へは *Tab* で移る。

※画面が黒いまま進まない(ログインの画面もインストーラも出ない)時は、<span style="color:#e95420">GNU GRUB</span>のメニューで *e* を押し、`linux`の行の`---`の前に` nomodeset`を足して *Ctrl+X*(または *F10*)で起動する(2026-12-29、RTX 3050のマシンでUbuntu 26.04のServer版とDebian 14(テスト版)のUSB)。

<span style="color:#e95420">GNU GRUB</span> ＞ **Install** ＞ 「Undefined video mode number: 314 Press <ENTER> to see video modes available, <SPACE> to continue, or wait 30 sec」と出たら(出ない機械もある) *Enter* ＞ 一覧の **VESA** の行の左端の文字(例えば *i* で`1920x1080x32`)を打って *Enter*(**VGA** の行(0〜6)は選ばない。
下の「注意点(Linux)」)

<span style="color:#e95420">Select a language</span> ＞ 「Language:」**Japanese - 日本語**

<span style="color:#e95420">場所の選択</span> ＞ 「国・領土・地域:」**日本**

<span style="color:#e95420">キーボードの設定</span> ＞ 「利用するキーマップ:」**日本語**  
(スクリプトはこれ(`/etc/default/keyboard`の`XKBLAYOUT="jp"`)を見てjp106にする)

<span style="color:#e95420">ネットワークの設定</span> ＞ 「ホスト名:」`HOST` ＞ 「ドメイン名:」`DOMAIN`(無ければ空)

※USBのイーサネット(AX88179等)は、ネットワークの機器の一覧に`enx8cae4cfddadd`のように赤く出るが、選んでそのまま進めてよい。
その時は「ドメイン名:」が空になる(内蔵のイーサネットではDHCPのドメイン、例えば`usilic.ddns.net`が入っている)ので、ほかのマシンと同じドメインを打ち込んでおく(`/etc/hosts`等に入る。
空のままでもネットにはつながる)。

<span style="color:#e95420">ユーザとパスワードのセットアップ</span> ＞ 「root のパスワード:」空のまま *Enter* ＞ 確認も空のまま *Enter* ＞  
「新しいユーザの本名(フルネーム):」`Yu Silic` ＞ 「あなたのアカウントのユーザ名:」`usilic`(本名から「yu」と入っているので消して打つ) ＞ パスワード `U` ＞ 確認 `U`

※rootのパスワードを空にすると、作ったユーザーがsudoできるようになる(設定した時は、2.のスクリプトがsudoのグループに入れる)。

<span style="color:#e95420">ディスクのパーティショニング</span> ＞ 「パーティショニングの方法:」**手動** ＞  
p3(**15.0 GB**、名前`debian`)を選ぶ(テキストのインストーラは画面が狭いので、以下の項目が見えるまで *↓* を押し続ける) ＞ 「利用方法:」**ext4 ジャーナリングファイルシステム** ＞  
「パーティションのフォーマット:」**はい、フォーマットします** ＞ 「マウントポイント:」**/** ＞ **パーティションのセットアップを終了** ＞  
**パーティショニングの終了とディスクへの変更の書き込み** ＞ 「スワップ領域が選択されていません」は **いいえ** ＞  
「ディスクに変更を書き込みますか?」**はい**

※ほかの区画には触らない。

<span style="color:#e95420">ベースシステムをインストールしています</span> ...

<span style="color:#e95420">パッケージマネージャの設定</span> ＞ 「別のインストールメディアを検査しますか?」**いいえ**

<span style="color:#e95420">Debian アーカイブのミラーを選択</span> ＞ 「Debian アーカイブミラーの国:」**日本** ＞  
「Debian アーカイブミラー:」**deb.debian.org** ＞ 「HTTP プロキシの情報(なければ空):」＞ [続ける]

<span style="color:#e95420">popularity-contest を設定しています</span> ＞ どちらでもよい

<span style="color:#e95420">ソフトウェアの選択</span> ＞ 「インストールするソフトウェアの選択:」は *↑*・*↓* で動いて *Space* で **SSH server** だけ ＞ *Tab* で [続ける] へ移って *Enter*  
(「Debian デスクトップ環境」「GNOME」等は外す。
「標準システムユーティリティ」は付けたままでよい。
**ここで *Enter* を押すと選び終わらないまま次へ進む**)

<span style="color:#e95420">GRUB ブートローダをインストールしています</span> ＞ 「GRUB ブートローダをプライマリドライブにインストールしますか?」**はい** ＞ SSD(`/dev/sda`等)。
ここで書いたDebianのGRUBは、最後のUbuntuが置き換える。
UEFIで入れた時は聞かれない(次の「システム時間を UTC に…」も)。

<span style="color:#e95420">インストールの完了</span> ＞ 「システム時間を UTC に設定していますか?」**はい** ＞ [続ける]

※入れた後の起動で、ttyのログインの画面が一瞬出てから黒くなる時は、<span style="color:#e95420">GNU GRUB</span>のメニューで *e* を押し、`linux`の行の終わり(`quiet`の後ろ)に` modprobe.blacklist=nouveau`を足して *Ctrl+X* で起動する(または別のマシンからsshで入る)。
nouveauがNVIDIAのGPUの画面を引き継いだ所で消えている(2026-12-29、RTX 3050をDPで3440x1440のモニターにつないだマシンのDebian 13。
`dmesg`ではnouveauの画面(`nouveaudrmfb`)へ移っていて、GSPのfirmware(`firmware-nvidia-graphics`)を外しても同じだった。
14のテスト版でも同じ)。
同じモニターでもHDMIにつなぐと、nouveauのままフル解像度で映った(DPの時だけ黒くなる)。
`/etc/default/grub`には書かない(その起動だけ。
U.shの`-u`の後のNONE-KERNELのlightdmはnouveauで描くので、止めたままだと出ない)。

**Debianの`grub-pc`の更新でMBRがDebianのGRUBに戻らないようにする**(Ubuntuを入れた後でよい)。
MBRはUbuntuのGRUBにしておく。
DebianのGRUB(2.12)はFreeBSDのZFSの区画(`zroot`)を「No known filesystem detected」で読めず、BIOSではFreeBSDを起動できないが、UbuntuのGRUB(2.14)なら読めて起動できるため(2026-12-07、docs/CHANGES.md項目1515)。
`grub-pc`(パッケージ)は、更新の時にインストールの時に選んだディスクへ`grub-install`し直すので、そのままではDebianの更新のたびにMBRがDebianのGRUBに戻ってしまう。
Debianのrootで:

```key
dpkg-reconfigure grub-pc
```

「GRUB をインストールするデバイス:」で、*Space* で全部の印を外して[了解] ＞ 「GRUB をどのデバイスにもインストールせずに続けますか?」**はい**。
(Debianの`/boot/grub/grub.cfg`の更新(`update-grub`)はそのまま行われる。
CSMの無い機械でUEFIで入れた時は`grub-pc`ではなく`grub-efi-amd64`で、UEFIならDebianのGRUBでもFreeBSDを起動できるので、何もしなくてよい)

#### Fedora 45(EverythingのISO)

ISOは**Everything**(`Fedora-Everything-netinst-x86_64-45-….iso`)を使う。
Workstation版は最初からGNOMEが入り、区画も選びにくい。
テキストのインストーラで進める(2026-12-15、仮想マシンのUEFIで確かめた)。

<span style="color:#e95420">GRUB</span> ＞ **Install Fedora 45** の行で *e* ＞ `linux`で始まる行の終わりへ移って(*↓*・*End*)、空白に続けて *inst.text* を打つ ＞ *Ctrl-x*。

「1) Use graphical mode via Remote Desktop Protocol 2) Use text mode」＞ *2* *Enter*。
あとは<span style="color:#e95420">Installation</span>の一覧の番号を打って *Enter*、終わったら *c* で一覧へ戻る。
日本の回線なら、言語(Japanese)と時刻(Asia/Tokyo)は初めから合っている。

<span style="color:#e95420">5) Installation Destination</span> ＞ SSDに[x]が付いているのを確かめて *c* ＞ *4*(**Manually assign mount points**) ＞ *c* ＞ 区画の一覧(番号は大きさと`sda4`等の名前で見分ける)で:

1. `sda4`の番号 ＞ *2*(Format) ＞ *ext4* ＞ *1*(Mount point) ＞ */* ＞ *c*

2. `sda2`の番号 ＞ *1*(Mount point) ＞ */boot/efi* ＞ *c*(**「3) [ ] Reformat」は付けない**。ほかのOSのGRUBが消える)

3. 一覧が「sda4 ext4\*, /」「sda2 efi, /boot/efi」で、**`*`(フォーマットする印)が`sda4`だけに付いている**のを確かめて *c*

※Mount pointを先にしようとすると受け付けない(フォーマットの無い区画には決められない)。Formatを先にする。

<span style="color:#e95420">4) Software selection</span> ＞ **Fedora Custom Operating System**(初めから付いている) ＞ *c* ＞ 追加は何も選ばずに *c*(一覧が長く「Press ENTER to continue」で止まるので、その時は先に *Enter*)。

<span style="color:#e95420">8) User creation</span> ＞ *1*(Create user) ＞ *2* `Yu Silic` ＞ *3* `usilic`(「ysilic」と入っているので打ち直す) ＞ *5* パスワード ＞ *c*。
「6) [x] Administrator」は付けたまま(sudoができる)。
パスワードは6文字より短いと「The password is too short」と断られるので、後で *sudo passwd `usilic`* で変える。

[!]が「7) Root password」だけになったら(そのままでよい) *b* で始まる。
終わったら *Enter* で再起動。

#### openSUSE(Leap 16.1 か Tumbleweed)

標準は**Leap**(`Leap-16.1-offline-installer-x86_64.install.iso`、2026-12-15にUEFIの仮想マシンで、下のとおりに入れて確かめた)。
インストーラ(Agama)はブラウザの画面で、マウスでもキー(*Tab*・*Enter*・*Space*・矢印)でも操作できる。
起動した機械のテキストのコンソール(*Ctrl+Alt+F1*、戻るのは *Ctrl+Alt+F2*)に出る `https://<IP>` を別のマシンのブラウザで開いても、同じ画面を操作できる(パスワードは、そのコンソールに出るrootのもの)。

<span style="color:#e95420">GRUB</span> ＞ **Install Leap 16.1 (x86_64)**。

<span style="color:#e95420">Select a mode</span> ＞ 右上の「English」 ＞ 「Language」に *ja* と打って **日本語** ＞ [Accept](インストーラの表示だけが日本語になる)。

<span style="color:#e95420">モードの選択</span> ＞ **Leap 16.1** ＞ **標準** ＞ 「Leap 16.1 に対する ライセンス を受け入れます」に印 ＞ [標準 Leap 16.1 を選択]。

<span style="color:#e95420">インストール</span>の画面の項目を、上から順に直す:

1. <span style="color:#e95420">言語と地域</span> ＞ 「キーボード」に *jp* と打って **日本語** ＞ 「タイムゾーン」に *tokyo* と打って **アジア / 東京** ＞ [受け入れる]。

2. <span style="color:#e95420">ストレージ</span> ＞ **出ている案のまま進まない**。
  初めは「全ての内容を削除する」で、ほかのOSの区画を全部消す案になっている(「11 個の破壊的な処理が提案されています」)。

  - 「全ての内容を削除する」 ＞ **利用可能な領域を使用する**(表示は「現在のパーティションを維持する」に変わる)。

  - 「/」の行の「…」 ＞ [編集] ＞ 「パーティション」 **sda5 (14 GiB)** ＞ 「ファイルシステム」 **ext4** ＞ [受け入れる]。

  - 「swap」の行の「…」 ＞ [削除]。

  - 下の<span style="color:#e95420">結果</span>が「パーティション /dev/sda5 (14.00 GiB) のフォーマット (/ 向け, ext4)」と「パーティション /dev/sda2 (1.00 GiB) の /boot/efi へのマウント」の**2行だけ**なのを確かめる(EFIの区画は自分で選ばなくても使われる)。
    入れ直す時は、太字の「/dev/sda5 (14.00 GiB) 内の ext4 の削除」も出る。
    これが`sda5`だけならよい。

  - ※「/」の行を[削除]して作り直すと、上で選んだ方針が「マウントするように設定していない全ての内容を削除する」へ**戻る**。
    その時はもう一度**利用可能な領域を使用する**を選ぶ。

3. <span style="color:#e95420">認証</span> ＞ 「管理者ユーザを設定する」に印 ＞ 「フルネーム」 `Yu Silic` ＞ 「ユーザ名」 `usilic` ＞ パスワード2回 ＞ [受け入れる]。
  8文字より短いと警告が出るが、そのまま進められる。
  パスワードの欄は、上で日本語を選んでも**US配列**で読まれる(「us キーボードレイアウトを使用しています」)。
  rootは「無効」のままでよい(`usilic`が`sudo`を使える)。

[インストールを開始する] ＞ 「デスクトップ環境を選択していません」 ＞ [了承してインストールする]。
5分ほどで「インストール完了」になるので、[再起動]。

ブートローダーは、何もしなくてもGRUB2(EFI、`LOADER_TYPE="grub2-efi"`)になる。
**sshdは止まったまま**なので、sshで入るなら、画面でログインして *sudo systemctl enable --now sshd*(ファイアウォールはsshを初めから通す)。
入ったシステムは日本語・JPキーボード・東京で、SELinuxは有効(enforcing)。

#### openSUSE Tumbleweed(YaST)

ローリングリリースの**Tumbleweed**でもU.shは同じに動く(2026-12-15にUEFIで確かめた。
`openSUSE-Tumbleweed-DVD-x86_64-….iso`)。
インストーラはYaSTで、決めることはLeapと同じ(下の太字の所)。

<span style="color:#e95420">GRUB</span> ＞ **Installation** の行で *e* ＞ `linux`で始まる行の終わりに、空白に続けて *textmode=1* ＞ *F10*。
画面の中は *Tab* で移り、*Enter*・*Space* で選び、*F10* で次へ進む。

<span style="color:#e95420">Language, Keyboard and License Agreement</span> ＞ 「Language」**Japanese - Japanese**(「The selected language cannot be used in text mode.」＞ [OK]。
インストーラは英語のままで、入れたシステムが日本語になる。
キーボードもJapaneseになる) ＞ *F10*

<span style="color:#e95420">Online Repositories</span> ＞ [Yes] ＞ 一覧はそのまま *F10*(「■」は日本語が出ないだけ)

<span style="color:#e95420">System Role</span> ＞ **Server** を *Space* で選ぶ ＞ *F10*

<span style="color:#e95420">Suggested Partitioning</span> ＞ **出ている案のまま進まない**。
「Delete partition /dev/sda6」のように、ほかのOSの区画を消す案になっている。  
[Expert Partitioner] ＞ **Start with Existing Partitions** ＞

1. `sda5`の行で [Edit...] ＞ 「Role」**Operating System** ＞ *F10* ＞ **Format device**・「Filesystem」**Ext4** ＞ **Mount device**・「Mount Point」**/** ＞ *F10*

2. `sda2`の行で [Edit...] ＞ 「Role」はそのまま ＞ **Do not format device** ＞ **Mount device**・「Mount Point」**/boot/efi** ＞ *F10*

3. *F10*(Accept) ＞ 「Changes to partitioning:」が「Format partition /dev/sda5 (14.00 GiB) for / with ext4」と「Mount partition /dev/sda2 (1.00 GiB) at /boot/efi」の**2行だけ**なのを確かめて *F10*

<span style="color:#e95420">Clock and Time Zone</span> ＞ Asia・Japan ＞ *F10*

<span style="color:#e95420">Local Users</span> ＞ `Yu Silic` ＞ 「Username」は「yu」と入っているので消して `usilic` ＞ パスワード2回 ＞ *F10*(短いと聞かれるが[Yes]で進める)

<span style="color:#e95420">Installation Settings</span> ＞ [Change...] ＞ **Booting...** ＞ 「Boot Loader」を「Systemd Boot」から **GRUB2 for EFI** に ＞ *F10* ＞ *F10*(Install)。
最後の確認だけはキーが違い、**[Install]が *F9***で、*F10* は戻る。

※U.shはGRUB2のメニューに起動の項目を書くので、Systemd Bootと「GRUB2 with BLS」では使えない。

#### Arch Linux(pacstrap)

ISOで起動すると、rootでログインした所(`root@archiso`)になる。
sshdは動いているので、パスワードを決めれば別のマシンから入れる:

```key
passwd
```

```key
ip -4 addr
```

別のマシンから *ssh root@<IP>* で入り、このページからコピペする。
始めの行が`arch`と出るのを確かめてから続ける(`sda6`の中身は消える):

```key
blkid -o value -s PARTLABEL /dev/sda6
```

```key
mkfs.ext4 /dev/sda6
mount /dev/sda6 /mnt
mount --mkdir /dev/sda2 /mnt/boot/efi
pacstrap -K /mnt base linux linux-firmware grub efibootmgr os-prober networkmanager openssh sudo
genfstab -U /mnt >> /mnt/etc/fstab
arch-chroot /mnt
```

入れたシステムの中(chroot)で:

```key
ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime
hwclock --systohc
sed -i 's/^#\(ja_JP.UTF-8\|en_US.UTF-8\)/\1/' /etc/locale.gen
locale-gen
echo LANG=ja_JP.UTF-8 > /etc/locale.conf
echo KEYMAP=jp106 > /etc/vconsole.conf
echo arch > /etc/hostname
useradd -m -G wheel -c 'Yu Silic' usilic
```

```key
passwd usilic
```

```key
echo '%wheel ALL=(ALL) ALL' > /etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel
systemctl enable NetworkManager sshd systemd-timesyncd
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=arch
grub-mkconfig -o /boot/grub/grub.cfg
exit
```

```key
umount -R /mnt
reboot
```

※`/mnt/boot/efi`にはp2をフォーマットせずにマウントする(ほかのOSのGRUBが入っている)。
入れた直後の`/`は2.1G。

#### Gentoo(バイナリのパッケージで)

U.shのrescueは作らず、usilicをビルドして使うだけ(U.shはGentooに対応していない)。
`getbinpkg`で配布元のビルド済みのパッケージを使うので、カーネルもデスクトップもほとんどコンパイルしない。
minimalのISO(`install-amd64-minimal-….iso`)で起動し、キーマップを聞かれたら *Enter*。
`livecd`のプロンプトで:

```key
passwd
```

```key
rc-service sshd start
ip -4 addr
```

別のマシンから *ssh root@<IP>* で入り、コピペする。
始めの行が`gentoo`と出るのを確かめてから続ける(`sda7`の中身は消える):

```key
blkid -o value -s PARTLABEL /dev/sda7
```

```key
mkfs.ext4 /dev/sda7
mkdir -p /mnt/gentoo; mount /dev/sda7 /mnt/gentoo; cd /mnt/gentoo
B=https://distfiles.gentoo.org/releases/amd64/autobuilds
P=$(curl -fsS $B/latest-stage3-amd64-systemd.txt | sed -n 's/^\([0-9TZ]*\/stage3-amd64-systemd-[^ ]*\.tar\.xz\) .*/\1/p' | head -1); F=${P##*/}
curl -fO $B/$P; curl -fsSO $B/$P.asc
gpg --import /usr/share/openpgp-keys/gentoo-release.asc
gpg --verify $F.asc $F
```

「Good signature」と出れば、展開して中へ入る:

```key
tar xpf $F --xattrs-include='*.*' --numeric-owner; rm -f $F $F.asc
mkdir -p boot/efi; mount /dev/sda2 boot/efi; cp -L /etc/resolv.conf etc/
for d in proc sys dev run; do mount --rbind /$d $d; mount --make-rslave $d; done
chroot . /bin/bash
```

入れたシステムの中(chroot)で:

```key
. /etc/profile
emerge-webrsync -q
getuto
mkdir -p /etc/portage/package.use
cat >> /etc/portage/make.conf <<'EOS'
FEATURES="${FEATURES} getbinpkg binpkg-request-signature"
GRUB_PLATFORMS="efi-64"
ACCEPT_LICENSE="*"
EOS
echo 'sys-kernel/installkernel grub dracut' > /etc/portage/package.use/installkernel
ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime
printf 'en_US.UTF-8 UTF-8\nja_JP.UTF-8 UTF-8\n' > /etc/locale.gen; locale-gen
echo LANG=ja_JP.UTF-8 > /etc/locale.conf
echo KEYMAP=jp106 > /etc/vconsole.conf
echo gentoo > /etc/hostname
echo "UUID=$(blkid -o value -s UUID /dev/sda7) / ext4 defaults,noatime 0 1" > /etc/fstab
echo "UUID=$(blkid -o value -s UUID /dev/sda2) /boot/efi vfat umask=0077 0 2" >> /etc/fstab
emerge -q --noreplace sys-boot/grub sys-boot/efibootmgr app-admin/sudo net-misc/networkmanager dev-vcs/git sys-kernel/linux-firmware
mkdir -p /boot/grub
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=gentoo
emerge -q sys-kernel/gentoo-kernel-bin
grub-mkconfig -o /boot/grub/grub.cfg
useradd -m -G wheel,video,audio -c 'Yu Silic' usilic
```

```key
passwd usilic
```

```key
mkdir -p -m 750 /etc/sudoers.d
echo '%wheel ALL=(ALL) ALL' > /etc/sudoers.d/wheel; chmod 440 /etc/sudoers.d/wheel
systemd-machine-id-setup
systemctl preset-all --preset-mode=enable-only
systemctl enable NetworkManager sshd systemd-timesyncd
exit
```

```key
cd /; sync; umount -R -l /mnt/gentoo; reboot
```

起動したら、別のマシンから *ssh `usilic`@<IP>* で入り、デスクトップ(Xfce)とusilicを入れる(15〜30分、310個ほどのほとんどがバイナリ。glibc等のコンパイルが混ざると長くなる):

```key
sudo -i
```

```key
eselect profile set default/linux/amd64/23.0/desktop/systemd
emerge -q -uDN @world media-libs/libsdl2 media-libs/sdl2-ttf x11-base/xorg-server xfce-base/xfce4-meta x11-misc/lightdm x11-terms/xfce4-terminal media-fonts/noto-cjk
echo 'XSESSION="Xfce4"' > /etc/env.d/90xsession; env-update
sed -i 's/^#*user-session=.*/user-session=xfce/' /etc/lightdm/lightdm.conf
systemctl enable lightdm; systemctl set-default graphical.target
rm -rf /var/cache/distfiles/* /var/cache/binhost/*
exit
```

ユーザーに戻って:

```key
printf '[Desktop]\nSession=xfce\n' > ~/.dmrc
mkdir -p ~/git; cd ~/git; git clone https://github.com/haa15030/usilic.git
cd usilic/src/cpp && make usilic && make install
```

```key
sudo reboot
```

※Gentooの`passwd`は、短いパスワードを断ることがある。  
※`user-session=xfce`等が無いと、ログインしてもすぐログイン画面に戻る(既定のセッションの`xsm`が入っていないため)。  
※usilicが使うもの(mg・7zip・mpv・IPAフォント)は、usilicの最初の起動が入れる。
全部入れて`/`は10Gのうち8.5G。
足りなくなったら *sudo rm -rf /var/cache/distfiles/\* /var/cache/binhost/\**。

#### Ubuntu 26.04 LTS(Server版のISO)

Desktop版ではなく**Server版**のISO(Desktop版は最小のインストールでもGNOMEが入る)。
Debianと同じ方(UEFIかBIOS)で起動して入れる。

※画面が黒いまま進まない(ログインの画面もインストーラも出ない)時は、<span style="color:#e95420">GNU GRUB</span>のメニューで *e* を押し、`linux`の行の`---`の前に` nomodeset`を足して *Ctrl+X*(または *F10*)で起動する(2026-12-29、RTX 3050のマシンでUbuntu 26.04のServer版とDebian 14(テスト版)のUSB)。

<span style="color:#e95420">GNU GRUB</span> ＞ **Try or Install Ubuntu Server**

<span style="color:#e95420">Welcome!</span> ＞ **English**

最初の画面は次のとおり(赤い帯の下に言語の一覧)。

```
Willkommen! Bienvenue! Welcome! Добро пожаловать! Welkom!

Use UP, DOWN and ENTER keys to select your language.

                    [ Asturianu
                    [ Bahasa Indonesia
                    [ Català
                    [ Deutsch
                    [ English
                    [ English (UK)
                    [ Español
                    [ Français
                    …(Ελληνικά等が続く)
```

※本体の画面の一覧には、日本語(と中国語)が無い。
インストーラ(subiquity)は、本体の画面(Linuxのコンソール)で表示できない言語を一覧から外し、それらはsshでつないだ時だけ出す(言語の一覧の`ssh:ja_JP.UTF-8:日本語`)。
右上の[Help] ＞ **Help on SSH access** に出る`ssh installer@<IP>`と20桁のパスワードで別のマシンからつなぐと日本語を選べるが、画面の文字は英語のままで(変わるのはキーボードの初期値がJapaneseになることくらい)、20桁のパスワードを打つのも手間がかかる。
そのため本体の画面で**English**を選んで進める(日本語の言語・時刻は2.のスクリプトかU.shが設定する)。

<span style="color:#e95420">Keyboard configuration</span> ＞ *Tab* で「Layout:」へ ＞ **Japanese** ＞  
「Variant:」＞ **Japanese** ＞ [Done]

<span style="color:#e95420">Choose the type of installation</span> ＞ **Ubuntu Server (minimized)** を *Space* で選ぶ ＞ [Done]  
(Debianの「SSH server」だけに近い。
削られたmanのページ等は、2.のスクリプトが`unminimize`で戻す)

<span style="color:#e95420">Network configuration</span> ＞ 「DHCPv4」のアドレスが出たら [Done]

<span style="color:#e95420">Proxy configuration</span> ＞ 「Proxy address:」(使わなければ空) ＞ [Done]

<span style="color:#e95420">Ubuntu archive mirror configuration</span> ＞ 「Mirror address:」`http://jp.archive.ubuntu.com/ubuntu/` ＞  
「... Reading package lists...」＞ [Done]

<span style="color:#e95420">Guided storage configuration</span> ＞ **Custom storage layout** ＞ [Done]
(初めは「Use an entire disk」に付いていて、**そのまま進むとほかのOSが全部消える**)

<span style="color:#e95420">Storage configuration</span> ＞ 「AVAILABLE DEVICES」のSSDそのものの行(区画の行ではなく、`/dev/sda`等とディスクの大きさの出ている行)で *Enter* ＞ **Use As Boot Device**(UEFIならp2をEFIシステム区画に、BIOSならp1を使ってMBRにUbuntuのGRUBを書く。
薄字で選べなくても、下の[Done]が選べればそのまま進めてよい。
[Done]も選べない時は、上の「区画を全部切る」の※) ＞  
p8の行を選んで *Enter* ＞ **Edit** ＞ 「Format:」**ext4** ＞ 「Mount:」**/** ＞ [Save] ＞ [Done]

※区画の名前(`ubuntu`等)は出ない。
p8は`partition 8  existing, unused  14.000G`のように番号と大きさで出る(2026-12-09)。  
※**[Done]はBoot Deviceと`/`の両方を決めるまで選べない**(何が足りないかは画面の上の方に出る)。
`/`だけ決めて[Done]が選べない時は、Use As Boot Deviceがまだ。
BIOSで起動した時は、Use As Boot Deviceが薄字のままでも、`/`を決めると[Done]が選べるようになることがある。
そのまま進めて、UbuntuのGRUBから起動できる(H67Mで確かめた)。

※Ubuntuのインストーラは同じSSDを画面の上と下の2か所に出し、下の方には区画が出ないことがある。
上の方には区画ごとに出る(記憶装置をたくさんつないだマシンでは見落としやすい)。
ほかの区画には触らない。

「FILE SYSTEM SUMMARY」が、`/`は**new ext4**、`/boot/efi`は**existing vfat**(フォーマットしない)なのを確かめる。

<span style="color:#e95420">Confirm destructive action</span> ＞ [Continue]

<span style="color:#e95420">Profile configuration</span> ＞ 「Your name:」`Yu Silic` ＞ 「Your servers name:」`HOST` ＞  
「Pick a username:」`usilic` ＞ 「Choose a password:」`U` ＞ 「Confirm your password:」`U` ＞ [Done]

<span style="color:#e95420">Upgrade to Ubuntu Pro</span>(LTSの時) ＞ **Skip for now** ＞ [Continue]

<span style="color:#e95420">SSH configuration</span> ＞ **Install OpenSSH server** を *Space* で選ぶ ＞  
**Allow password authentication over SSH** ＞ [Done]

<span style="color:#e95420">Featured server snaps</span> ＞ 何も選ばず [Done]

<span style="color:#e95420">Installing system</span> ...
(「installing kernel」のまま10分ほど進まないことがある。
新しいカーネルをミラーから取っているだけで、[View full log]で見える)

<span style="color:#e95420">Installation complete!</span> ＞ [Reboot Now] ＞  
「Please remove the installation medium, then press ENTER:」＞ USBメモリを抜いて *Enter*

※時刻はServer版では協定世界時のまま。
2.のスクリプトが日本(*timedatectl set-timezone Asia/Tokyo*)にする。

※作ったユーザーは最初からsudoできる(rootのパスワードは無い)。

※最初の`apt`の途中で「Failed to disable unit: Unit friendly-recovery.service does not exist」と出るのは害が無い(minimizedには無いサービスを止めようとしているだけ)。

起動メニューにDebianが出なければ、Ubuntuのrootで *grep -n OS_PROBER /etc/default/grub* し、`GRUB_DISABLE_OS_PROBER=false`の行が無ければ(先頭が「#」の行は、無いのと同じ):

```key
apt-get install -y os-prober && echo 'GRUB_DISABLE_OS_PROBER=false' >> /etc/default/grub && update-grub
```

※2.のスクリプト(U.shの`-u`)も、Ubuntuの`/etc/default/grub`を`GRUB_DISABLE_OS_PROBER=false`にする。

※DebianのカーネルをDebianで更新した後は、Ubuntuで *update-grub* する(UbuntuのGRUBのメニューのDebianの項目は、Ubuntuのos-proberが見た時のカーネルの名前を指しているため)。

※sshでログイン中にシステムを入れ直した場合は、ログインする側のマシンで *ssh-keygen -R <IP>* を実行する(ホスト鍵が変わるため)。

#### FreeBSDとSTRAGE

下の「FreeBSD」の1.で、p9に`zroot`、p10に`storage`(STRAGE)をZFSで作って入れる。

GRUBのメニューに「FreeBSD」を出す項目を、今のうちにUbuntuのrootで足しておく(FreeBSDを入れる前でもよい。
FreeBSDがある時だけメニューに出る。
UbuntuでU.shの`-u`を済ませていれば、もう入っているので要らない):

```key
grep -q 'label zroot' /etc/grub.d/40_custom || cat >> /etc/grub.d/40_custom <<'EOF'
if [ "$grub_platform" = "efi" ]; then
	insmod part_gpt
	insmod fat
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
EOF
```

```key
update-grub
```

U.shを使う時は、*. U -a* の一覧に`storage`が出る(空きは「?」、行の末尾に`STRAGE=/mnt/zfs`)ので、それを選ぶ(`storage/data`を`/mnt/zfs`にマウントする。
ZFSのモジュールは`-u`が入れる)。

※`40_custom`に足すのは、U.shの`GRUB_CUSTOM`のFreeBSDの部分と同じもの。
U.shの`-u`は`40_custom`を先頭の5行と`GRUB_CUSTOM`で書き直すので、`-u`をした後もこの項目は残る(二重にはならない)。
BIOSでは、DebianのGRUB(2.12)はFreeBSDのZFSを読めないので、UbuntuのGRUB(2.14)に足す(上の「Debianの`grub-pc`の更新で…」)。

#### rescue-USB(U.sh)も作る時

U.sh(`src/U.sh`)は、Debian・Ubuntu・Fedora・openSUSE・Archを土台に、RAMDISKで動くシステムとrescue-USBを作るスクリプト。
マニュアルは`src/U_.txt`(HELPと同じ書式。
*. f U* で`doc/U.epub`・`doc/U.1`になる)の「rescue-USB の作り方」。

**下の2.(setup-debian.sh)より前に**、入れたばかりの環境で、まずU.shを最初に1回実行する。
最初の実行が、その時のパッケージの一覧を土台(`/opt/DEBIAN.u`)として記録するので、2.でデスクトップ等を入れた後だと土台が大きくなりすぎて、`-u`の途中で「No space left on device」になる。
2.のsetup-debian.shは、`-u`が4GB-rescueの中で実行するので、ここでは行わない。

U.shを`/opt`に置く(どれか1つ):

```key
sudo apt-get install -y wget
```

(wgetは「標準システムユーティリティ」に入っている。
外して入れた時は無いので、先に入れる。
そのwgetは、U.shの最初の実行が外す(標準システムユーティリティが無い時だけ))

```key
sudo wget -O /opt/U.sh https://raw.githubusercontent.com/haa15030/usilic/HEAD/src/U.sh
```

(`HEAD`は既定のブランチ(今は`mpi-gui-fix`)。
`master`は古いままで`src/U.sh`が無く、「404 Not Found」になる)

別のマシンから送るなら、*scp ~/git/usilic/src/U.sh `usilic`@<IP>:/tmp/* の後で:

```key
sudo cp /tmp/U.sh /opt/U.sh
```

同じSSDのDebian(`debian`の区画)に既に置いてあれば、そこから写してもよい:

```key
sudo mount /dev/disk/by-partlabel/debian /mnt && sudo cp /mnt/opt/U.sh /opt/U.sh && sudo umount /mnt
```

続けて:

```key
sudo bash /opt/U.sh -u
```

`RAM-*-base`(4GB・8GB)と4GB-rescue(usilicも入る)までを、問い無しで作る。
カーネルはビルドせず、ディストリビューションのカーネルの`brd`モジュールでRAMDISKを作るので、STRAGEも要らない。
仮想マシン(4スレッド、2026-12-15)で、Debian 13が約9分、Ubuntu 26.04が約12分(ミラーが遅い時は約40分)、Fedora 45が約9分、openSUSE Tumbleweedが約13分、openSUSE Leap 16.1が約15分、Archが約7分。
`/`の使用は8〜12GB。
「To boot 〜, type 'reboot'.」と出て終わるので、*sudo reboot*でRAMDISKの4GB-rescueが起動する。
USBメモリへは、そのrescueの上で *. U -m sdX*(BIOSでもUEFIでも起動する)。

※最初の実行(`-u`を付けて始めた時も)は、パッケージの一覧を記録する前に、*apt-get full-upgrade*で最新にし、古い配布のカーネルを外す(インストーラは最新にしないので、後の更新で新しいカーネルが入って2つになり、zfs-dkmsが2つ分ビルドし、場所も取っていた)。
新しいカーネルが入った時は、最後に「Running 〜, newest 〜: reboot (into 〜) before '. U -u'.」と出る。
`-u`を付けて始めた時は、土台は一番新しいカーネルで作られているので、やり直さなくてよい(`-u`を付けずに始めた時は、*sudo reboot*で起動し直してから *. U -u*)。
動いているカーネルは外さないので、`-u`の始めと終わりでも、動いているものと一番新しいもの以外の配布のカーネルを外す(`apt-get autoremove`は1つ前のカーネルを残す決まりなので外れない)。
終わりでは`apt-get clean`もして、`/opt`の空きを作る。

※NVIDIAのGPUがあると、途中でnvidiaの組み立ての「Error! Bad return status for module build」「dpkg: パッケージ nvidia-open-kernel-dkms の処理中にエラーが発生しました」が出ることがあるが、止めずに待つ。
Debian 13の配布のカーネル(6.12.122)とnvidia(550.163.01)の食い違い(`pci_resize_resource`の引数の数)で、続けて「sed -i 〜/nv-pci.c (pci_resize_resource: 4 args)」と出て、U.shが直して組み立て直す(2026-12-29、Z390UD・RTX 3050で4GB-rescueのXfceまで確かめた)。
最初のエラーは直す前の1回目の組み立てのもので、**害は無い**(直した後の組み立てが通れば、`/opt/U.log_日付`にnvidiaの「not installed」「not built」は出ない)。
同じように、「dpkg: error processing package 〜 (--purge)」「〜 depends on 〜」も害は無い(`-u`がパッケージを記録(`/opt/BASE.u`)の状態へ戻す時、カーネルのヘッダ等が要するものを外そうとして、dpkgが外さずに残しただけ。
画面に「kept (needed by others)」と出る)。

※ログインした時の「235 packages can be upgraded. Run 'apt list --upgradable' to see them.」等は無視する(手で *apt upgrade* 等をしない。
土台を小さく保つため。
最新にするのは上のU.shの最初の実行)。

デスクトップを選んで入れて保存する(`-d`)・名前を付けて保存する(`-s`)・カーネルを自分でビルドする(`-k`)時は、先に *. U -a* でSTRAGE(`storage`)を選ぶ。
時間・容量の目安とほかのオプションは`src/U_.txt`。

※*sudo bash /opt/U.sh*は、`/usr/local/bin/U`(*. U 〜*の入口)を作る。
*. U 〜*が動かすのは、`/usr/local/lib/usilic-py`のPython版(`-u`が`~/git/usilic/src/python`から入れる。
入っていない時、または`/opt/U.opt`に`USH=sh`がある時は`/opt/U.sh`)。
そのため`-u`の後は、`/opt/U.sh`だけを新しくしても*. U 〜*は変わらない。
新しくする時は、Python版も入れ替える:

```key
cd ~/git/usilic && git pull && sudo cp -r src/python/ush.py src/python/usilic.py src/python/usilic /usr/local/lib/usilic-py/ && sudo cp src/U.sh /opt/U.sh
```

(シェル版に切り替えるには *. U 〜 -sh*、戻すには *. U 〜 -py*。
どちらも、2つ以上の引数の最後に付ける)

※STRAGEは、`-a`が`/etc/fstab`に`nofail`で書くので、DebianやUbuntuを普通に起動した時(NONE-KERNEL)にもマウントされる(項目1566より前に`-a`をした時は`noauto`のままなので、*. U -a*でSTRAGEを選び直す)。

※この方式で確かめたのは、Debian 13・14、Ubuntu 26.04・26.10、Fedora 45、openSUSE Tumbleweed・Leap 16.1、Arch(2026-12-14・15、仮想マシン)。
Gentoo・FreeBSDでは使えない。
メモリは8GB以上で行う。

### 2. 3.〜6.をスクリプトで進める

※rescue-USB(U.sh)も作る時は、これより前に上の「rescue-USB(U.sh)も作る時」を済ませる(その時は2.は行わない)。

インストーラが終わって再起動したら、別のマシンから *ssh `usilic`@<IP>* でつなぐ(IPはこのマシンで *ip -4 addr* の`inet`)。

*sudo -i* でrootになり(Debianでrootのパスワードを設定した時は *su -*):

```key
apt-get update && apt-get install -y git
```

```key
su usilic -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'
```

```key
sh ~usilic/git/usilic/tools/setup-debian.sh usilic
```

※`usilic`はインストーラで作ったユーザー名。
DebianかUbuntuかは`/etc/os-release`で見分ける。
GPUは`lspci`で見分ける(違う時は最後に`--gpu=nvidia`・`--gpu=amd`・`--gpu=intel`・`--gpu=none`)。
キーボードがjpならjp106にし、Caps LockとCtrlを入れ替える(入れ替えない時は`--noswapcaps`)。
途中で止まったら、同じコマンドをもう一度実行すれば続きから進む。
記録は`/var/log/usilic-setup.log`。

※終わったら *reboot* し、6.へ進む(NVIDIAの合成表示はスクリプトが切ってある)。

※U.shのRAMDISK(`?GB-base`)の上で実行した時は、そのまま*reboot*すると入れたものが消えて`?GB-base`に戻る。
先に *. U -s rescue* で保存する(`?GB-rescue.img`。既にあれば *. U -s rescue .* で上書き)。
最後に`--save`を付けると(`--save=名前`なら *. U -s 名前*)、スクリプトが保存まで行う。
記録(`/var/log/usilic-setup.log`)も、保存したイメージの中にだけ残る。

### 3.〜6.を手で進める

#### 3. パッケージ

rootで(Ubuntu Server (minimized)なら先に *unminimize* して *y*):

```key
apt-get update
```

```key
apt-get install -y git build-essential pkg-config libncurses-dev libsdl2-dev libsdl2-ttf-dev sudo bash xdg-utils python3 python3-venv pciutils locales man-db
```

```key
apt-get install -y xorg xfce4 xfce4-terminal xfce4-screenshooter lightdm lightdm-gtk-greeter dbus-x11 dbus-user-session fonts-ipafont fonts-noto-cjk fonts-dejavu
```

```key
apt-get install -y fcitx5 fcitx5-mozc fcitx5-config-qt fcitx5-frontend-gtk3 fcitx5-frontend-qt6
```

```key
apt-get install -y groff mg info p7zip-full w3m unzip
```

```key
apt-get install -y mpv pipewire pipewire-pulse pipewire-alsa wireplumber pavucontrol xfce4-pulseaudio-plugin
```

firefoxは、Debianは *apt-get install -y firefox-esr*、Ubuntuは *apt-get install -y firefox*(snapで入る)。

※`p7zip-full`が無い版では`7zip`。
`fcitx5-frontend-qt6`が無い版では`fcitx5-frontend-qt5`。

※SDL2は、パッケージのもので日本語入力(fcitx5)が使える(FreeBSDのようにビルドし直さない)。

#### 4. GPUのドライバ

| GPU | Debian 13 | Ubuntu |
|---|---|---|
| NVIDIA | non-freeを足して(下の※) *apt-get install -y linux-headers-amd64 firmware-misc-nonfree && apt-get install -y --no-install-recommends nvidia-driver*(下の※) | *apt-get install -y ubuntu-drivers-common && ubuntu-drivers install* |
| AMD | non-freeを足して *apt-get install -y firmware-amd-graphics* | 何もしない |
| Intel | non-freeを足して *apt-get install -y firmware-misc-nonfree* | 何もしない |

※Debianのnon-free: `/etc/apt/sources.list.d/debian.sources`の`Components:`の行を`Components: main contrib non-free non-free-firmware`にし(古い形の`/etc/apt/sources.list`なら各`deb`行の`main`の後ろを同じに)、*apt-get update*。

※Debianの`nvidia-driver`は推奨(`nvidia-persistenced`・`nvidia-settings`・CUDA・Vulkan等)を入れない。
推奨ごと入れると、RTX 3050・Debian 13の8GB-rescue(U.shのRAMDISK)で、Xが画面を調べる所で止まってlightdmが黒いままだった(2026-12-31。外すと出た)。
U.shの4GB-rescueも推奨無しで入れている。

※NVIDIAは、Xfceに初めてログインした後、端末で *xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s false*(合成表示を切る。
FreeBSDで画面が固まったことがある)。

#### 5. 日本語・起動・sudo・キーボード・usilic

rootで:

```key
sed -i 's/^# *\(ja_JP\.UTF-8 UTF-8\)/\1/' /etc/locale.gen && locale-gen
```

(Ubuntuは *locale-gen ja_JP.UTF-8*)

```key
update-locale LANG=ja_JP.UTF-8
```

(システム全体の言語。
インストーラをEnglishで進めた時は、これが無いとXfceのメニューもusilicのHELPも英語になる)

```key
timedatectl set-timezone Asia/Tokyo
```

```key
systemctl set-default graphical.target
```

```key
usermod -aG sudo,video,audio usilic
```

キーボードは`/etc/default/keyboard`を`XKBMODEL="jp106"`・`XKBLAYOUT="jp"`・`XKBOPTIONS="ctrl:swapcaps"`にする(XとコンソールとでCaps LockとCtrlを入れ替える。
入れ替えないなら`XKBOPTIONS=""`)。

ユーザーに戻って(*exit*):

```key
cat > ~/.xprofile <<'EOF'
export LANG=ja_JP.UTF-8
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
EOF
```

```key
echo 'PATH=$HOME/.local/bin:$PATH; export PATH' >> ~/.profile; echo 'PATH=$HOME/.local/bin:$PATH; export PATH' >> ~/.bashrc
```

※~/.bashrcにも足すのは、usilicのSHELLがbashをログインシェルとしてではなく起動し、~/.bashrcだけを読むため(FreeBSDの8.と同じ)。

```key
cd ~/git/usilic/src/cpp && make usilic && make install
```

※g++の無いホスト(U.shの-dで作ったデスクトップ等)へ入れる時は、ここで.debも作っておく(/usr/bin/usilic・/usr/lib/usilic/、2026-11-25)。
U.shの-d・-rは、DEBIAN区画の/optにあればこれをaptで入れる(依存のライブラリと、推奨のgroff・mpv等も)。

```key
cd ~/git/usilic/src/cpp && make deb && sudo cp build/usilic_*.deb /opt
```

※手で入れるなら *sudo apt install ./build/usilic_….deb* (dpkg -iでは依存が入らない)。
古い.debは/optから消しておく(U.shは一番新しいものを入れる)。

```key
sudo reboot
```

#### 6. 日本語入力・音声・usilicの起動

lightdmのログイン画面でログインし、Xfceに入る。

- アプリケーション ＞ 設定 ＞ Fcitx 5 の設定 で、「入力メソッド」にMozcがあることを確かめる(無ければ右の一覧のMozcを左へ移して「適用」。
  Englishで入れると無かった。
  スクリプトは`~/.config/fcitx5/profile`にMozcを入れてある)。
  「DBusがFcitxと接続できませんでした。
  Fcitxは動いていますか?」と出たら、Fcitx 5が自動で起動していない。
  その画面の「Fcitx 5 を実行する」でつながる。
  次から自動で起動するよう、端末で *mkdir -p ~/.config/autostart && cp /usr/share/applications/org.fcitx.Fcitx5.desktop ~/.config/autostart/*(スクリプトは済ませてある)。

- 音声: パネルに音量のアイコンが無ければ、パネルを右クリック ＞ パネル ＞ 新しいアイテムの追加 ＞ 「PulseAudio プラグイン」。
  出力先(マザーボードの内蔵・HDMI)は、そのアイコンかpavucontrol(アプリケーション ＞ マルチメディア ＞ PulseAudio 音量調節)で切り換える。
  再生中の音もそのまま付いてくる。

- アプリケーション ＞ アクセサリー ＞ usilic で起動する。

### BIOSとUEFIの両方で起動できるようにする

SSDを別の機械へつなぎ替える時のため、入れた方(UEFIかBIOS)でない方の起動も、Ubuntuから足しておける。
p1(biosboot)とp2(EFIシステム区画)は1.で作ってあるので、区画はそのまま。
Ubuntuのrootで:

**UEFIで入れた時に、BIOSの起動を足す**(2026-12-07、Z390UDの外付けSSDで確かめた):

```key
apt-get install -y grub-pc-bin && grub-install --target=i386-pc /dev/sda
```

「Installation finished. No error reported.」と出ればよい。
マザーボードの設定でCSMを有効にし、起動を確かめる。
`grub-pc`(パッケージ)ではなく`grub-pc-bin`なのは、`grub-pc`はUEFIの`grub-efi-amd64`と同時に入れられない(入れるとUEFI側が外れる)ため。
`grub-pc-bin`はBIOS用のファイルだけで、UEFIの方はそのまま。
その代わり、GRUBが更新されてもBIOS側は書き直されないので、GRUBの大きな更新の後はもう一度実行しておく(起動メニューの`/boot/grub/grub.cfg`は共用なので、カーネルの更新だけなら要らない)。

※BIOSで「起動できるディスクが無い」と言われたら、そのマザーボードは保護MBRの起動フラグを見ている: *parted /dev/sda disk_set pmbr_boot on*。
これでUEFIで起動しなくなる機械があるので、その時は`off`に戻す。

**BIOSで入れた時に、UEFIの起動を足す**。
`--removable`で`EFI/BOOT/BOOTX64.EFI`(機械に登録の無いディスクを起動する時の決まった場所)に置くので、他の機械につないでも起動できる。
`--no-nvram`で、機械の起動の設定(NVRAM)には触らない:

```key
apt-get install -y grub-efi-amd64-bin
```

```key
mkdir -p /mnt/esp && mount /dev/sda2 /mnt/esp
```

```key
grub-install --target=x86_64-efi --efi-directory=/mnt/esp --boot-directory=/boot --removable --no-nvram --no-uefi-secure-boot && umount /mnt/esp
```

(`/etc/fstab`には書かない。
`/boot/efi`にするとGRUBの更新がこちらを書き換えようとする)。
マザーボードの設定でCSMを無効にし、UEFIで起動を確かめる。
`grub-efi-amd64`(パッケージ)ではなく`grub-efi-amd64-bin`なのは、BIOSの`grub-pc`と同時に入れられないため。
GRUBの大きな更新の後は、`mount`と`grub-install`をもう一度実行しておく。
セキュアブートには対応しない(署名の無いGRUB)ので、UEFIの設定でセキュアブートを切っておく。

### 注意点(Linux)

- **音声**: 音声のサーバーはPipeWire(`pipewire-pulse`がPulseAudioの役)。
  マザーボードの内蔵もHDMIもALSAの装置として自動で並び、mpv・mplayerは何も設定しなくてもそこへ出す。
  FreeBSDのような`hw.snd.default_unit`やアプリごとの設定、audioグループは要らない(systemd-logindがログインした人に権限を渡す)。

- **HDMIが出力先に出ない**: 音源のカードの構成が「アナログ出力」だけになっている。
  pavucontrolの「設定」タブで、そのカードの構成を「Digital Stereo (HDMI) Output」等にする。
  NVIDIA・AMDのGPUのHDMIは、マザーボードの音源とは別のカードとして並ぶ。

- **NVIDIAとセキュアブート**: UEFIのセキュアブートが有効だと、DKMSでビルドしたNVIDIAのモジュールは署名を登録(MOK)するまで読み込まれない。
  インストールの途中か再起動の時に青い「Perform MOK management」の画面が出たら、「Enroll MOK」を選び、インストールの時に決めたパスワードを入れる。
  分からなければ、UEFIの設定でセキュアブートを切る。

- **Debianのインストーラで「Language:」にJapaneseが出ない**: 日本語は、文字だけの画面(VGA)では表示できず、フレームバッファ(VESA等)が要る言語に分けられている。
  インストーラはその画面で表示できる言語だけを一覧に出すので、VGAの画面ではJapaneseが一覧から消える。
  BIOSで起動したインストーラは画面のモードとして`vga=788`(16進で314、800x600)を求め、グラフィックのカードのBIOSにそのモードが無いと(RTX 3050等)「Undefined video mode number: 314」と聞いてくる。
  ここでVGAの行(0〜6、行数を増やした80x50等でも同じ)を選ぶか *Space* で進むと文字だけの画面になり、VESAの行を選ぶとフレームバッファになってJapaneseが出る。
  モードがある機械(H67Mの内蔵GPU等)では聞かれずにフレームバッファで始まる。
  Graphical installでも、VGAの行を選ぶとJapaneseは出ない。
  Graphical installは画面のモードによっては真っ暗のままになるので、テキストのInstallで進める(docs/CHANGES.md項目1549)。

- **インストーラをEnglishで進めた時**(Ubuntu等): メニューやusilicのHELPが英語になるのは、システムの言語(`/etc/default/locale`)が`en_US.UTF-8`のままだから。
  rootで *update-locale LANG=ja_JP.UTF-8* して、ログインし直す(スクリプトは済ませてある)。
  時刻は *timedatectl set-timezone Asia/Tokyo*。
  既にFcitx 5を一度起動していたら、Mozcは6.のとおり手で足す。

- **Ubuntuでホスト名(`mpi`等)が引けない**: Debianは`/etc/resolv.conf`にDHCPのドメイン(`domain …`)が入り、`ssh mpi`・`scp … mpi:`がルーターのDNSで`mpi.ドメイン`として引ける。
  UbuntuのServer版はsystemd-networkdがDHCPのドメインを使わない設定なので(`/etc/resolv.conf`が`nameserver 127.0.0.53`と`search .`)、IPアドレスを打つしかなかった。
  スクリプトは`/etc/systemd/networkd.conf.d/usilic.conf`に`[DHCPv4]`の`UseDomains=yes`を置く(再起動の後で`resolvectl domain`にドメインが出る)。
  手でするなら同じファイルを作って再起動。

- **小説のEPUB(`narou2epub`)で「ensurepip is not available」**: Debian・Ubuntuは、Pythonのvenvに`python3-venv`が要る(スクリプトは入れてある)。
  手で *sudo apt-get install python3-venv* した後は、そのままもう一度実行すればよい(作りかけのvenvは作り直す)。

- **Ubuntuのfirefox**: aptの`firefox`はsnapを入れる中継ぎのパッケージ。
  minimizedでsnapdが無い時は *apt-get install -y snapd* してから。

- **有線LANの片方(`enp5s0`等)が消えた**(2026-11-21、Z390 UDのRealtek RTL8125B): 前の日まで使えていたNICが、Linuxだけで`ip a`に出なくなった(dmesgにも何も無い)。
  同じマシンのWindows 11とFreeBSDでは見えていた。
  Windowsの高速スタートアップ(または休止)で終わると、NICが省電力の状態のまま残り、Linuxのドライバ(r8169)がそこから起こせないことがある。
  Windowsで *powercfg /h off* (管理者のコマンドプロンプト)して高速スタートアップを切り、Windowsから「再起動」ではなく「シャットダウン」してから電源を30秒ほど抜く。
  それでも戻らなければ、別のOS(Windows・FreeBSD等)を一度起動するとNICが初期化し直されて戻ることがある(今回はFreeBSDを起動した後、Linuxでも`Link is Up`になった。
  BIOSのFast Bootは元から無効だったので関係なかった)。

### ビルドだけ(デスクトップが既にある時)

```
sudo apt-get update
sudo apt-get install -y build-essential libncurses-dev pkg-config \
    libsdl2-dev libsdl2-ttf-dev git

git clone https://github.com/haa15030/usilic.git
cd usilic/src/cpp
make usilic
make test    # 任意(時間がかかる、上のmacOSの手順5参照)
```

## 仮想マシンで試す(Arch Linux)

本物のSSDに区画を切る前に、仮想マシンに入れて、使う量(`df -h /`)を見る手順。
2026-12-12に、Z390UDのWindows 11のVMware Workstationで、Arch Linuxを入れ、Xfce・usilicのビルドと最初の起動のインストールまで確かめた。
Fedora等の他の配布も、ディスク・ネットワークの設定は同じ。

### 1. 仮想マシンを作る

isoは、`archlinux.org/download`の「HTTP Direct Downloads」から国内のミラー(JAIST等)を選び、`iso/latest/`の`archlinux-YYYY.MM.01-x86_64.iso`を取る(同じ所の`sha256sums.txt`で確かめられる)。

新しい仮想マシンのウィザードで「後でOSをインストール」 ＞ ゲストOSは「Linux」の「その他のLinux 6.x カーネル 64ビット」 ＞ ディスク`20G`(事前に割り当てない) ＞ メモリ`8G`(ホストが少なければ4G) ＞ CD/DVDに取ったiso。

ネットワーク アダプタは**ブリッジ**(物理ネットワークに直接接続)にする。
仮想マシンがルーターからIPアドレスをもらってLANの1台になるので、本物の機械と同じく、別の機械からsshでつなげる。
NAT(初めの設定)だと、ホストからしかつなげない。

※ブリッジが使えない所(ブリッジを通さない一部のWi-Fi等)では、NATのまま、「仮想ネットワーク エディタ」のVMnet8の「NAT 設定」 ＞ 「ポート転送」で、ホストの2222を仮想マシンの22へ転送し、ホストのファイアウォールで受信のTCP 2222を許可して、 *ssh -p 2222 ユーザー名@ホストのアドレス* でつなぐ(仮想マシンのIPが変わったら転送も直す)。

※macOSのVMware Fusionは13以降を使う(8.5等の古い版は、macOS 11以降で「カーネル記号を取得できません」で起動しない)。

### 2. インストール(archinstall)

isoから起動するとrootのプロンプトになるので、メニュー式のインストーラを起動する:

```key
archinstall
```

- <span style="color:#0097a7">Locales</span>: <span style="color:#0097a7">Keyboard layout</span>を`jp106`。
  <span style="color:#0097a7">Locale language</span>は**en_US.UTF-8のまま**(コンソールは漢字を表示できないので、日本語は後でXfceの中だけにする)。

- <span style="color:#0097a7">Timezone</span>: `Asia/Tokyo`(既定はUTCで、Xfceの時計が9時間ずれる。後からなら *sudo timedatectl set-timezone Asia/Tokyo*)。

- <span style="color:#0097a7">Disk configuration</span>: ディスク全体を使い、ファイルシステムは**ext4**。

- <span style="color:#0097a7">Profile</span>: **Minimal**(Xfceは後で入れる)。

- <span style="color:#0097a7">Network configuration</span>: 「Copy ISO network configuration」かNetworkManager(選ばないと、入れた後にネットにつながらない)。

- <span style="color:#0097a7">Authentication</span> ＞ <span style="color:#0097a7">User account</span> ＞ 「Add a user」: ユーザーを作り、「Should … be a superuser (sudo)?」に*yes*。
  同じ所の<span style="color:#0097a7">Root password</span>も決めておく。

一番上の<span style="color:#0097a7">Archinstall language</span>はインストーラ自身の表示の言語で、Englishのままでよい。
入れ終わったら再起動する。

最低限の状態で`df -h /`は`2.0G`だった。

### 3. ssh

sshのサーバーは入っていないので、仮想マシンの画面で入れる:

```key
sudo pacman -S --needed openssh
sudo systemctl enable --now sshd
ip -4 a
```

`inet`のアドレスへ、別の機械から *ssh ユーザー名@アドレス* でつなぐ。
rootはパスワードではつなげない(Archの初めの設定)ので、作ったユーザーでつないで`sudo`を使う。

### 4. Xfce

```key
sudo pacman -Syu
sudo pacman -S --needed xorg-server xfce4 xfce4-terminal lightdm lightdm-gtk-greeter noto-fonts-cjk ttf-dejavu open-vm-tools gtkmm3
sudo systemctl enable lightdm vmtoolsd vmware-vmblock-fuse
sudo localectl --no-convert set-x11-keymap jp
```

`xfce4`はグループで、「Enter a selection (default=all)」はそのまま*Enter*。
`open-vm-tools`・`gtkmm3`は、画面の大きさの自動調整とホストとのコピー・貼り付けのため。

日本語のロケールを作る(`/etc/locale.gen`の`#ja_JP.UTF-8 UTF-8`の`#`を外す):

```key
sudo sed -i 's/^#ja_JP.UTF-8/ja_JP.UTF-8/' /etc/locale.gen
sudo locale-gen
echo 'export LANG=ja_JP.UTF-8' >> ~/.xprofile
sudo reboot
```

lightdmのログイン画面でログインし、Xfceに入る。
ここまでで`df -h /`は`3.5G`だった。

### 5. usilicのビルド

ビルドに要るものを入れる:

```key
sudo pacman -S --needed base-devel git pkgconf sdl2 sdl2_ttf
git clone https://github.com/haa15030/usilic.git ~/git/usilic
cd ~/git/usilic/src/cpp
make usilic
make install
```

最初の起動で、usilicが使うもの(groff・mg・texinfo・7zip・w3m・Noto CJK・IPAフォント等)が無ければ、 *sudo pacman -S --needed --noconfirm …* を自動で実行する(Fedoraでは *sudo dnf install -y --skip-unavailable …*、openSUSEでは *sudo zypper --non-interactive install …*、項目1574・1597)。
入れ終わって`df -h /`は`4.7G`だったので、本物のSSDの区画は10Gで足りる。

※Archはカーネルを更新すると古いものを置き換えるので、古いカーネルはたまらない。
代わりに`/var/cache/pacman/pkg`に取ってきたパッケージがたまるので、区画を小さくする時は時々 *sudo pacman -Sc*。

## FreeBSD(2026-11-05、16.0-CURRENT・RTX 3050でインストールから通しで確認)

Makefileは GNU make の書き方なので、FreeBSD標準の`make`ではなく`gmake`を使う。
コンパイラ(clang)とncursesはベースシステムにある。

順番は、インストーラ→パッケージ→GUI(X11・Xfce)→日本語入力→公開鍵の登録(非公開の間だけ)→ビルド。
GUIを先にするのは、公開鍵の登録にFreeBSD上のfirefoxを使えるようにするため。

手順(1〜10)の表記の区別:

- <span style="color:#0097a7">設定項目名</span>

- **選択対象のハイライト表示**

- `自分で決めてよい値`

- *キー入力*

- [Enterで選択]

- 「表示文字列」

NVIDIAのGPUを使う例で書いている。
AMD・Intelは「3. GPUのドライバ」の表を参照。

### 1. インストーラー

Linuxの1.で切った128GBのSSDの、p9(`fbsdroot`)に`zroot`、p10(`storage`)にSTRAGEのプール`storage`を、ZFSで作って入れる。
*zpool create*・*zfs create*のような長いコマンドを本体の画面で打ち続けるのは打ち間違いのもとなので、**インストーラにsshで入り、このページ(BUILD.html)からコピペする**。
2.以降も同じsshからコピペで進めるとよい(画面を写真に撮らずに、出力をそのまま貼れる)。

**Auto (ZFS)・Auto (UFS)は選ばない**(SSD全体を使ったり、BIOSの機械では先頭(MBR)をFreeBSDの起動の仕組みで書き換えたりして、UbuntuのGRUBが消える)。
<span style="color:#0097a7">Partitioning</span>を[Shell]にすれば、bsdinstallは区画にも起動の仕組みにも触らない。

1\. インストーラにsshで入れるようにする。
<span style="color:#0097a7">Welcome</span>で[Shell]を選び(またはどこかの[Shell]で):

```key
ifconfig -l
dhclient re0
mkdir /tmp/etc
cp -Rp /etc/ /tmp/etc
mount_nullfs /tmp/etc /etc
passwd
echo 'PermitRootLogin yes' >> /etc/ssh/sshd_config
service sshd onestart
ifconfig re0 | grep 'inet '
```

(`re0`は *ifconfig -l* に出た名前に。
`re0 rge0 lo0 ue0`のように出た時、`ue0`はUSBのイーサネットだが、つながらなかった(2026-12-09)ので、マザーボードの`re0`等を使う。
USBメモリの`/etc`は書き込めないので、`/tmp`に写して重ねる。
メモリの上だけなので再起動で消える)。
この時のキーボードはUS配列なので、JP106では`'`は「*:\**」のキー、`|`はShift+「*]}*」のキー、`_`はShift+「*-=*」のキー。
Macから *ssh root@IPアドレス*。
本体の画面は *exit* でインストーラに戻る。

※SSDをUSBのケース(RealtekのRTL9210等)でつないでいる時は、ここでUSBのquirkを足してケースを抜き差しする(下の「注意点」のRTL9210の所。
**ここからは再起動しない**、quirkが消える)。

2\. インストーラを進める。

<span style="color:#0097a7">Welcome</span> ＞ [Install]

<span style="color:#0097a7">Keymap Selection</span> ＞ 「Japanese 106」を *Space* で選ぶ ＞  
一番上の行 **>>> Continue with jp.kbd keymap** で [Select]  
(2行目の「->- Test default keymap」 は試し打ちだけ)

<span style="color:#0097a7">Set Hostname</span> ＞ `HOST` [OK]

<span style="color:#0097a7">Select Installation type</span> ＞ [Packages](16.0-CURRENTの時。
下の注意点を参照。
15.x等は[Distribution Sets]で、<span style="color:#0097a7">Distribution Select</span>は何も足さずに[OK])  
(「src」も選ぶ。
[Packages]では下の<span style="color:#0097a7">Select System Components</span>で選ぶ。
2.のスクリプトがportsからドライバを組み立てる時に要る。
下の[Shell]でstorageの`fbsd-src`を`/mnt/usr/src`につなぐので、そちらへ入る)

<span style="color:#0097a7">Network or Offline Installation</span> ＞ **Network** ＞ [OK]

<span style="color:#0097a7">Network Configuration</span> ＞ **re0 RTL8111**等(環境による。
上の *ifconfig -l* でつながったもの。
`ue0`は選ばない) ＞ [Auto] ＞  
<span style="color:#0097a7">Resolver Configuration</span> ＞ 「Search」は空白のまま *Enter*(「IPv4 DNS #1」にルーター等のアドレスが入っていること。
空のまま進むと名前が引けず、下の「Updating repositories failed」になる)

<span style="color:#0097a7">Partitioning</span> ＞ [Shell]。
*gpart show -l da1* と *ls /dev/gpt* で`fbsdroot`・`storage`が見えるのを確かめてから(USBの外付けSSDは`da1`等、内蔵のSATAのSSDは`ada0`、NVMeは`nda0`)、sshで下を貼る。
下のコマンドは区画を`/dev/gpt/fbsdroot`・`/dev/gpt/storage`(名前)で指すので、`da1`等の装置の名前は確かめたり書き換えたりしなくてよい:

```key
zpool create -f -o altroot=/mnt -o compatibility=openzfs-2.3-linux -O compress=lz4 -O atime=off -O mountpoint=none zroot /dev/gpt/fbsdroot
zfs create -o mountpoint=none zroot/ROOT
zfs create -o mountpoint=/ zroot/ROOT/default
zfs create -o mountpoint=/home zroot/home
zfs create -o mountpoint=/tmp -o setuid=off zroot/tmp
zfs create -o mountpoint=/var -o canmount=off zroot/var
zfs create zroot/var/log
zfs create zroot/var/tmp
zpool set bootfs=zroot/ROOT/default zroot
zpool create -f -o compatibility=openzfs-2.3-linux -O compress=lz4 -O atime=off -O mountpoint=legacy storage /dev/gpt/storage
zfs create storage/data
zfs create storage/fbsd-src
zfs create storage/fbsd-ports
zfs create storage/fbsd-obj
mkdir -p /mnt/boot/zfs
zpool set cachefile=/mnt/boot/zfs/zpool.cache zroot
mkdir -p /mnt/usr/src
mount -t zfs storage/fbsd-src /mnt/usr/src
: > /tmp/bsdinstall_etc/fstab
zfs list -o name,mountpoint
```

- `compatibility=openzfs-2.3-linux`は、Linux(とUbuntuのGRUB)からも読めるようにするため。
  **`zpool upgrade`はしない**(Linuxから読めなくなり、GRUBも読めなくなるかもしれない。
  `zpool status`が「使っていない機能がある」と言うのは放っておく)。

- `/usr/src`・`/usr/ports`・`/usr/obj`はstorageの方に置くので、zrootには作らない(nvidiaのドライバ等をportsから組み立てる時の場所も、10GのzrootではなくSTRAGEになる)。
  storageのデータセットは全部`mountpoint=legacy`で、マウントする場所をOSごとに決める(プールに書いたマウント先は、どのOSでも同じになってしまうため)。

- 前に作ったプールが残っていれば、*zpool create* の代わりに *zpool import -f -o altroot=/mnt zroot* で、*zfs create* は要らない。

本体の画面で *exit* すると、ダウンロードと展開に進む。

※*exit* しても「Updating repositories failed, try again?」と出て進まないことがある(2026-11-29)。
その時は[No]→「Installation of base system packages failed」→<span style="color:#0097a7">Abort</span>で[Restart]。
<span style="color:#0097a7">Keymap Selection</span>からやり直しになる。
<span style="color:#0097a7">Resolver Configuration</span>(Search・IPv6 DNS #1・#2)はEnterで通り、<span style="color:#0097a7">Partitioning</span>で再び[Shell]を選び、sshで下を貼ってから *exit* すると、<span style="color:#0097a7">Select System Components</span>に進む(作ったプールはそのまま残っている)。  
※<span style="color:#0097a7">Abort</span>(「An installation step has been aborted」)は、どこかの段階が失敗した時に出る。
[Exit]はインストーラを終えるだけ(`login:`に*root*で入り、*bsdinstall*で始め直せる)なので、[Restart]でよい。
[Restart]は再起動ではないので、sshはつながったままでよい。
<span style="color:#0097a7">Keymap Selection</span>に戻るので、<span style="color:#0097a7">Partitioning</span>で[Shell]を選び、**`/mnt`にzrootがつながっているかを確かめてから** *exit* する。
何もせず *exit* すると、`/mnt`がUSBメモリの書き込めない`/mnt`のままのことがあり、`/tmp/bsdinstall_log`に「mount: /mnt/dev: No such file or directory」「mkdir: /mnt/usr: Read-only file system」と出て、また<span style="color:#0097a7">Abort</span>になって同じ所を回る(2026-12-09):

```key
ls /dev/gpt
zpool list zroot || zpool import -f -o altroot=/mnt zroot
zpool list storage || zpool import -f storage
zfs mount -a
zpool set cachefile=/mnt/boot/zfs/zpool.cache zroot
mkdir -p /mnt/usr/src
mount -t zfs storage/fbsd-src /mnt/usr/src
: > /tmp/bsdinstall_etc/fstab
df -h /mnt /mnt/usr/src
```

(Abortの後はプールが外れて(exportされて)いて、*zpool list* が「no pools available」と言うことがある(2026-12-09)。
その時は2・3行目が*zpool import*でつなぎ直す。
2・3行目が「no such pool available」と言う時は、プールがまだ作られていない(*zpool import -d /dev/gpt* でも何も出ない)ので、上の *zpool create* から貼り直す。
*zpool import -d /dev/gpt* に、`UNAVAIL`・`invalid label`のプール(`storage`の中が`gpt/fbsdroot`のように名前と区画が食い違うもの)が出るのは、区画を切り直す前のプールの残りで、つなげない。
*zpool labelclear -f /dev/gpt/fbsdroot* と *zpool labelclear -f /dev/gpt/storage* で消してから *zpool create* する(2026-12-09)。
*ls /dev/gpt* に`fbsdroot`・`storage`が無ければ、SSDがUSBから落ちている(*dmesg | tail* に`disconnected`。
下の「注意点」のRTL9210のquirkを足して挿し直す)。
*df* で`/mnt`が`zroot/ROOT/default`、`/mnt/usr/src`が`storage/fbsd-src`になっていればよい。
既にマウントされていると *mount* が「busy」等と言うが、そのままでよい)  
※「Updating repositories failed, try again?」で、`/tmp/bsdinstall_log`に「Transient resolver failure」と出て、*cat /etc/resolv.conf* が空の時は、名前が引けていない([Restart]の後の<span style="color:#0097a7">Resolver Configuration</span>でDNSが空になった時、2026-12-09)。
[No]は押さずに、sshで *printf 'nameserver 192.168.3.1\\nnameserver 8.8.8.8\\n' > /etc/resolv.conf*(`192.168.3.1`はルーター。
*dhclient re0* の「DHCPACK from」のアドレス。
*dhclient* をし直しても`resolv.conf`は書かれなかった)。
`/etc/resolv.conf`は`/tmp/bsdinstall_etc/resolv.conf`(入れた先の`/etc/resolv.conf`になる)を指しているので、写さなくてよい。
*fetch -o /dev/null https://pkg.freebsd.org/* が通ってから[Yes]。  
※<span style="color:#0097a7">Abort</span>の理由は、sshで *tail -40 /tmp/bsdinstall_log* を見ると分かる。
上のほか、ネットにつながっていない(<span style="color:#0097a7">Network Configuration</span>で`ue0`等のつながらないNICを選んだ等)こともある。
sshの方で *ping -c 3 pkg.freebsd.org* を試し、つながらなければ[Restart]の後の<span style="color:#0097a7">Network Configuration</span>でつながるNIC(`re0`等)を選び直す(2026-12-09)。

<span style="color:#0097a7">Select System Components</span>([Packages]の時) ＞ **src** も *Space* で印を付ける ＞ [OK](2.のスクリプトがportsからドライバを組み立てる時に要る。
`/mnt/usr/src`につないだ`storage/fbsd-src`へ入る)

<span style="color:#0097a7">Mirror Selection</span>([Packages]の時は出ない) ＞ **http://download.freebsd.org Main Site** ＞ [OK]

<span style="color:#0097a7">Fetching Distribution</span> ...

<span style="color:#0097a7">Archive Extraction</span> ...

<span style="color:#0097a7">Set root password</span> ＞ Password ＞ Repeat password ＞ [OK]

<span style="color:#0097a7">Time Zone Selector</span> ＞ **5  Asia** ＞ **20 Japan** ＞ [OK] ＞  
<span style="color:#0097a7">Confirmation</span> ＞ [Yes]

<span style="color:#0097a7">Time & Date</span> ＞ [Set Date] (合ってれば [Skip]) ＞  
[Set Time] (合ってれば [Skip])

<span style="color:#0097a7">System Configuration</span> ＞ [OK]

<span style="color:#0097a7">System Hardening</span> ＞ [OK]

<span style="color:#0097a7">FreeBSD firmware installation</span> ...

<span style="color:#0097a7">Add User Accounts</span> ＞ [Yes]

```
「FreeBSD Installer
========================
Add Users」
```

Username: `usilic` ＞  
Full name: `Yu Silic` ＞  
Uid: (Leave empty for default): ＞  
Login group [usilic]: ＞  
Login group is usilic Invite usilic into other groups? [] : *wheel video operator audio*  
Login class [default]: ＞  
Shell (sh csh tcsh nologin) [sh]: ＞  
Home directory [/home/usilic] ＞  
Home directory permissions (Leave empty for default): ＞  
Enable ZFS encryption? (yes/no) [no] ＞  
Use password-based authentication? [yes]: ＞  
Use an empty password? (yes/no) [no]: ＞  
Use a random password? (yes/no) [no]: ＞  
Enter password: `U`  
Enter password again: `U`  
Lock out the account after creation? [no]: ＞

```
「Username    : usilic
  Password    : *****
  Full Name   : Yu Silic
  Uid         : 1001
  ZFS dataset : zroot/home/usilic
  Class       :
  Groups      : usilic wheel video operator audio
  Home        : /home/usilic
  Home Mode   :
  Shell       : /bin/sh
  Locked      : no」
```

OK? (yes/no) [yes]: ＞  
adduser: INFO: Successfully added (usilic) to the user database.  
Add another user? (yes/no) [no]:

<span style="color:#0097a7">Final Configuration</span> ＞  
**Finish Apply configuration and exit installer** ＞ [Select]

3\. <span style="color:#0097a7">Final Configuration</span> ＞ [Finish] ＞ <span style="color:#0097a7">Manual Configuration</span>が出たら、まだ答えずに、sshで:

```key
echo 'zfs_load="YES"' >> /mnt/boot/loader.conf
sysrc -R /mnt zfs_enable=YES
mkdir -p /tmp/efi
mount -t msdosfs /dev/msdosfs/EFI /tmp/efi
mkdir -p /tmp/efi/EFI/freebsd
cp /mnt/boot/loader.efi /tmp/efi/EFI/freebsd/loader.efi
efibootmgr -a -c -l /tmp/efi/EFI/freebsd/loader.efi -L FreeBSD
umount /tmp/efi
```

SSDをUSBのケース(RealtekのRTL9210等)でつないでいる時は、続けてsshで:

```key
cat >> /mnt/boot/loader.conf <<'EOF'
kern.cam.boot_delay="10000"
hw.usb.quirk.0="0x0bda 0x9210 0 0xffff UQ_MSC_NO_SYNC_CACHE"
hw.usb.quirk.1="0x0bda 0x9210 1 0xffff UQ_MSC_NO_TEST_UNIT_READY"
hw.usb.quirk.2="0x0bda 0x9210 2 0xffff UQ_MSC_NO_PREVENT_ALLOW"
hw.usb.quirk.3="0x0bda 0x9210 3 0xffff UQ_MSC_NO_START_STOP"
EOF
```

書けたかを確かめる:

```key
cat /mnt/boot/loader.conf
sysrc -R /mnt zfs_enable
```

`zfs_load="YES"`(USBの時はその下に5行)と`zfs_enable: YES`が出ればよい。
本体の画面で<span style="color:#0097a7">Manual Configuration</span> ＞ [No] ＞ <span style="color:#0097a7">Complete</span> ＞ [Reboot]。

3.の解説:

- [Finish]は`/etc/rc.conf`と`/boot/loader.conf`を書き直すので、それより前に書いた分は消える。
  そのため[Finish]の後、<span style="color:#0097a7">Manual Configuration</span>が出ている間に書く。

- sshで入っているのはインストーラ自身(USBメモリのシステム)で、入れたシステムは`/mnt`の下にある。
  そのため`/mnt`・`-R /mnt`を付ける。
  外すとインストーラの方に書いてしまい、入れたシステムには残らない。
  逆に、本体の画面で<span style="color:#0097a7">Manual Configuration</span>に[Yes]と答えて書く時は、そこは入れたシステムの中なので`/mnt`と`-R /mnt`を外す。

- `loader.efi`をEFIシステム区画(p2)へ写すのは、UEFIで起動するため。
  `/dev/msdosfs/EFI`は、1.の`mkfs.vfat -n EFI`で付けたFATの名前。
  区画の名前の`/dev/gpt/EFI`は、Fedora等のインストーラが`EFI System Partition`に書き換えるので使わない(2026-12-15)。
  BIOSだけの機械でも、UEFIの機械につなぎ替えた時のために写しておく。
  `efibootmgr`は、ファームウェアの起動メニューにFreeBSDを足す(次の起動はFreeBSDになる。
  BIOSで起動している時は失敗するだけで、害は無い)。

- `kern.cam.boot_delay`は、USBのディスクが見えるまで待つため。
  quirkの4行は、ケースがUSBから落ちないようにするため(下の「注意点」のRTL9210の所。
  `0x0bda 0x9210`はRTL9210の番号で、別のケースなら *usbconfig* で調べた番号に)。

※入れたシステムが起動した後、インストーラに入ったのと同じMacからsshすると「WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!」で入れない(IPアドレスが同じでも、インストーラと入れたシステムとでホスト鍵が違うため)。
Macで *ssh-keygen -R IPアドレス* を実行してから入り直す(初めの「Are you sure you want to continue connecting」は *yes*)。

4\. FreeBSDを起動する。
GRUBのメニューの「FreeBSD」は、Linuxの章の「FreeBSDとSTRAGE」で`40_custom`に足した項目(BIOSで起動した時は`zroot`というラベルのZFSのプールがあれば`/boot/loader`を、UEFIで起動した時は`/EFI/freebsd/loader.efi`があればそれを起動する)。
まだ足していない時は、UbuntuのGRUBのメニューで *c* を押し、コマンド行で:

BIOSの時(2026-12-07、Z390UDのCSMで確かめた):

```key
insmod part_gpt
insmod zfs
search --no-floppy --set=root --label zroot
kfreebsd /ROOT/default/@/boot/loader
boot
```

UEFIの時:

```key
search --no-floppy --set=root --file /EFI/freebsd/loader.efi
chainloader /EFI/freebsd/loader.efi
boot
```

(GRUBのキーはUS配列。
JP106では`_`はShift+「-」、`=`は「^」のキー、`@`はShift+「2」。
`/ROOT/default/@/boot/loader`は、GRUBでの「データセット`zroot/ROOT/default`の中の`/boot/loader`」の書き方)。
FreeBSDの起動メニュー(Beastie)が出て起動すればよい。

※UEFIでは、ファームウェアの起動メニュー(Gigabyteなら *F12*)にもFreeBSDが出る(3.の`efibootmgr`)。
別の機械へつなぎ替えた時等、出ない時は足し直す。
`EFI/freebsd`を写しただけでは出ない(メニューに出るのはNVRAMに登録した項目と各ディスクの`\EFI\BOOT\BOOTX64.EFI`だけ)ので、UEFIで起動したFreeBSDのrootで *mkdir -p /boot/efi && mount -t msdosfs /dev/msdosfs/EFI /boot/efi && efibootmgr -a -c -l /boot/efi/EFI/freebsd/loader.efi -L FreeBSD && efibootmgr -v && umount /boot/efi*(Z390UDで確かめた)。

起動したら、rootで *zfs list -o name,mounted -r zroot* で`/home`等がマウントされているかを確かめ、storageをつなぐ。
Linuxがstorageを読み込んだまま終わってもFreeBSDの起動が止まらないよう、fstabは`noauto`にして、起動の最後に`-f`で読み込む:

```key
mkdir -p /usr/src /usr/ports /usr/obj /storage
cat >> /etc/fstab <<'EOF'
storage/fbsd-src    /usr/src    zfs  rw,noauto  0 0
storage/fbsd-ports  /usr/ports  zfs  rw,noauto  0 0
storage/fbsd-obj    /usr/obj    zfs  rw,noauto  0 0
storage/data        /storage    zfs  rw,noauto  0 0
EOF
cat >> /etc/rc.local <<'EOF'
zpool list storage > /dev/null 2>&1 || zpool import -f -N storage
for m in /usr/src /usr/ports /usr/obj /storage; do mount $m; done
EOF
sh /etc/rc.local
df -h /usr/src /storage
```

### 2.〜8.をスクリプトで進める(2026-11-07)

2.〜8.(9.の日本語入力の設定とusilicの起動の前まで)は、`tools/setup-freebsd.sh`で一度に実行できる。
インストーラが終わって再起動し、rootでログインした所(**別のマシンからsshでつなぎ、このページからコピペするのがよい**。
本体の画面で打つより間違えず、出力もそのまま貼れる。
インストーラの[Add User Accounts]で作ったユーザーでsshし、*su -* でrootに)で:

```key
env IGNORE_OSVERSION=yes pkg bootstrap -y && env IGNORE_OSVERSION=yes pkg install -y git
```

※`env IGNORE_OSVERSION=yes`は、CURRENTでpkgのパッケージが今のシステムより新しい版向け(例: `package: 1600030`・`running userland: 1600029`)の時に、「Newer FreeBSD version for package pkg」で止まって*Ignore the mismatch and continue? [y/N]*と聞かれるのを省くため(-yを付けても聞かれる)。
付けずに聞かれたら*y*でよい。
スクリプトの中も同じにしてある。

```key
su usilic -c 'git clone https://github.com/haa15030/usilic.git ~/git/usilic'
```

```key
sh ~usilic/git/usilic/tools/setup-freebsd.sh usilic
```

※`usilic`はインストーラで作ったユーザー名。
GPUは`pciconf -l`で見分ける(NVIDIA・AMD・Intel)。
違う時やAMDのHD 7000番台以前は、最後に`--gpu=nvidia`・`--gpu=amd`・`--gpu=radeon`・`--gpu=intel`を足す。
コンソールのキーマップがjpならXのキーボードもjp106にし、Caps LockとCtrlを入れ替える(入れ替えない時は`--noswapcaps`を足す)。
後から切り替えるには、rootで`/usr/local/etc/X11/xorg.conf.d/keyboard.conf`の *Option "XkbOptions" "ctrl:swapcaps"* の行を消す(入れ替えに戻す時は`EndSection`の前にその行を足す)。
ログインし直すと変わる(スクリプトを実行し直しても、keyboard.confが既にあれば変わらない)。
USキーボード等でkeyboard.confが無い時は、後の4.の手順でXkbModel・XkbLayoutの2行を省いて作る。

※`kldload`がカーネルとの版のずれで失敗したら(下の注意点)、/usr/srcに合わせてportsからドライバをビルドし、`pkg lock`する。
ドライバが読むファームウェア(RX580なら`gpu-firmware-amd-kmod-polaris10`)の版のずれも*dmesg*で見つけて同じようにする(この時は最後に「必ず reboot」と出る)。
NVIDIAは、portsでビルドしたカーネルモジュール(`nvidia-kmod`)がpkgのドライバ本体(`nvidia-driver`)より新しい版になることがある。
版がずれているとXが`NVRM: API mismatch`で起動しないので、その時は`nvidia-driver`も同じportsからビルドしてlockする。
SDL2のportsからのビルドもあるので、時間がかかる。
途中で止まったら、同じコマンドをもう一度実行すれば、済んだ所を飛ばして続きから進む。
記録は`/var/log/usilic-setup.log`。

※最初の起動で入れるgroff・mg・texinfo・7-zip・w3mも、ここで入れる。

※終わったら *reboot* し、9.・10.へ進む。

以下は、スクリプトを使わずに手で進める場合の手順。

### 2. パッケージ

```
「FreeBSD/amd64 (HOST) (ttyv0)
 login: 」
```

※ここから先は、別のマシン(Mac等)からsshでつなぐと、この手順書のコマンドをブラウザからコピー&ペーストでき、打ち間違いを避けられる。
作ったユーザーでログインして *ifconfig | grep broadcast* を実行し、「inet」の次の値(例: `192.168.1.23`)がこのマシンのIPアドレス。
別のマシンの端末で *ssh `usilic`@<IP>* とつなぎ、以降はそこで続ける(sshdはインストーラのSystem Configurationで既定で有効。
無効なら、このマシンのrootで *sysrc sshd_enable=YES; service sshd start*)。

```key
su -
```

*pkg bootstrap* ＞ *y*

※*Newer FreeBSD version for package pkg*(`package: 1600030`・`running userland: 1600029`等)の後に*Ignore the mismatch and continue? [y/N]*と聞かれたら*y*。
この後のpkgでも同じことを聞かれたら*y*(省くには、先に *export IGNORE_OSVERSION=yes* しておく)。

```key
pkg update
```

*pkg install git gmake pkgconf sudo bash sdl2 sdl2_ttf xfce4-screenshooter-plugin firefox xdg-utils python3* ＞ *y*

※firefoxの最後に長いメッセージ(boost・gcc14・libjxl・firefoxの未対応機能等)が出るが、対応が要るものは無い。

*pkg install xorg xfce lightdm lightdm-gtk-greeter ja-font-ipa dejavu noto-jp fcitx5 fcitx5-configtool fcitx5-gtk3 fcitx5-qt6 ja-fcitx5-mozc* ＞ *y*

*pkg install mpv pulseaudio pavucontrol xfce4-pulseaudio-plugin dsbmixer* ＞ *y*

※動画・音声のプレーヤー(mpv、macOSのIINAの元になったもの)と、音声(pulseaudio、Xfceのパネルの音量のプラグインと、出力先・音量を選ぶpavucontrol、FreeBSDの既定の装置と音量を見るdsbmixer)。
パッケージのmpvはOSSにだけ出すので、mpvの出力先は既定の装置で決まる(下の注意点の「音声」)。

```key
sysrc dbus_enable=YES lightdm_enable=YES
```

```key
sysrc -f /boot/loader.conf snd_hda_load=YES snd_uaudio_load=YES
```

※サウンドカードのドライバ(snd_hdaはマザーボードの音声とHDMI、snd_uaudioはUSBの音声)を起動時に読み込む。

### 3. GPUのドライバ

| GPU | ドライバ | 起動時に読み込む | ファームウェア | 他に |
|---|---|---|---|---|
| NVIDIA | *pkg install nvidia-driver nvidia-xconfig* | *sysrc kld_list+=nvidia-modeset* | ドライバに同梱(インストーラには出ない) | *nvidia-xconfig* で`/etc/X11/xorg.conf`を作る |
| AMD(Radeon) | *pkg install drm-kmod* | *sysrc kld_list+=amdgpu*(HD 7000番台以前はradeonkms) | インストーラが自動で選ぶ(RX580ならgpu-firmware-amd-kmod-polaris10)。漏れたら *fwget* | Xorgの設定は不要(modesetting)。RX580で確認(2026-11-01) |
| Intel内蔵 | *pkg install drm-kmod* | *sysrc kld_list+=i915kms* | 同上(`gpu-firmware-intel-kmod-*`) | 同上。i5-7500(Kaby Lake)で確認(2026-11-07、下の※のビルドが要った) |

表の「ドライバ」と「起動時に読み込む」のコマンドを実行する(*sysrc* を忘れると再起動の後で画面が出ない)。

*kldload nvidia-modeset*(AMDはamdgpu、Intelはi915kms)を実行し、メッセージが何も出ないことを確かめる。

※AMD・Intelで *kldload* が失敗し、*dmesg | tail* に「depends on kernel - not available or version mismatch」と出たら、pkgのドライバが今のカーネルより新しいCURRENT向けにビルドされている(*sysctl -n kern.osreldate* がカーネル、*pkg info -d drm-kmod* の`drm-612-kmod-…1600030`等の末尾がドライバの版)。
/usr/srcの版(*grep '^#define __FreeBSD_version' /usr/src/sys/sys/param.h*)がカーネルと同じなら、5.の *git clone* でportsを取ってから、*pkg info -d drm-kmod* に出たポートをビルドし直す(i5-7500では文字は細かくならなかったが、*ls /dev/dri* に`card0`があればよい)。

```key
cd /usr/ports/graphics/drm-612-kmod
```

```key
make install-missing-packages
```

```key
make BATCH=yes reinstall clean
```

```key
pkg lock -y drm-612-kmod
```

※ロックすると *pkg upgrade* でpkg版に戻らない。
カーネルを更新した時は *pkg unlock -y drm-612-kmod* で解除し、ビルドし直す。

NVIDIAの場合は、続けて *nvidia-xconfig* を実行する。

### 4. sudoとキーボード

```key
echo '%wheel ALL=(ALL:ALL) ALL' > /usr/local/etc/sudoers.d/wheel
```

```key
chmod 440 /usr/local/etc/sudoers.d/wheel
```

```key
mkdir -p /usr/local/etc/X11/xorg.conf.d
```

```key
cat > /usr/local/etc/X11/xorg.conf.d/keyboard.conf <<'EOF'
Section "InputClass"
Identifier "keyboard"
MatchIsKeyboard "on"
Option "XkbModel" "jp106"
Option "XkbLayout" "jp"
Option "XkbOptions" "ctrl:swapcaps"
EndSection
EOF
```

※XkbOptionsの行はCaps LockとCtrlを入れ替える設定。
要らなければ省く。

### 5. 日本語入力に対応したSDL2

パッケージのSDL2はfcitxに対応していないので、-gで日本語を入力できるようportsからビルドする。
時間と数GBの空きが要る。

```key
git clone --depth 1 https://git.FreeBSD.org/ports.git /usr/ports
```

```key
echo 'devel_sdl20_SET+=DBUS FCITX' >> /etc/make.conf
```

```key
cd /usr/ports/devel/sdl20
```

```key
make install-missing-packages
```

```key
make BATCH=yes reinstall clean
```

*pkg query '%Ok=%Ov' sdl2 | grep -E 'DBUS|FCITX'*(DBUS=on、FCITX=on と出ることを確かめる)

```key
pkg lock -y sdl2
```

※ロックすると *pkg upgrade* でパッケージ版に戻らない。
sdl2を更新する時は *pkg unlock -y sdl2* で解除し、この節の *cd* 以降をやり直す。

### 6. 日本語の環境を設定して再起動

rootからユーザーへ戻る。

```key
exit
```

```key
cat > ~/.xprofile <<'EOF'
export LANG=ja_JP.UTF-8
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
EOF
```

```key
sudo reboot
```

### 7. Xfceの最初の設定と公開鍵の登録

xfceにログインし、画面最下行左から2番目の「$_」アイコン(Terminal)をクリックする。

NVIDIAの場合は、ウィンドウの合成表示を切る(有効のままだと画面が固まることがある)。

```key
xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s false
```

鍵を作って、公開鍵を表示する。

*ssh-keygen -t ed25519* ＞ shプロンプトに戻るまでは *Enter* のみ

*cat ~/.ssh/id_ed25519.pub*(折り返し無しでコピーする)

firefoxで *https://github.com/settings/keys* へアクセスし、GitHubのアカウントでログインする。
アカウントが無ければ作成する。

New SSH key をクリック

Title ＞ `任意`

Key type ＞ そのまま

Key ＞ 先ほどコピーした公開鍵をペースト

Authentication keys の欄に、Titleの公開鍵が登録されていることを確かめる。

※リポジトリが非公開の間だけ必要な手順。

### 8. usilicのビルド

Terminalで実行する。

*ssh -T git@github.com* ＞ 初回は *yes*(Hi ...! と出ればよい)

```key
mkdir git
```

```key
cd git
```

```key
git clone https://github.com/haa15030/usilic.git
```

```key
cd usilic/src/cpp
```

```key
gmake usilic && gmake install
```

```key
echo 'PATH=$HOME/.local/bin:$PATH; export PATH' >> ~/.profile
```

```key
. ~/.profile
```

```key
echo 'PATH=$HOME/.local/bin:$PATH; export PATH' >> ~/.bashrc
```

※~/.local/binは既定のPATHに無いので追加する。
~/.profileはsshでつないだ時(ログインシェル)に読まれる。
usilicのSHELL(機能限定SHELLも)はbashをログインシェルとしてではなく起動するので、~/.bashrcだけを読む(~/.bashrcに無いと、SHELLで`usilic .`等が見つからない。
2026-11-07)。

※この時やログインの度に英語の小ネタが毎回違う内容で出るのは、既定の~/.profileの最後の fortune freebsd-tips(FreeBSDの使い方のヒントをランダムに1つ表示する)。
エラーではない。
要らなければその行の先頭に#。
freebsd-tipsは英語だけで、日本語版は無い。

※bashをログインシェルにするなら *chsh -s /usr/local/bin/bash*。
bashは~/.bash_profileがあれば~/.profileを読まないので、その時だけ次も実行する。

```key
echo 'PATH=$HOME/.local/bin:$PATH; export PATH' >> ~/.bash_profile
```

### 9. 日本語入力の設定

アプリケーション ＞ 設定 ＞ Fcitx5 設定

「入力メソッド」に Mozc があることを確かめる。
無ければ追加して「適用」。
一覧に出なければ「現在の言語のみ表示」のチェックを外す。 ＞ 「閉じる」

### 10. usilicの起動

スクリプトで進めた時は、Xfceにログインするとusilicが自動で開く(`~/.config/autostart/usilic.desktop`。
止めるならこれを消す)。
手で進めた時や閉じた後は、アプリケーション ＞ アクセサリー ＞ usilic をクリックする。
手で自動で開くようにするなら:

```key
mkdir -p ~/.config/autostart && cp ~/.local/share/applications/usilic.desktop ~/.config/autostart/
```

※アクセサリーにusilicが無い時だけ、XfceのTerminalでパネルを再起動してから選ぶ(ログインした後で *gmake install* したusilicがメニューに出ないことがある。
2026-11-07のi5-7500では再起動しなくても出ていた)。

```key
xfce4-panel -r
```

usilicが開いたら、「usilic-1.5b:~$ sudo pkg install -y groff mg texinfo 7-zip w3m」で *Enter*

パスワードを入力する。

### 注意点

以下は上の表記の区別とは別で、`` ` `` はコマンドやファイル名を表す。

**インストールとパッケージ**

- `pkg install`の`firefox`の最後に長いメッセージ(boost・gcc14・libjxl・firefoxの未対応機能等)が出るが、対応が要るものは無い。

- `python3`はEPUBのリンクのEpub(narou2epub)・Pdf(url2pdf)に要る。
  そのほかの準備はHELPのnarou2epub・url2pdfの所。

- 最初の起動のインストールの案内で入らなかったものは、次の起動でもう一度だけ実行し、その後はモードラインに「見つかりません」と出すだけなので、手で入れる。

- `su`はwheelグループのユーザーだけ。
  wheelに入っていないと、パスワードが合っていても「Sorry」になる。
  インストーラで入れなかったユーザーは`pw groupmod wheel -m ユーザー名`。

- rootのパスワードを設定し忘れた時は、起動メニューで2(Single user)を選び、*mount -u /*・*mount -a*(ZFSでは *zfs set readonly=off zroot*・*zfs mount -a*)の後、*passwd* で設定する(*pw groupmod wheel -m ユーザー名* もここでできる)。

- `noto-jp`は-cの表示に要る(無いと端末で豆腐になる字がある)。
  入れた後はログインし直す。

- USBでつないだディスク(外付けのSSD等)にUFSで入れると、再起動で`Root mount waiting for: usbus0`の後に`mountroot>`で止まることがある(2026-11-21、16.0-CURRENT、RealtekのUSB変換(RTL9210)のケースで実際に)。
  インストーラは`/etc/fstab`に`/dev/da2p5`のような装置の名前で書くが、`da`の番号は挿さっているUSB機器の数で変わる(インストールの時はインストーラのUSBメモリ等もあって`da2`、再起動の後は`da1`だった)。
  `mountroot>`で *?* を打つと見えている名前が出るので、*ufs:/dev/da1p5* のように答えれば起動する(`nda1`のような内蔵のNVMeの区画を指定しても、`unknown file system`等で起動しない)。
  起動したら、区画に名前(GPTのラベル)を付けて、番号の代わりにそれで指定する(LinuxのfstabのUUID=にあたる。
  FreeBSDでは`/dev/gpt/ラベル`・`/dev/gptid/UUID`・`/dev/ufsid/ID`がある):

  - *gpart modify -i 5 -l fbsdroot da1* と *gpart modify -i 1 -l efiboot da1*(`-i`は区画の番号、`da1`はその時の名前。
    EFI区画はほかのOSと共用でも、ラベルを付けて差し支えない。
    `Operation not permitted`なら先に *sysctl kern.geom.debugflags=16*)

  - `/etc/fstab`の`/dev/da2p5`を`/dev/gpt/fbsdroot`に、`/dev/da2p1`を`/dev/gpt/efiboot`に書き換える。

  - `/boot/loader.conf`に`vfs.root.mountfrom="ufs:/dev/gpt/fbsdroot"`と`kern.cam.boot_delay="10000"`(USBのディスクが見えるまで待つ)を足す。

  - ZFSで入れればプールの名前で探すので、この問題は起きない。

- 同じRTL9210のケースでは、読んでいる途中でケースごとUSBから落ちる(`disconnected`の後に`<Unknown>`が並んでつながり直す)ことがある(2026-11-28、16.0-CURRENT、インストーラのシェルで*zpool import*をした時。
  Linuxはこのケースを`UAS`で、FreeBSDは`SCSI over Bulk-Only`で動かすので、Linuxで平気でもFreeBSDでは落ちる)。
  USBのquirk(その機器に送らないコマンド)を4つ足すと落ちなくなった:

  - インストーラのシェルでは、*usbconfig add_dev_quirk_vplh 0x0bda 0x9210 0 0xffff UQ_MSC_NO_SYNC_CACHE* を`UQ_MSC_NO_TEST_UNIT_READY`・`UQ_MSC_NO_PREVENT_ALLOW`・`UQ_MSC_NO_START_STOP`についても打ち、ケースを挿し直す(`0x0bda`・`0x9210`は *usbconfig -d ugen0.N dump_device_desc* の`idVendor`・`idProduct`)。
    dmesgの`umass1: SCSI over Bulk-Only; quirks = 0xc005<...>`が`0x0`でなくなれば効いている。

  - 入れた後は起動ディスクそのものなので挿し直せない。
    `/boot/loader.conf`に書く。
    **1行に1つずつ、版の範囲の下限(3番目の数)をずらして書く**。
    1行に4つ並べると1つも効かず、同じ範囲で4行書くと最後の1つしか効かない(同じ範囲の行は上書きされる)。
    範囲はどれもこのケースの版(`rev 3.20/30.00`、0x3000)を含んでいればよい:

```
hw.usb.quirk.0="0x0bda 0x9210 0 0xffff UQ_MSC_NO_SYNC_CACHE"
hw.usb.quirk.1="0x0bda 0x9210 1 0xffff UQ_MSC_NO_TEST_UNIT_READY"
hw.usb.quirk.2="0x0bda 0x9210 2 0xffff UQ_MSC_NO_PREVENT_ALLOW"
hw.usb.quirk.3="0x0bda 0x9210 3 0xffff UQ_MSC_NO_START_STOP"
```

  - 確かめるのは *usbconfig dump_device_quirks | grep 9210*(4行出る)と *dmesg | grep 'umass.\*quirks' | tail -1*。
    `NO_SYNC_CACHE`は書き込みのキャッシュを書き出させないので、書いている最中に電源が落ちると最後の分を失うことがある。

- 16.0-CURRENTのmemstickには配布セット(base.txz等)が入っていない(`/usr/freebsd-dist`は`MANIFEST`だけ)。
  <span style="color:#0097a7">Select Installation type</span>で[Distribution Sets]を選ぶとファイルが無いと言われるので、[Packages](pkgbase)を選ぶ。
  srcを選ばなければダウンロードは1分ほど、入った大きさは1.24G(*zfs list -o name,used,refer -r zroot*)。
  srcは後から *pkg install FreeBSD-src*。
  2026-11-05のスナップショットでは1.の手順どおり[Distribution Sets]で入った(配布セットをネットから取ってきた)ので、どちらが通るかはスナップショットによる。
  CURRENTは開発版で、インストーラの選択肢や置いてあるものが予告なく変わるので、この手順どおりにやっても通らないことがある。
  始める前にインストーラの[Shell]で *ls /usr/freebsd-dist* と *uname -r* を見て、`MANIFEST`しか無ければ[Packages]にする。
  手順どおりに進めたいなら、RELEASE(15.x等)を使う。

- 外付けSSDの一つの区画(Linux等と共用のディスク)にZFSで入れる時は、<span style="color:#0097a7">Partitioning</span>で[Shell]を選び、*zpool create* したプール(または *zpool import -f -o altroot=/mnt zroot*)を`/mnt`にマウントしてから *exit* する。
  その時、`/tmp/bsdinstall_etc/fstab`は空にしておく(ZFSはfstabを使わない)。

- インストーラは最後の<span style="color:#0097a7">Final Configuration</span>の[Finish]で`/etc/rc.conf`と`/boot/loader.conf`を書き直すので、それより前に(sshや[Shell]から)書き足した分は消える。
  書くのは[Finish]の後の<span style="color:#0097a7">Manual Configuration</span>で[Yes]にしてから、または起動した後。
  [Shell]から入れた時は`zfs_enable`が`NO`にされていて、`/`以外のデータセット(`/home`・`/tmp`・`/var/log`等)がマウントされず、ログインすると「Could not chdir to home directory /home/usilic」になる(ホームは作られていて、マウントされていないだけ)。
  *sysrc zfs_enable=YES* と *zfs mount -a* で直る。
  `/boot/loader.conf`には`zfs_load="YES"`しか残らないので、`kern.cam.boot_delay="10000"`と上のquirkを書き直す。

**GPUと画面**

- 再起動の前に`kldload`が何も言わずに戻ればカーネルと合っている(AMDはコンソールの文字が細かくなる。
  Intelはi5-7500では変わらなかった)。
  CURRENTで失敗するならportsからビルドする(3.の※、インストーラのDistribution Selectで`src`を入れておく)。
  2026-11-07、i5-7500ではpkgの`drm-612-kmod`が`1600030`向け、カーネルが`1600029`で読み込めず、Xが`/dev/dri/card0`を開けずに`Cannot run in framebuffer mode`で止まり、`login:`のままだった。

- このカーネルとドライバの版のずれは、GPUの種類によらない(AMDのamdgpuもIntelのi915kmsも同じ`drm-kmod`のパッケージで、ファームウェアの`gpu-firmware-*-kmod`、NVIDIAの`nvidia-driver`もカーネルのモジュール)。
  インストールした日のスナップショットとpkgの組み合わせで決まるので、RX580で一度動いても、別の日のスナップショットで入れ直した時や、カーネルはそのままで`pkg upgrade`した後の再起動で起きうる。
  3.の※のビルドの後で`pkg lock`しておけば、`pkg upgrade`でのずれは避けられる(ビルドしていなくても、動いているうちに`pkg lock -y drm-612-kmod`しておいてよい)。
  NVIDIAは`pkg lock -y nvidia-driver`。
  カーネルのモジュールが別のパッケージ(`nvidia-kmod`等、`pkg info -d nvidia-driver`で分かる)なら一緒にロックする(ドライバ本体とモジュールの版が違うと動かないので、片方だけにしない)。
  drm系はユーザーを`video`グループに入れる。

- ログインできず`login:`のままなら、`/var/log/lightdm/x-0.log`と`/var/log/Xorg.0.log`を見る。
  `keyboard.conf`の書き間違いや、`kld_list`の設定漏れでXが起動しない(2026-11-05に実際に両方)。

- NVIDIAでウィンドウの合成表示が有効だと、xfwm4が`glXBindTexImageEXT`で止まり、画面が固まることがある(RTX 3050・ドライバ595.112.07、2026-11-05。
  引き金は未特定)。
  マウスカーソルだけ動く状態になったら、sshから`pkill -9 xfwm4`で戻る。
  合成表示を切る`xfconf-query`はsshからでは届かないので、XfceのTerminalで実行する。

- 端末に重ねる-gはmacOSだけ(Linux・FreeBSDは重ねない、ユーザー判断2026-10-31)。

- IntelのiGPU(i5-4570SのHaswell、2026-11-13)では、GTK4のアプリ(pavucontrol等)を開くと固まり、*kill -9* でも止まらず(*ps* で`R`のままCPU99%)、*dmesg* に`lkpi_vmf_insert_pfn_prot_locked: page rename failed: page is mapped`が並ぶ。
  GTK4がGPUで描く所でdrm-kmod(linuxkpi)の不具合を踏んでいる(*procstat -kk PID* で`vm_fault`→`lkpi_vmf_insert_pfn_prot_locked`)。
  そのプロセスは再起動しないと消えない。
  `~/.xprofile`に`export GSK_RENDERER=cairo`を書いてGPUを使わずに描かせる(スクリプトは`--gpu=intel`の時に書く)。
  固まったpavucontrolが残っていると、次からは「Failed to register: タイムアウトしました」で開かない(同時に1つしか起動しない作りのため)。

- mpvの「ioctl(I915_GEM_USERPTR) failed. Try running as root but expect poor stability.」は、IntelのiGPUで映像をGPUで描く時の警告で、映像は出る(rootで動かす必要は無い)。
  固まるようなら *mpv --vo=x11*(`~/.config/mpv/mpv.conf`に`vo=x11`)。

**別のマシンへディスクを付け替えた時(2026-11-13)**

- RTX 3050のマシンで入れたディスクをi5-4570S(IntelのiGPU)に付けたら、Xfceが出ずLANもつながらなかった。
  スクリプトを`--gpu=…`で実行し直せば、前のGPUのモジュールを`kld_list`から外し、NVIDIAの`/etc/X11/xorg.conf`を`/etc/X11/xorg.conf.nvidia`へよけ、新しいGPUのドライバを入れる(NVIDIAのマシンへ戻す時は、`xorg.conf.nvidia`を`xorg.conf`へ戻して`--gpu=nvidia`)。
  ただし、スクリプトはネットワークが要るので、先に下のLANを直す。

- LAN: インストーラは`/etc/rc.conf`に`ifconfig_rge0="DHCP"`のようにインターフェースの名前で書く。
  別のマシン(Intelのem0等、*ifconfig -l* で分かる)ではそれが効かず、つながらない。
  rootで *sysrc ifconfig_DEFAULT="DHCP"*(名前ごとの設定の無いインターフェースもDHCPにする、スクリプトも書く)。
  その場で直すなら *dhclient em0*。
  IPアドレスが来ても外へ出られない(*ping 8.8.8.8* が`No route to host`)時は、*netstat -rn -f inet | grep default* にルーターが無い。
  *route add default ルーターのアドレス* で当座をしのぎ、再起動の後も無ければ *sysrc defaultrouter="ルーターのアドレス"*。
  DNSだけ引ける(*host* は答える)のは、ルーター自身がDNSで、同じLANの中ならデフォルトルートが無くても届くから。

**音声(2026-11-08)**

- mpvの出力に`Can't open audio device /dev/dsp: Permission denied`と出たら、ユーザーが`audio`グループに入っていない。
  16-CURRENTでは`/dev/dsp*`・`/dev/mixer*`が`root:audio`の`0660`(*ls -l /dev/dsp\**)で、rootでなければ開けない(2026-11-08、RTX 3050のマシンで実際に。
  rootで流した*dd*では鳴るのにmpvでは鳴らなかった)。
  *pw groupmod audio -m ユーザー名* の後、Xfceからログアウトして入り直す。
  スクリプトは入れておく。

- 音が出なければ、まず *cat /dev/sndstat* で音声の出力先(`pcm0:`・`pcm1:`…)と、どれが既定(`default`)かを見る。
  GPUのHDMIの音声(NVIDIA・AMD)と、マザーボードの出力(`Realtek`等の`analog`)のどちらが既定かを見る。
  モニターのスピーカーから出すならHDMIの方で、NVIDIAは`pcm0`〜`pcm2`のようにいくつも出るが、モニターがつながっているのは1つだけ(RTX 3050では`pcm2`)。
  どれかは、*mpv --audio-device=oss//dev/dspN ファイル*(Nは`pcmN`の番号)を順に試して確かめる(mpvの再生中のメニューでも選べる)。

- 決まったら、*sysctl hw.snd.default_unit=N* で既定にし、*/etc/sysctl.conf* に`hw.snd.default_unit=N`を足して再起動後も残す。
  出力先を指定しないアプリが開く`/dev/dsp`がこれを指すので、mpvもmplayerも(usilicのLAUNCHから開いた時も)そのまま鳴る(2026-11-08、RTX 3050のマシンで`N=2`)。
  *cat /dev/sndstat* で`pcmN:`の行に`default`が付いていれば切り替わっている。

- マザーボードの内蔵オーディオで聴くなら、*cat /dev/sndstat* の`Rear`(背面の緑の端子、スピーカー)か`Front`(前面のヘッドホン端子)の番号にする(RTX 3050のマシンでは`pcm3: <Realtek ALC892 (Rear Analog 7.1/2.0)>`・`pcm4: <Realtek ALC892 (Front Analog)>`)。
  背面は、何も設定しなくても既定(`default`)に選ばれていることが多く、その時は`audio`グループに入れるだけで鳴る(番号を変えるのはHDMIのモニターのスピーカーで聴く時)。
  前面と背面は別の出力先なので、ヘッドホンを挿しても自動では切り替わらない。
  ヘッドホンで聴く時は前面の番号にする。

- 1つのアプリだけ別の出力先にするなら、mpvは *~/.config/mpv/mpv.conf* に`audio-device=oss//dev/dspN`、mplayerは *~/.mplayer/config* に`ao=oss:/dev/dspN`。

- 何も出てこない(`No devices installed`)なら、ドライバが読み込まれていない。
  *kldload snd_hda*(USBなら *kldload snd_uaudio*)。

- 音量は *mixer* で見られる(*mixer vol.volume=0.8* 等)。
  dsbmixer(実機のXfceの端末で *dsbmixer*。
  sshからは *DISPLAY=:0 dsbmixer*)は装置ごとのタブで音量を見られる。
  既定の装置の切り換えはrootが要り、dsbmixerからは変わらないことがあるので、その時は *sudo sysctl hw.snd.default_unit=N*。

- **パッケージのmpvはOSSにだけ出す**(*mpv --ao=help* に`pulse`が無い、2026-11-13)。
  そのため、Xfceのパネルの音量のプラグインやpavucontrolでPulseAudioの出力先を切り換えても、mpvの音は付いてこない(pavucontrolの「再生」タブにmpvが出ない)。
  mpvの出力先は、上の`hw.snd.default_unit`(または`audio-device=oss//dev/dspN`)で決める。
  PulseAudioは、PulseAudioに出すアプリ(Xfceのシステム音等)の出力先だけを決める。
  パネルのアイコンの赤い斜線(消音)はPulseAudioの既定の出力先のもので、mpvの音とは関係ない。
  PulseAudioはFreeBSDの全部の`/dev/dspN`を出力先として並べる(*pactl list short sinks* の`oss_output.dspN`)。
  `pactl`のたびに出る「caps.c: Normally all extra capabilities would be dropped now…」は、FreeBSDにLinuxのcapabilitiesが無いという警告で、無視してよい。

- **i5-4570S(Haswell)のiGPUでは、HDMIから音が出なかった**(2026-11-13、映像は出る)。
  *mpv --audio-device=oss//dev/dsp0* (`pcm0: <Intel Haswell (HDMI/DP 8ch)>`)は、音が進まないので映像も止まる。
  *sysctl dev.hdaa.0* に出口(pin)が`nid3`の1つしか無く、*dmesg* にモニターのELDも出ない(Linuxは起動の時にHaswellの音の部品へ全部の出口を見せる命令を送り、i915がモニターの接続を伝えるので、同じマシンのDebianではHDMIで鳴った)。
  試したのはこの1台だけ。
  このマシンでは背面(`pcm1: Rear Analog`)か前面(`pcm2: Front Analog`)で聴き、`hw.snd.default_unit`をそれにする(HDMIの番号にするとmpv・mplayerが止まる)。
  ディスクを付け替えたら、`/etc/sysctl.conf`の`hw.snd.default_unit`も新しいマシンの番号に直す(RTX 3050のマシンの`2`はHDMI、i5-4570Sでは前面)。

**パッケージとOSの更新(2026-11-08)**

- スクリプト(または手の手順)でportsからビルドしたものは`pkg lock`してあるので、*pkg upgrade* で上がらない(Intelの`drm-612-kmod`、AMDのファームウェア(RX580なら`gpu-firmware-amd-kmod-polaris10`)、NVIDIAの`nvidia-kmod`と`nvidia-driver`、`sdl2`)。
  それ以外は普通に *pkg upgrade* してよい。
  ロックしたものは *pkg lock -l* で一覧できる。

- *pkg upgrade* で「Newer FreeBSD version for package」と聞かれたら*y*(カーネルのモジュール以外は、この程度のずれなら動く)。

- *pkg upgrade* が「is locked and may not be modified」で止まったら、ほかのパッケージがロックしたものの新しい版を要している(例: `sdl2_ttf`が新しい`sdl2`を要する)。
  そのパッケージを *pkg unlock -y* し、ports(*cd /usr/ports && git pull*)からビルドし直してロックする。
  NVIDIAは`nvidia-kmod`と`nvidia-driver`を必ず両方同じ版で(片方だけだとXが`NVRM: API mismatch`で起動しない、2026-11-08、RTX 3050で実際に)。

- OS(カーネル)を新しいスナップショットに上げた時は、ロックしたカーネルのモジュールが古いカーネル向けのままで読み込めなくなる。
  `/usr/src`とportsも新しくしてから、ロックしたものを *pkg unlock -y* し、スクリプトをもう一度実行する(ロックが外れていて読み込めないものをビルドし直す)。
  その時のpkgの版がカーネルと合っていれば、ビルドせずにpkgの版に戻してもよい。

- ZFSで入れたなら、大きな更新の前に *bectl create before-upgrade* しておくと、起動しなくなっても起動メニューの「Boot Environments」から更新前に戻せる。

**日本語入力とSDL2**

- パッケージのSDL2は`DBUS`・`FCITX`が`off`で、-gでは窓は開いても日本語が入らない(`pkg query '%Ok=%Ov' sdl2`で分かる)。
  ビルドしても`off`のままなら、古い設定が残っているので`make rmconfig`と`make clean`をしてからやり直す。

- ビルドの前に`pkg lock`していると`make reinstall`が止まる。
  `pkg unlock -y sdl2`で解除する。

**日本語とキーボード**

- Xfceのメニュー等を日本語にする`LANG`は`~/.xprofile`に書く(lightdmの`/usr/local/etc/lightdm/Xsession`が読む、2026-11-01に確認)。
  `~/.login_conf`やログインクラスで設定するとコンソール(vt)のログインまで日本語になり、vtのフォントに漢字が無いので化ける。

- `keyboard.conf`を使わずXfceだけで設定するなら、設定→キーボード→レイアウトで「システムのデフォルトを使用」を外し、モデルを`Japanese 106-key`、レイアウトの追加で**▶を開かずに親の`Japanese`の行**を選ぶ(▶の下のKana・Macintosh・OADG 109A・Dvorakは標準以外の変種。
  Kanaを選ぶと`[`が`]`になる等、2026-11-01に実際にはまった)。
  ただし、これだとログイン画面はjp106にならない。

- Caps LockをCtrlにするだけなら`XkbOptions`を`ctrl:nocaps`にする。
  すぐ試すならXfceの端末で`setxkbmap -model jp106 -layout jp -option ctrl:swapcaps`(戻すのは`setxkbmap -option`)。
  Xfceのレイアウトで「システムのデフォルトを使用」を外していると、ログインの時にXfceが上書きして`XkbOptions`が消えることがあるので、`keyboard.conf`を使うならXfce側はデフォルトのまま。

- コンソール(vt)はXとは別で、`sysrc keymap=jp.capsctrl.kbd`して再起動(16.0-CURRENTの`/usr/share/vt/keymaps/`に`jp.kbd`と並んであることを2026-11-01に確認。
  名前のとおりCaps LockをCtrlにするもので、入れ替えではない)。

**公開鍵とPATH**

- `https://`のURLでcloneすると鍵は使われず、非公開の間はトークンを聞かれる(公開後は`https://github.com/haa15030/usilic.git`でよく、7の鍵の登録も要らない)。
  トークンの作り方は下の「ソースを手元で変更する」の4。

- GUIを入れない時は、別のマシンのブラウザで鍵を登録する。
  Macなら`ssh ユーザー名@<IP> cat .ssh/id_ed25519.pub | pbcopy`で1行がクリップボードに入る(FreeBSDのsshdが動いていなければ、rootで`sysrc sshd_enable=YES; service sshd start`)。
  GUIがあってもsshで作業中なら、鍵の作成・表示はsshで済み、登録もMacのブラウザでできる。

## Windows(WSL2)

2026-10-05追加(`.steering/20261005-windows-wsl2/`)。
WSL2の中身は普通のUbuntuなので、上のLinuxの手順でビルドする。
違いは、外で開く・クリップボードがWindows側につながること。

1. **WSL2を入れる**(初回のみ): 管理者のPowerShellで`wsl --install`(既定でUbuntuが入る)→再起動→スタートメニューの「Ubuntu」を開いてユーザー名・パスワードを決める。
  Windows Terminalから「Ubuntu」のタブで使うのがお勧め。

2. **パッケージ**(Ubuntuの中で):

   ```
   sudo apt-get update
   sudo apt-get install -y build-essential libncurses-dev pkg-config \
       libsdl2-dev libsdl2-ttf-dev git fonts-noto-cjk unzip
   ```

   `fonts-noto-cjk`は`-g`の日本語の表示用、`unzip`はEPUBと.zip(ARC)用(WSLのUbuntuには最初は入っていない。
   どちらも無ければ最初の起動時の案内にも出る)。
   `-g`の和文のゴシック体は、Windows側のメイリオ(`/mnt/c/Windows/Fonts/meiryo.ttc`)があればそれを使う(無ければNoto Sans CJK)。
   ^Ofのフォント一覧にも`/mnt/c/Windows/Fonts`のフォントが出る。

3. **ビルドとインストール**:

   ```
   git clone https://github.com/haa15030/usilic.git
   cd usilic/src/cpp
   make usilic
   make install          # ~/.local/bin/usilic、~/.local/lib/usilic/
   ```

   `~/.local/bin`がPATHに無ければ`~/.profile`に`export PATH="$HOME/.local/bin:$PATH"`を足す。
   リポジトリはWSLの中(`~/`の下)に置く。
   `/mnt/c/...`(Windows側のドライブ)の下はファイルの読み書きが遅く、パーミッションも正しく扱えない。

4. **-g(GUI)**: WSLg(Windows 11、またはWindows 10の新しい版のWSL)があれば`usilic -g`でWindowsのデスクトップにウィンドウが出る(X/Waylandの設定は要らない)。

5. **Windows側とのつながり**(usilicがWSLの中かを実行時に判定する、`src/cpp/src/platform.hpp`):

  - 動画・url2pdfで作ったPDF・EPUBのWebのリンク(Open)は、`explorer.exe`でWindowsの既定のアプリ(ブラウザ・動画プレーヤー等)で開く。
    WSLの中のファイルは`wslpath -w`で`\\wsl.localhost\Ubuntu\...`の形にして渡す。

  - COPY(`^[w`/`^[p`)とEPUBのWebのリンクのCopyは、`clip.exe`でWindowsのクリップボードへ入る(日本語はUTF-16に変換して渡す)。

  - Windows側のファイルは`/mnt/c/Users/<名前>/...`で見える。

## Windows(Git Bash / MSYS2)

2026-10-05追加(`.steering/20261005-windows-gitbash/`)。
Git Bashの土台はMSYS2(Cygwin系)の実行環境なので、MSYS2でビルドしたusilic.exeがGit Bashでも動く見込み。
Git for Windowsにはコンパイラが無いので、ビルドはMSYS2で行う。
**-g(GUI)は使えない**(MSYS2のMSYS環境にSDL2が無いため。
SDL2が見つからないとMakefileが自動で`NO_GUI=1`になり、`src/graphical_display_stub.cpp`でビルドする)。
LOCATEも使えない(locate/updatedbが無い)。

1. **MSYS2を入れる**: https://www.msys2.org/ のインストーラで`C:\msys64`へ。
  スタートメニューの**「MSYS2 MSYS」**の端末を開く(「MINGW64」「UCRT64」ではない。
  それらはWindowsネイティブのexeを作る環境で、usilicが使うforkや擬似端末が無い)。

2. **パッケージ**(MSYS2 MSYSの端末で):

   ```
   pacman -Syu                     # 初回は端末を閉じて開き直し、もう一度
   pacman -S --needed gcc make ncurses-devel pkgconf git unzip
   ```

3. **ビルド**:

   ```
   git clone https://github.com/haa15030/usilic.git
   cd usilic/src/cpp
   make usilic                     # build/usilic.exe
   ```

4. **MSYS2の端末で使う**: `make install`(`~/.local/bin/usilic`、MSYS2のホームは`C:\msys64\home\<名前>`)。
  `~/.bashrc`に`export PATH="$HOME/.local/bin:$PATH"`。

5. **Git Bashで使う**: Git Bashのホームは`C:\Users\<名前>`(MSYS2からは`/c/Users/<名前>`)なので、

   ```
   make install PREFIX=/c/Users/<名前>/.local
   ```

   で入れ、Git Bashの`~/.bashrc`に`export PATH="$HOME/.local/bin:$PATH"`。
   libstdc++/libgccは静的にリンクしてある。
   それ以外に足りないDLLがあれば、MSYS2の端末で`ldd build/usilic.exe`を見て、`/usr/bin/msys-*.dll`のうちGit Bashの`/usr/bin`に無いもの(例えば`msys-ncursesw6.dll`)を`/c/Users/<名前>/.local/bin/`へコピーする。
   `msys-2.0.dll`はGit Bashのものを使う(コピーしない)。
   版の違いで動かなければ、4.のMSYS2の端末で使う。

6. **Windows側とのつながり**(`src/cpp/src/platform.hpp`のisMsys()): 動画・url2pdfのPDF・EPUBのWebのリンク(Open)は`explorer.exe`でWindowsの既定のアプリで開き(パスは`cygpath -w`)、COPYとEPUBのリンクのCopyは`/dev/clipboard`でWindowsのクリップボードへ入る。

7. **最初の起動時の案内**: MSYS2の端末(`pacman`がある)では、groff・texinfo・p7zipのうち無いものを`pacman -S --needed`で入れるコマンドを置く。
  Git Bashでは案内しない。

8. **文字の大きさ**: Git BashもMSYS2の端末もmintty。
  usilic側ではなく端末で変える。
  その場では`Ctrl`+`+`/`-`(`Ctrl`+ホイール、`Ctrl`+`0`で戻す。
  閉じると元に戻る)。
  ずっと変えるには、ウィンドウを右クリック→Options→Text→Fontで選んでSave (`~/.minttyrc`に`FontHeight=14`のように入る)。
  Git Bash(`C:\Users\<名前>`)とMSYS2(`C:\msys64\home\<名前>`)はホームが別なので、それぞれで設定する。

## Windows(ネイティブ、MinGW-w64)

2026-10-15追加(`.steering/20261015-windows-native-gui/`)。
POSIXの互換層(MSYS2の`msys-2.0.dll`)を使わない、Windowsのふつうの実行ファイルで、2つある(2026-11-02、`.steering/20261102-windows-console-cui/`)。
`usilic.exe`はSDLの窓(-g、アイコンから起動してもコンソールの窓が出ない)、`usilic-c.exe`はコマンドプロンプト・PowerShell・Windows Terminalの中のCUI(-gで窓も開ける)。
CUIは**Windows 10 1809以降**(VT処理)、SHELLはConPTY。
親子のusilicの受け渡し(KEYの子から親のキー実行等)は使えない。
(ls)の一覧はWindowsに`ls`が無いので、usilicの中で`ls -alF`と同じ形の行を作る(`src/cpp/src/native_ls.cpp`)。
外部コマンドは`CreateProcessW`で起動する(`src/cpp/src/child_process_win.cpp`)。
ファイル名はマニフェストの`activeCodePage`でUTF-8にしているので、**Windows 10 1903以降**が要る。

### Macからクロスビルドする

1. **ツール**: `sudo port install mingw-w64`(2026-11-07にMacPortsへ一本化。
  以前は`brew install mingw-w64`で作っていて、MacPortsでのクロスビルドは未確認)。

2. **SDL2・SDL2_ttf**: GitHubのlibsdl-orgのリリースから`SDL2-devel-<版>-mingw.tar.gz`・`SDL2_ttf-devel-<版>-mingw.tar.gz`を落とし、中の`x86_64-w64-mingw32/`の`include`・`lib`・`bin`を`~/.local/mingw/`へコピーする(別の場所なら`make`に`WIN_SDL_DIR=...`)。

3. **ビルド**:

   ```
   cd src/cpp
   make WINDOWS=1 -j8 usilic     # build-win/usilic.exe・usilic-c.exe(設定はwindows.mk)
   make WINDOWS=1 dist           # build-win/usilic/ と build-win/usilic-win64.zip
   ```

   `dist`は、strip済みの`usilic.exe`・`usilic-c.exe`・`SDL2.dll`・`SDL2_ttf.dll`と、`lib/usilic/`(usilicrc・HELP・HELP.notes、`~/.local/lib/usilic/HELP.epub`があればそれも)をまとめる。

### Windowsで使う

1. `usilic-win64.zip`を好きな所(例えば`C:\Users\<名前>\usilic\`)に展開する。

2. `usilic.exe`をダブルクリックするか、コマンドプロンプトから`usilic.exe [ディレクトリ|ファイル]`。
  引数が無ければカレントディレクトリ(ダブルクリックならexeの場所)の(ls)。
  端末の中で使うなら`usilic-c.exe` (`usilic.exe -c`はそれを案内して終わる)。
  ^Zのサスペンド、CUIの^J^F等の-g専用の機能は使えない。

3. 設定・履歴は`%USERPROFILE%\.usilic\`(HOMEが無ければUSERPROFILEを使う)、HELP・既定のusilicrcはexeの隣の`lib\usilic\`。
  フォントは`C:\Windows\Fonts`のMSゴシック(無ければConsolas)、和文のゴシック体はメイリオ、明朝体は游明朝。

4. 窓が出ない時はメッセージボックスで理由を出す(フォントが無い等)。
  `SDL2.dll`が無いとWindows自身が起動前に知らせる。

### Windows上でビルドする

MSYS2の**UCRT64**の端末で`pacman -S --needed mingw-w64-ucrt-x86_64-gcc make zip`、SDL2・SDL2_ttfは上と同じ配布物を`WIN_SDL_DIR`に置き、`make WINDOWS=1 CXX=g++ WINDRES=windres STRIP=strip usilic`。

## Docker(`.devcontainer/`)

このリポジトリの`.devcontainer/Dockerfile`(Ubuntu 26.04ベース)には上記Linux手順のパッケージが最初から含まれている(2026-08-24、`libsdl2-dev`/`libsdl2-ttf-dev`/`pkg-config`を追加[docs/CHANGES.md項目420] -- それ以前はSDL2関連が抜けており、`make usilic`がヘッダ不足でコンパイルすら通らない状態だった)。
実際に`docker build`したイメージへ、ホストのbind mountを経由せずリポジトリを`git clone`し直した上で`make usilic`/`make test`が成功することを検証済み。

**注意(重要)**: ホストのMac上のリポジトリをこのDockerコンテナへbind mountして使う場合、コンテナ内で`make`/`make clean`を実行すると、共有された`build/`ディレクトリにLinux版バイナリが書き込まれ、Mac側の`build/usilic`(Mach-O)を壊す(あるいは`rm -rf build`でMac側ごと削除する)。
コンテナ内でのビルド確認はリポジトリをコンテナ内の別パス(例: `/tmp/usilic`)へコピーまたは`git clone`し直した上で行うこと。
Mac側で確認済みのバイナリをそのまま使い続けたい場合は、コンテナ内で`make`系コマンドを一切実行しないこと。

## macOS: Finderからアイコンクリックで起動する(`.app`バンドル)

```
cd usilic/src/cpp
make app        # build/usilic.app ができる
open build/usilic.app   # 動作確認(実際にウィンドウが開く)
```

`usilic`は引数無し起動だとmacOSでは元々GUIモード(SDL2の独立ウィンドウ、ターミナル不要)がデフォルトになる設計になっているため、`make usilic`が作る`build/usilic`をそのまま`.app`バンドルへ包むだけで、Finderからのダブルクリック起動に対応できる(2026-08-24、docs/CHANGES.md項目421)。
GUI側の追加実装は不要だった。

`build/usilic.app`をFinderで`/Applications`や`Dock`へドラッグすれば、以後は通常のアプリと同じ感覚でアイコンクリック起動できる。
ターミナルからの`usilic`での起動(`-c`でCUIも選べる)は影響を受けない。

**署名について**: `make app`は末尾で`.app`バンドル全体をad-hoc署名し直す(`codesign --force --deep -s -`、単体実行ファイル用の署名をバンドル構造にそのまま流用すると`spctl -a`がrejectedになるため必須)。
有償のDeveloper ID証明書による署名・公証(notarization)は行っていないため、他のMacへコピーした場合や`com.apple.quarantine`属性が付いた場合は、初回起動時にGatekeeperの確認(右クリック→「開く」)が必要になることがある。
ローカルでビルドしたものをそのまま使う分にはこの確認は出ない(quarantine属性が付かないため)。

アイコンは未設定(Finderの汎用実行ファイルアイコンのまま)。
`.icns`を`src/cpp/packaging/`へ追加し`Info.plist`の`CFBundleIconFile`を設定すれば、以後の`make app`で自動的に反映される。

## usilic-webをタブレットから開く(2026-12-08)

usilic-web(`src/web/`、iPadのSafariで原稿・EPUBを縦書きで読み、校閲箇所を記録するページ)の設置は`src/web/README`。
タブレットから開く時の要点:

- apacheは`www-data`(FreeBSDは`www`)のまま、原稿置き場は`/srv/usilic-web/texts`にし、Basic認証を効かせる。
  usilicの置き場`~/.local/usilic-web/texts`はそこへのシンボリックリンクにする(usilicで作ったEPUBがそのまま本棚に出て、apacheはホームに触れない):

```key
mv ~/.local/usilic-web/texts/* /srv/usilic-web/texts/
rmdir ~/.local/usilic-web/texts
ln -s /srv/usilic-web/texts ~/.local/usilic-web/texts
```

- **PCもタブレットもモデムルーター(Wi-Fi)の下にある時**(多くの家): タブレットから *http://PCのIPアドレス/usilic-web/*(例: `http://192.168.1.3/usilic-web/`)。
  PCのIPアドレスはモデムルーターのDHCPの固定割り当てで固定する。
  モデムルーターでポート開放はしない。

- **PCが自作のルーター(Linux)の奥にある時**: ルーターのapacheに取り次がせる(`ProxyPass /mpi/usilic-web/ http://192.168.3.18/usilic-web/`等、`src/web/README`の「タブレット(iPad等)から開く」のB.)。

- 家の外からは、ポートを開けずにTailscale等のVPNで。

## ソースを手元で変更する(公開時の方針、2026-11-01)

**方針**: 公開後は、`src/cpp/tools/narou2epub.py`と`src/cpp/tools/narou2epub-assets/`(「小説家になろう」用のスクリプト。
NarouToEpub3を改変したもので、元のApache-2.0に従う)以外は、自由に変更してよい。
作者はあらゆる環境・使い方を十分にテストできていないので、不具合が出たら、cloneした手元のソースをAI(Claude Code等)に見てもらって直す、という使い方を想定している。
narou2epubを変更する場合はApache-2.0の条件(LICENSEを残す・変更した旨を記す。
`narou2epub.py`の冒頭の変更点の一覧に追記する)に従う。

### 1. ソースを取ってくる(アカウント・鍵は不要)

公開リポジトリを読むだけなら、GitHubのアカウントもSSHの鍵も要らない。

```
git clone https://github.com/haa15030/usilic.git
cd usilic
git switch -c my-fix        # 自分の変更用のブランチ(元のブランチと分けておくと更新を取り込みやすい)
```

### 2. AIに見てもらって直す

- cloneしたディレクトリで起動する(Claude Codeなら`claude`)。
  症状・再現の手順・OS(と`usilic -v`等の版)を伝える。

- 手がかりになるもの: このファイル(ビルド)、`docs/CHANGES.md`(機能ごと・モードごとの経緯。
  項目番号で引ける)、`src/HELP_.txt`等のHELPの原稿。

- **リポジトリ直下の`CLAUDE.md`と`.claude/`は作者の作業用の取り決め**で、Claude Codeが自動で読み込む。
  特に`.claude/settings.json`のStopフック(`.claude/hooks/history_sync.py`)は、会話を`docs/HISTORY.md`へ追記し続ける。
  要らなければ`.claude/settings.json`の`"hooks"`を消し、`CLAUDE.md`も自分の環境に合わせて書き換えてよい。

- 直したら、自分のブランチでビルドし直す(`make usilic`・`make install`。
  FreeBSDでは`gmake`)。

### 3. 作者側の更新を取り込む

```
git stash                   # コミットしていない変更があれば退避(コミット済みなら不要)
git fetch origin
git rebase origin/master   # 自分の変更を最新の上に載せ直す。ぶつかったらAIに解消を頼んでもよい
git stash pop
```

### 4. 自分の変更をGitHubに置く・作者に送る(ここからアカウントが要る)

| やりたいこと | GitHubのアカウント | 鍵・認証 |
|---|---|---|
| 公開リポジトリを`https://`でcloneする・更新を取り込む | 不要 | 不要 |
| 自分の変更を自分のGitHubに置く(fork→push) | 必要 | SSHの鍵、または`gh auth login` |
| 作者に変更を送る(Pull Request)・不具合を報告する(Issue) | 必要 | (ブラウザでサインイン) |

- SSHの鍵はアカウントに登録するもので、`https://github.com/settings/keys`はサインインしないと開けない。

- 鍵は使うマシンで`ssh-keygen -t ed25519`で作り、`~/.ssh/id_ed25519.pub`の1行を上のページのNew SSH keyに貼る。
  そのマシンにまだブラウザが無ければ(FreeBSDを入れた直後等)、sshでつないだ別のマシンの端末でこの1行をコピーし、そちらのブラウザ(サインイン済み)で登録してもよい。

- `gh auth login`(GitHub CLI)なら鍵を作らずに済み、表示されたコードを別のマシンのブラウザで入力しても通る。

- **鍵とURLの組み合わせに注意**: SSHの鍵が使われるのは`git@github.com:haa15030/usilic.git`の形のURLだけ。
  `https://github.com/...`で非公開のリポジトリをclone(や自分のforkへpush)すると`Username for 'https://github.com':`と聞かれ、パスワードの欄には**GitHubのパスワードではなくトークン**を入れる(パスワードは受け付けない)。
  鍵を登録したなら、URLを`git@github.com:`の形にすればトークンは要らない(2026-11-01、FreeBSDで鍵を登録した後に`https://`でcloneしてこれに当たった。
  既にcloneしたものは`git remote set-url origin git@github.com:…`で切り替えられる)。

- **トークンの作り方**(`https://`のまま使う場合): GitHubにサインイン→右上のアイコン→Settings→ (左の一番下)Developer settings→Personal access tokens→**Fine-grained tokens**→Generate new token。
  Token name(何でもよい)、Expiration(有効期限)、Repository accessは**Only select repositories**で`usilic`を選び、Permissions→Repository permissionsの**Contents**を`Read-only`(cloneだけ)か`Read and write`(pushもする)に。
  Generate tokenで表示される`github_pat_…`は**その時しか表示されない**のでコピーしておく。
  cloneの`Username:`に自分のアカウント名、`Password:`にこのトークンを貼る。
  毎回聞かれないようにするには`git config --global credential.helper store`(`~/.git-credentials`に平文で保存される。
  気になるなら`cache`で一定時間だけ覚えさせる)。
  `gh auth login`を済ませておけば、ghがこの役目も引き受ける。

- 手順: GitHubで作者のリポジトリをFork → `git remote add mine git@github.com:<自分>/usilic.git` → `git push mine my-fix` → GitHubのページからPull Request。

- 作者以外が1つのリポジトリだけを読む機械用には、リポジトリの所有者が登録するDeploy key(Settings→Deploy keys)もある(非公開の間に、作者が自分の別マシンへ取ってくる時等)。

## ビルドターゲット早見表

| コマンド | 内容 |
|---|---|
| `make usilic` | `build/usilic`(実行可能バイナリ)を生成 |
| `make app` | `build/usilic.app`(Finderから起動できる`.app`バンドル、macOS用)を生成 |
| `make test` | `build/run_tests`を生成し、そのまま実行(doctest) |
| `make clean` | `build/`を削除 |
| `make WINDOWS=1 usilic` | `build-win/usilic.exe`(Windowsのネイティブ、-gだけ。MinGW-w64、windows.mk) |
| `make WINDOWS=1 dist` | `build-win/usilic-win64.zip`(exe・SDLのDLL・HELP等) |
| `make install` | `build/usilic`を`~/.local/bin/usilic`へ、HELP等を`~/.local/lib/usilic/`へ入れる |

`make`(ターゲット省略)は`Makefile`内で最初に書かれている`test`が実行される(`usilic`ではない)ので注意。
