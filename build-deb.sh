#!/bin/sh
# .deb paketi uretir: sh build-deb.sh  ->  dist/pardus-recovery_<surum>_all.deb
set -e
cd "$(dirname "$0")"
VER=$(sed -n 's/^PR_VERSION="\(.*\)"/\1/p' usr/lib/pardus-recovery/prlib.sh)
PKG="pardus-recovery_${VER}_all"
STAGE="build/$PKG"
rm -rf build "dist"; mkdir -p "$STAGE/DEBIAN" dist
cp -a usr etc "$STAGE/"; find "$STAGE" -name __pycache__ -prune -exec rm -rf {} +
mkdir -p "$STAGE/usr/share/doc/pardus-recovery"
cp README.md "$STAGE/usr/share/doc/pardus-recovery/"
cp -r docs "$STAGE/usr/share/doc/pardus-recovery/"
cp COPYING "$STAGE/usr/share/doc/pardus-recovery/copyright"
chmod 755 "$STAGE/usr/bin/pardus-recovery" "$STAGE/usr/bin/pardus-recovery-gui" \
          "$STAGE/etc/grub.d/40_pardus_recovery" "$STAGE/usr/lib/pardus-recovery/"*.sh \
          "$STAGE/usr/share/pardus-recovery/initramfs-tools/hooks/pardus-recovery"
find "$STAGE" -type d -exec chmod 755 {} +
SIZE=$(du -sk "$STAGE" | cut -f1)

cat > "$STAGE/DEBIAN/control" <<CTL
Package: pardus-recovery
Version: $VER
Section: admin
Priority: optional
Architecture: all
Installed-Size: $SIZE
Depends: rsync, squashfs-tools, parted, util-linux, e2fsprogs, initramfs-tools, grub-common, python3, python3-gi, gir1.2-gtk-4.0, pkexec | policykit-1
Recommends: grub-efi-amd64 | grub-pc
Maintainer: BIL461 Grubu <bil461@example.com>
Description: Pardus icin recovery bolumu ve sistem geri yukleme araci
 Ayri, korumali bir kurtarma bolumu; GRUB'dan acilan Pardus'a ozel
 kurtarma ortami; geri yukleme noktasi olusturma/listeleme/dogrulama
 ve fabrika ayarlarina donme ozelliklerini tek pakette sunar.
 GTK4 yonetim arayuzu ve apt oncesi otomatik nokta destegi icerir.
CTL

cat > "$STAGE/DEBIAN/conffiles" <<CF
/etc/pardus-recovery/pardus-recovery.conf
/etc/pardus-recovery/excludes.conf
/etc/apt/apt.conf.d/80pardus-recovery
/etc/grub.d/40_pardus_recovery
CF

cat > "$STAGE/DEBIAN/postinst" <<'PI'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
    command -v systemctl >/dev/null 2>&1 && systemctl daemon-reload || true
    echo "Pardus Recovery kuruldu. Recovery bolumunu olusturmak icin:"
    echo "  sudo pardus-recovery setup --disk /dev/sdX --size 12G"
fi
exit 0
PI
cat > "$STAGE/DEBIAN/prerm" <<'PR'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
    command -v systemctl >/dev/null 2>&1 && systemctl disable --now pardus-recovery-auto.timer 2>/dev/null || true
fi
exit 0
PR
cat > "$STAGE/DEBIAN/postrm" <<'PO'
#!/bin/sh
set -e
case "$1" in
    remove|purge)
        # GRUB girdisi kalkmasi icin menuyu yenile (recovery bolumune dokunulmaz)
        if [ -f /etc/pardus-recovery/recovery.conf ] && command -v update-grub >/dev/null 2>&1; then
            update-grub || true
        fi
        command -v systemctl >/dev/null 2>&1 && systemctl daemon-reload || true
        ;;
esac
if [ "$1" = purge ]; then rm -rf /var/lib/pardus-recovery /etc/pardus-recovery /etc/default/grub.d/90-pardus-recovery.cfg; fi
exit 0
PO
chmod 755 "$STAGE/DEBIAN/postinst" "$STAGE/DEBIAN/prerm" "$STAGE/DEBIAN/postrm"
dpkg-deb --root-owner-group --build "$STAGE" "dist/$PKG.deb"
echo "Olusturuldu: dist/$PKG.deb"
