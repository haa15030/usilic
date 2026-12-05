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
