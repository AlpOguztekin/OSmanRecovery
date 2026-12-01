#!/bin/sh
# Gercek sistemde sure ve disk olcumu: sudo sh tests/measure.sh
[ "$(id -u)" -eq 0 ] || { echo "root gerekli"; exit 1; }
echo "== Nokta olusturma (artimli) =="
pardus-recovery create -n "olcum" | tail -n 2
echo "== Noktalar (EK_MiB = o noktanin ek disk kullanimi, SURE = olusturma suresi) =="
pardus-recovery list
echo "== Recovery bolumu doluluk =="
df -h "$(blkid -L PARDUS_RECOVERY)" 2>/dev/null || mount | grep pardus-recovery
