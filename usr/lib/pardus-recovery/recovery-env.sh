#!/bin/sh
# recovery-env.sh - Kurtarma ortami (initramfs icinde calisir)
# POSIX sh / busybox ash uyumlu, metin tabanli menu.

PR_RUN="${PR_RUN:-/run/pardus-recovery}"
PR_INDEX=""
export PR_RUN PR_INDEX
# shellcheck source=/dev/null
. "${PR_LIBDIR:-/usr/lib/pardus-recovery}/prlib.sh"

TARGET="${PR_TARGET:-/target}"
TARGET_OK=0

tty_sane() {
    if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
        stty echo echoe echok icanon icrnl 2>/dev/null || true
    fi
}
say()   { printf '%s\n' "$*"; }
pause() { tty_sane; printf '\nDevam etmek icin Enter tusuna basin...'; read -r _x; }
confirm_yes() { tty_sane; printf '%s\nOnaylamak icin EVET yazin: ' "$1"; read -r _a; [ "$_a" = "EVET" ]; }
banner() {
    if [ -t 1 ]; then
        printf '\033[2J\033[H\033[?25h' 2>/dev/null
    fi
    say "=============================================="
    say "        PARDUS RECOVERY - Kurtarma Ortami"
    say "=============================================="
}

env_wait_store() {
    _i=0
    while [ $_i -lt 30 ]; do
        blkid -L "$PR_LABEL" >/dev/null 2>&1 && return 0
        command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=2 2>/dev/null
        sleep 1; _i=$((_i + 1))
    done
    return 1
}

