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
