#!/bin/sh
# SADECE SANAL MAKINEDE: demo icin sistemi acilmaz hale getirir (masaustu/oturum yoneticisi bozulur).
[ "$1" = "--i-know-this-is-a-vm" ] || { echo "Kullanim: sh $0 --i-know-this-is-a-vm"; exit 1; }
[ "$(id -u)" -eq 0 ] || { echo "root gerekli"; exit 1; }
rm -rf /usr/share/xsessions /usr/share/wayland-sessions /etc/lightdm /etc/gdm3 2>/dev/null
rm -f /usr/sbin/lightdm /usr/sbin/gdm3 2>/dev/null
echo "Oturum yoneticisi bozuldu. Yeniden baslatin ve GRUB'dan 'Pardus Recovery' secin."