env_mount_extra() {
    [ -f "$TARGET/etc/fstab" ] || return 0
    while read -r _fs _mp _rest; do
        case "$_fs" in ''|'#'*) continue ;; esac
        case "$_mp" in /boot|/boot/efi) ;; *) continue ;; esac
        _dev=""
        case "$_fs" in
            UUID=*)  _dev=$(blkid -U "${_fs#UUID=}") ;;
            LABEL=*) _dev=$(blkid -L "${_fs#LABEL=}") ;;
            /dev/*)  _dev="$_fs" ;;
        esac
        [ -n "$_dev" ] || continue
        mkdir -p "$TARGET$_mp"
        mount "$_dev" "$TARGET$_mp" 2>/dev/null || pr_warn "$_mp baglanamadi ($_dev)"
    done < "$TARGET/etc/fstab"
}

env_mount_target() {
    _conf="$PR_STORE/recovery.conf"
    [ -f "$_conf" ] || { pr_err "recovery.conf bulunamadi."; return 1; }
    # shellcheck source=/dev/null
    . "$_conf"
    _dev=$(blkid -U "$PR_ROOT_UUID" 2>/dev/null)
    [ -n "$_dev" ] || { pr_err "Kok bolumu bulunamadi (UUID $PR_ROOT_UUID)."; return 1; }
    ROOT_DEV="$_dev"
    mkdir -p "$TARGET"
    if pr_mounted "$TARGET"; then TARGET_OK=1; return 0; fi
    if mount -o rw "$_dev" "$TARGET" 2>/dev/null; then
        env_mount_extra
        TARGET_OK=1
        return 0
    fi
    pr_err "Kok dosya sistemi baglanamadi ($_dev). Menuden 'dosya sistemi denetimi'ni deneyin."
    return 1
}

env_umount_all() {
    sync
    for _m in "$TARGET/boot/efi" "$TARGET/boot" "$TARGET"; do
        pr_mounted "$_m" && umount "$_m" 2>/dev/null
    done
    pr_store_umount
}

# Geri yuklenen kokte update-grub calistir (en iyi caba), indeksi yenile
env_finalize() {
    say "GRUB yapilandirmasi guncelleniyor..."
    for _d in dev proc sys run; do mount -o bind "/$_d" "$TARGET/$_d" 2>/dev/null; done
    if chroot "$TARGET" /usr/sbin/update-grub >/dev/null 2>&1; then
        say "GRUB guncellendi."
    else
        pr_warn "update-grub calismadi. Acilistan sonra 'sudo update-grub' calistirin."
    fi
    for _d in run sys proc dev; do pr_mounted "$TARGET/$_d" && umount "$TARGET/$_d" 2>/dev/null; done
    pr_index_update "$TARGET/var/lib/pardus-recovery/index.tsv"
}

pick_snapshot() {
    PICKED=""
    pr_snapshot_list > "$PR_RUN/snaps.tsv"
    if [ ! -s "$PR_RUN/snaps.tsv" ]; then say "Geri yukleme noktasi yok."; return 1; fi
    say ""
    printf '  %-3s %-16s %-8s %-19s %s\n' "No" "Kimlik" "Tur" "Tarih" "Ad"
    _n=0
    while IFS="$PR_TAB" read -r _id _ty _dt _nm _k _i _d _h; do
        _n=$((_n + 1))
        printf '  %-3s %-16s %-8s %-19s %s\n' "$_n" "$_id" "$_ty" "$_dt" "$_nm"
    done < "$PR_RUN/snaps.tsv"
    tty_sane
    printf '\nNumara secin (bos = iptal): '
    read -r _sel
    case "$_sel" in ''|*[!0-9]*) return 1 ;; esac
    PICKED=$(sed -n "${_sel}p" "$PR_RUN/snaps.tsv" | cut -f1)
    [ -n "$PICKED" ]
}

act_list() {
    pr_snapshot_list > "$PR_RUN/snaps.tsv"
    say ""
    printf '  %-16s %-8s %-19s %-9s %s\n' "Kimlik" "Tur" "Tarih" "Ek(MiB)" "Ad"
    while IFS="$PR_TAB" read -r _id _ty _dt _nm _k _i _d _h; do
        case "$_i" in ''|-|*[!0-9]*) _mb='-' ;; *) _mb=$((_i / 1024)) ;; esac
        printf '  %-16s %-8s %-19s %-9s %s\n' "$_id" "$_ty" "$_dt" "$_mb" "$_nm"
    done < "$PR_RUN/snaps.tsv"
}

act_restore() {
    pick_snapshot || return 0
    _id="$PICKED"
    tty_sane
    printf 'Saglama toplamlari once dogrulansin mi? [E/h]: '
    read -r _a
    case "$_a" in
        h|H) ;;
        *)
            pr_snapshot_verify "$_id"
            _rc=$?
            if [ $_rc -eq 1 ]; then say "Nokta bozuk; geri yukleme iptal edildi."; return 0; fi
            ;;
    esac
    _wh=no
    if [ "$(pr_meta_get "$PR_STORE/snapshots/$_id" WITH_HOME)" = yes ]; then
        tty_sane
        printf 'Bu nokta /home icerigini de iceriyor. /home da geri yuklensin mi? [e/H]: '
        read -r _a
        case "$_a" in e|E) _wh=yes ;; esac
    fi
    if [ "$_wh" = yes ]; then _hm="/home DA geri yuklenecek (guncel dosyalariniz silinebilir)."
    else _hm="Kisisel dosyalariniz (/home) degistirilmeyecek."; fi
    confirm_yes "Sistem $_id noktasina dondurulecek. $_hm" || { say "Iptal edildi."; return 0; }
    if pr_snapshot_restore "$_id" "$TARGET" "$_wh"; then
        env_finalize
        say ""; say "Geri yukleme tamamlandi. Yeniden baslatmak icin menuden 7'yi secin."
    else
        say "Geri yukleme BASARISIZ oldu."
    fi
}

act_factory() {
    _wh="$1"
    if [ "$_wh" = yes ]; then
        _m="TUM SISTEM VE /home DAHIL HER SEY silinip ilk kurulum durumuna donulecek."
    else
        _m="Sistem ilk kurulum durumuna donecek; /home korunacak (kullanici hesaplari kurulum aninin hesaplarina doner)."
    fi
    confirm_yes "$_m" || { say "Iptal edildi."; return 0; }
    if pr_factory_reset "$TARGET" "$_wh"; then
        env_finalize
        say ""; say "Fabrika sifirlama tamamlandi. Yeniden baslatmak icin menuden 7'yi secin."
    else
        say "Fabrika sifirlama BASARISIZ oldu."
    fi
}

act_verify() {
    pick_snapshot || return 0
    pr_snapshot_verify "$PICKED"
}

act_fsck() {
    [ -n "$ROOT_DEV" ] || { say "Kok bolum bilinmiyor."; return 0; }
    confirm_yes "$ROOT_DEV uzerinde dosya sistemi denetimi (e2fsck -f -y) yapilacak." || return 0
    pr_mounted "$TARGET" && { env_umount_all_target_only; }
    e2fsck -f -y "$ROOT_DEV"
    env_mount_target
}
env_umount_all_target_only() {
    for _m in "$TARGET/boot/efi" "$TARGET/boot" "$TARGET"; do
        pr_mounted "$_m" && umount "$_m" 2>/dev/null
    done
    TARGET_OK=0
}

env_main() {
    if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
        stty sane 2>/dev/null || true
    fi
    tty_sane
    banner
    say "Kurtarma bolumu araniyor..."
    if ! env_wait_store; then
        pr_err "'$PR_LABEL' etiketli bolum bulunamadi."
        say "Kabuk aciliyor; 'reboot -f' ile yeniden baslatabilirsiniz."
        sh; return
    fi
    pr_store_mount || { sh; return; }
    env_mount_target || say "UYARI: Kok dosya sistemi baglanamadi; yalniz sinirli islemler kullanilabilir."
    while :; do
        tty_sane
        banner
        if [ "$TARGET_OK" = 1 ]; then say "Hedef sistem: $ROOT_DEV (baglandi)"; else say "Hedef sistem: BAGLANAMADI"; fi
        say ""
        say "  1) Geri yukleme noktasindan geri don"
        say "  2) Fabrika ayarlarina don (kisisel dosyalari koru)"
        say "  3) Fabrika ayarlarina don (/home dahil HER SEYI sil)"
        say "  4) Geri yukleme noktalarini listele"
        say "  5) Bir noktanin butunlugunu dogrula"
        say "  6) Kok dosya sistemini denetle (fsck)"
        say "  7) Yeniden baslat"
        say "  8) Kabuk (gelismis)"
        say "  9) Kapat"
        tty_sane
        printf '\nSeciminiz: '
        read -r _c
        case "$_c" in
            1) if [ "$TARGET_OK" = 1 ]; then act_restore; else say "Hedef sistem bagli degil."; fi; pause ;;
            2) if [ "$TARGET_OK" = 1 ]; then act_factory no; else say "Hedef sistem bagli degil."; fi; pause ;;
            3) if [ "$TARGET_OK" = 1 ]; then act_factory yes; else say "Hedef sistem bagli degil."; fi; pause ;;
            4) act_list; pause ;;
            5) act_verify; pause ;;
            6) act_fsck; pause ;;
            7) env_umount_all; say "Yeniden baslatiliyor..."; reboot -f ;;
            8) say "Cikmak icin 'exit'."; sh; tty_sane ;;
            9) env_umount_all; say "Kapatiliyor..."; poweroff -f ;;
        esac
    done
}

# Dogrudan calistirildiginda menuyu baslat (test icin kaynak olarak da yuklenebilir)
if [ -z "$PR_ENV_NOAUTORUN" ]; then env_main; fi
