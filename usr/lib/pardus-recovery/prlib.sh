#!/bin/sh
# prlib.sh - Pardus Recovery cekirdek kitapligi
# POSIX sh (dash ve busybox ash uyumlu). Hem ana sistemdeki CLI hem de
# kurtarma ortami (initramfs) tarafindan kullanilir.

PR_VERSION="0.1.0"
PR_CONF_DIR="${PR_CONF_DIR:-/etc/pardus-recovery}"
PR_LABEL="${PR_LABEL:-PARDUS_RECOVERY}"
PR_RUN="${PR_RUN:-/run/pardus-recovery}"
PR_SRC="${PR_SRC:-/}"
PR_EXCLUDES="${PR_EXCLUDES:-$PR_CONF_DIR/excludes.conf}"
PR_RSYNC_FLAGS="${PR_RSYNC_FLAGS:--aHAX --numeric-ids}"
PR_KEEP_MANUAL="${PR_KEEP_MANUAL:-10}"
PR_KEEP_AUTO="${PR_KEEP_AUTO:-5}"
PR_MANIFEST="${PR_MANIFEST:-full}"
PR_INDEX="${PR_INDEX-/var/lib/pardus-recovery/index.tsv}"
PR_LOCK="${PR_LOCK:-/run/pardus-recovery.lock}"
PR_STORE="${PR_STORE:-}"
PR_STORE_MOUNTED=0
PR_LOCKED=0
PR_TAB=$(printf '\t')

mkdir -p "$PR_RUN" 2>/dev/null

pr_msg()  { printf '%s\n' "$*"; }
pr_warn() { printf 'UYARI: %s\n' "$*" >&2; }
pr_err()  { printf 'HATA: %s\n' "$*" >&2; }
pr_nz()   { if [ -n "$1" ]; then printf '%s' "$1"; else printf '%s' '-'; fi; }

pr_valid_id() { printf '%s' "$1" | grep -Eq '^[0-9]{8}-[0-9]{6}$'; }
pr_mounted()  { grep -q " $1 " /proc/mounts 2>/dev/null; }

# ---------------------------------------------------------------- kilit
pr_lock() {
    if mkdir "$PR_LOCK" 2>/dev/null; then
        PR_LOCKED=1
        return 0
    fi
    pr_err "Baska bir Pardus Recovery islemi calisiyor ($PR_LOCK)."
    return 1
}
pr_unlock() {
    if [ "$PR_LOCKED" = 1 ]; then rmdir "$PR_LOCK" 2>/dev/null; PR_LOCKED=0; fi
}

# ------------------------------------------------------ recovery bolumu
pr_store_mount() {
    if [ -n "$PR_STORE" ]; then
        mkdir -p "$PR_STORE/snapshots" "$PR_STORE/factory" || return 1
        return 0
    fi
    _dev=$(blkid -L "$PR_LABEL" 2>/dev/null)
    if [ -z "$_dev" ]; then
        pr_err "'$PR_LABEL' etiketli kurtarma bolumu bulunamadi."
        return 1
    fi
    _mp="$PR_RUN/store"
    mkdir -p "$_mp"
    if ! pr_mounted "$_mp"; then
        if ! mount -o rw "$_dev" "$_mp"; then
            pr_err "Kurtarma bolumu baglanamadi: $_dev"
            return 1
        fi
        PR_STORE_MOUNTED=1
    fi
    PR_STORE="$_mp"
    mkdir -p "$PR_STORE/snapshots" "$PR_STORE/factory"
}
pr_store_umount() {
    if [ "$PR_STORE_MOUNTED" = 1 ]; then
        sync
        umount "$PR_STORE" 2>/dev/null
        PR_STORE_MOUNTED=0
        PR_STORE=""
    fi
}

# ------------------------------------------------------- dislama listesi
# $1 = yes ise /home da dahil edilir (dislama listesinden /home satirlari cikarilir)
pr_excl() {
    _f="$PR_RUN/excl.$$"
    if [ "$1" = yes ]; then
        grep -v '^[[:space:]]*/home' "$PR_EXCLUDES" > "$_f"
    else
        cp "$PR_EXCLUDES" "$_f"
    fi
    printf '%s' "$_f"
}

# ------------------------------------------------------------- nokta bilgisi
pr_meta_get() { sed -n "s/^$2=//p" "$1/meta" 2>/dev/null | head -n 1; }

pr_snapshot_ids() {
    ls -1 "$PR_STORE/snapshots" 2>/dev/null | grep -E '^[0-9]{8}-[0-9]{6}$' | sort
}
pr_latest_id() { pr_snapshot_ids | tail -n 1; }

# Cikti: kimlik<TAB>tur<TAB>tarih<TAB>ad<TAB>cekirdek<TAB>ek_KiB<TAB>sure_s<TAB>home
# Bos alan kalmasin diye '-' kullanilir.
pr_snapshot_list() {
    for _id in $(pr_snapshot_ids); do
        _d="$PR_STORE/snapshots/$_id"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_id" \
            "$(pr_nz "$(pr_meta_get "$_d" TYPE)")" \
            "$(pr_nz "$(pr_meta_get "$_d" DATE)")" \
            "$(pr_nz "$(pr_meta_get "$_d" NAME)")" \
            "$(pr_nz "$(pr_meta_get "$_d" KERNEL)")" \
            "$(pr_nz "$(pr_meta_get "$_d" INC_KB)")" \
            "$(pr_nz "$(pr_meta_get "$_d" DURATION)")" \
            "$(pr_nz "$(pr_meta_get "$_d" WITH_HOME)")"
    done
}

# GUI'nin root olmadan okuyabilmesi icin onbellek dizini
pr_index_update() {
    _p="${1:-$PR_INDEX}"
    [ -n "$_p" ] || return 0
    mkdir -p "$(dirname "$_p")" 2>/dev/null
    if pr_snapshot_list > "$_p.tmp"; then
        mv "$_p.tmp" "$_p" && chmod 644 "$_p"
    fi
}

pr_boot_src() {
    if [ -n "${PR_BOOT_SRC+x}" ]; then
        printf '%s' "$PR_BOOT_SRC"
    elif [ "$PR_SRC" = "/" ] && pr_mounted /boot; then
        printf '/boot'
    fi
}

# ------------------------------------------------------------ nokta olustur
# $1 ad, $2 tur (manual|auto|initial), $3 yes|no (/home dahil)
pr_snapshot_create() {
    _name=$(printf '%s' "$1" | tr '\t\r\n' '   ')
    _type="${2:-manual}"
    _home="${3:-no}"
    _s="$PR_STORE/snapshots"
    mkdir -p "$_s" || return 1
    _newid=$(date '+%Y%m%d-%H%M%S')
    while [ -e "$_s/$_newid" ]; do sleep 1; _newid=$(date '+%Y%m%d-%H%M%S'); done
    _tmp="$_s/.tmp-$_newid"
    _prev=$(pr_latest_id)
    rm -rf "$_tmp"
    mkdir -p "$_tmp/rootfs" || return 1
    _link=""
    [ -n "$_prev" ] && _link="--link-dest=$_s/$_prev/rootfs"
    _ex=$(pr_excl "$_home")
    _t0=$(date +%s)
    pr_msg "Geri yukleme noktasi olusturuluyor: $_newid ($_type)"
    # shellcheck disable=SC2086
    rsync $PR_RSYNC_FLAGS -x $_link --exclude-from="$_ex" "${PR_SRC%/}/" "$_tmp/rootfs/"
    _rc=$?
    rm -f "$_ex"
    if [ $_rc -ne 0 ] && [ $_rc -ne 24 ]; then
        pr_err "rsync basarisiz (kod $_rc)."
        rm -rf "$_tmp"
        return 1
    fi

    # /boot ayri bolumse onu da al
    _bsrc=$(pr_boot_src)
    if [ -n "$_bsrc" ]; then
        mkdir -p "$_tmp/boot"
        _blink=""
        [ -n "$_prev" ] && [ -d "$_s/$_prev/boot" ] && _blink="--link-dest=$_s/$_prev/boot"
        _bex="$PR_RUN/bexcl.$$"
        printf '/efi/*\n' > "$_bex"
        # shellcheck disable=SC2086
        rsync $PR_RSYNC_FLAGS -x $_blink --exclude-from="$_bex" "$_bsrc/" "$_tmp/boot/"
        _rc=$?
        rm -f "$_bex"
        if [ $_rc -ne 0 ] && [ $_rc -ne 24 ]; then
            pr_err "/boot yedeklenemedi (kod $_rc)."
            rm -rf "$_tmp"
            return 1
        fi
    fi

    if [ "$PR_MANIFEST" = full ]; then
        pr_msg "Saglama toplamlari hesaplaniyor..."
        _dirs="rootfs"
        [ -d "$_tmp/boot" ] && _dirs="rootfs boot"
        # shellcheck disable=SC2086
        (cd "$_tmp" && find $_dirs -type f -print0 | xargs -0 sha256sum) > "$_tmp/manifest.sha256" 2>/dev/null
    fi

    _t1=$(date +%s)
    if [ -n "$_prev" ]; then
        _inc=$(du -sk "$_s/$_prev" "$_tmp" 2>/dev/null | tail -n 1 | cut -f1)
    else
        _inc=$(du -sk "$_tmp" 2>/dev/null | cut -f1)
    fi
    {
        printf 'ID=%s\n' "$_newid"
        printf 'NAME=%s\n' "$_name"
        printf 'TYPE=%s\n' "$_type"
        printf 'DATE=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
        printf 'EPOCH=%s\n' "$_t1"
        printf 'KERNEL=%s\n' "$(uname -r)"
        printf 'WITH_HOME=%s\n' "$_home"
        printf 'INC_KB=%s\n' "$_inc"
        printf 'DURATION=%s\n' "$((_t1 - _t0))"
    } > "$_tmp/meta"
    mv "$_tmp" "$_s/$_newid" || return 1
    PR_LAST_ID="$_newid"
    pr_msg "Tamam: $_newid (ek disk: ${_inc} KiB, sure: $((_t1 - _t0)) sn)"
    return 0
}

# ---------------------------------------------------------------- dogrula
# Donus: 0 basarili, 1 hatali/yok, 2 saglama listesi yok
pr_snapshot_verify() {
    pr_valid_id "$1" || { pr_err "Gecersiz nokta kimligi: $1"; return 1; }
    _d="$PR_STORE/snapshots/$1"
    [ -d "$_d" ] || { pr_err "Nokta bulunamadi: $1"; return 1; }
    if [ ! -f "$_d/manifest.sha256" ]; then
        pr_warn "Bu noktada saglama listesi yok (PR_MANIFEST=none ile olusturulmus)."
        return 2
    fi
    _o="$PR_RUN/verify.$$"
    (cd "$_d" && sha256sum -c manifest.sha256) > "$_o" 2>&1
    _rc=$?
    if [ $_rc -eq 0 ]; then
        pr_msg "Dogrulama basarili: $1"
        rm -f "$_o"
        return 0
    fi
    pr_err "Dogrulama BASARISIZ: $1"
    grep -v ': OK$' "$_o" | head -n 20 >&2
    rm -f "$_o"
    return 1
}

# ------------------------------------------------------------------- sil
pr_snapshot_delete() {
    pr_valid_id "$1" || { pr_err "Gecersiz nokta kimligi: $1"; return 1; }
    [ -d "$PR_STORE/snapshots/$1" ] || { pr_err "Nokta bulunamadi: $1"; return 1; }
    rm -rf "$PR_STORE/snapshots/$1"
}

# Her tur icin en yeni N noktayi tut (initial asla silinmez)
pr_prune() {
    for _ty in manual auto; do
        if [ "$_ty" = manual ]; then _keep="$PR_KEEP_MANUAL"; else _keep="$PR_KEEP_AUTO"; fi
        _n=0
        for _id in $(pr_snapshot_ids | sort -r); do
            [ "$(pr_meta_get "$PR_STORE/snapshots/$_id" TYPE)" = "$_ty" ] || continue
            _n=$((_n + 1))
            if [ "$_n" -gt "$_keep" ]; then
                pr_msg "Eski nokta siliniyor: $_id"
                pr_snapshot_delete "$_id"
            fi
        done
    done
}

# ------------------------------------------------------------ geri yukle
pr_fix_dirs() {
    _t="${1%/}"
    for _p in proc sys dev run mnt media home var/tmp tmp; do mkdir -p "$_t/$_p"; done
    chmod 1777 "$_t/tmp" "$_t/var/tmp" 2>/dev/null
    return 0
}

# $1 kimlik, $2 hedef kok dizin, $3 yes|no (/home da geri yuklensin)
pr_snapshot_restore() {
    pr_valid_id "$1" || { pr_err "Gecersiz nokta kimligi: $1"; return 1; }
    _d="$PR_STORE/snapshots/$1"
    [ -d "$_d/rootfs" ] || { pr_err "Nokta bulunamadi: $1"; return 1; }
    [ -d "$2" ] || { pr_err "Hedef dizin yok: $2"; return 1; }
    _tgt="${2%/}"
    _use=no
    if [ "$3" = yes ]; then
        if [ "$(pr_meta_get "$_d" WITH_HOME)" = yes ]; then
            _use=yes
        else
            pr_warn "Bu noktada /home yok; /home'a dokunulmayacak."
        fi
    fi
    _ex=$(pr_excl "$_use")
    # /boot ayri bolumde yedeklendiyse kok geri yuklemesinde /boot'a dokunma
    [ -d "$_d/boot" ] && printf '/boot/*\n' >> "$_ex"
    pr_msg "Geri yukleniyor: $1 -> ${_tgt:-/}"
    # shellcheck disable=SC2086
    rsync $PR_RSYNC_FLAGS --delete --exclude-from="$_ex" "$_d/rootfs/" "$_tgt/"
    _rc=$?
    rm -f "$_ex"
    if [ $_rc -ne 0 ] && [ $_rc -ne 24 ]; then
        pr_err "Geri yukleme basarisiz (rsync kodu $_rc)."
        return 1
    fi
    if [ -d "$_d/boot" ] && [ -d "$_tgt/boot" ]; then
        _bex="$PR_RUN/bexcl.$$"
        printf '/efi/*\n' > "$_bex"
        # shellcheck disable=SC2086
        rsync $PR_RSYNC_FLAGS --delete --exclude-from="$_bex" "$_d/boot/" "$_tgt/boot/"
        _rc=$?
        rm -f "$_bex"
        if [ $_rc -ne 0 ] && [ $_rc -ne 24 ]; then
            pr_err "/boot geri yuklenemedi (rsync kodu $_rc)."
            return 1
        fi
    fi
    pr_fix_dirs "$_tgt"
    pr_msg "Geri yukleme tamamlandi."
    return 0
}

# ------------------------------------------------------------- fabrika imaji
# dislama listesinden mksquashfs -ef listesi ve -p (bos dizin) tanimlari uretir
pr_factory_create() {
    _out="$PR_STORE/factory"
    mkdir -p "$_out" || return 1
    _ef="$PR_RUN/factory.ef"
    : > "$_ef"
    set --
    while IFS= read -r _line; do
        case "$_line" in
            ''|'#'*) continue ;;
            /*/\*)
                _p="${_line#/}"; _p="${_p%/\*}"
                printf '%s\n' "$_p" >> "$_ef"
                _mode=755
                if [ "$_p" = tmp ] || [ "$_p" = var/tmp ]; then _mode=1777; fi
                set -- "$@" -p "$_p d $_mode 0 0"
                ;;
            *\**) continue ;;
            /*) printf '%s\n' "${_line#/}" >> "$_ef" ;;
        esac
    done < "$PR_EXCLUDES"

    pr_msg "Fabrika imaji olusturuluyor (zaman alabilir)..."
    _img="$_out/factory.squashfs"
    rm -f "$_img.new"
    if ! mksquashfs "${PR_SRC%/}/" "$_img.new" -noappend -comp zstd -Xcompression-level 6 -ef "$_ef" "$@" >/dev/null 2>&1; then
        pr_warn "zstd kullanilamadi, gzip ile deneniyor."
        rm -f "$_img.new"
        if ! mksquashfs "${PR_SRC%/}/" "$_img.new" -noappend -comp gzip -ef "$_ef" "$@" >/dev/null 2>&1; then
            pr_err "mksquashfs basarisiz."
            rm -f "$_img.new" "$_ef"
            return 1
        fi
    fi
    rm -f "$_ef"
    mv "$_img.new" "$_img"
    (cd "$_out" && sha256sum factory.squashfs > factory.squashfs.sha256)
    {
        printf 'DATE=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
        printf 'KERNEL=%s\n' "$(uname -r)"
        printf 'SIZE_KB=%s\n' "$(du -sk "$_img" | cut -f1)"
    } > "$_out/factory.meta"
    pr_msg "Fabrika imaji hazir."
}

pr_wipe_home() {
    _h="${1%/}/home"
    [ -d "$_h" ] || return 0
    for _f in "$_h"/* "$_h"/.[!.]* "$_h"/..?*; do
        if [ -e "$_f" ] || [ -L "$_f" ]; then rm -rf "$_f"; fi
    done
}

# Fabrika kullanicilari (uid>=1000, /home/..) icin bos ev dizinlerini /etc/skel ile olustur
pr_recreate_homes() {
    _t="${1%/}"
    [ -f "$_t/etc/passwd" ] || return 0
    while IFS=: read -r _u _x _uid _gid _g _hd _sh; do
        case "$_hd" in /home/?*) ;; *) continue ;; esac
        [ "$_uid" -ge 1000 ] 2>/dev/null || continue
        [ "$_uid" -lt 65534 ] || continue
        mkdir -p "$_t$_hd"
        [ -d "$_t/etc/skel" ] && cp -a "$_t/etc/skel/." "$_t$_hd/" 2>/dev/null
        chown -R "$_uid:$_gid" "$_t$_hd" 2>/dev/null
        chmod 700 "$_t$_hd"
    done < "$_t/etc/passwd"
}

# $1 hedef kok dizin, $2 yes|no (/home de silinsin)
# PR_FACTORY_IMG bir dizin ise (test) dogrudan o kullanilir.
pr_factory_reset() {
    _tgt="${1%/}"
    _img="${PR_FACTORY_IMG:-$PR_STORE/factory/factory.squashfs}"
    [ -e "$_img" ] || { pr_err "Fabrika imaji yok: $_img"; return 1; }
    [ -d "$1" ] || { pr_err "Hedef dizin yok: $1"; return 1; }
    _mp=""
    if [ -d "$_img" ]; then
        _src="$_img"
    else
        if [ -f "$_img.sha256" ] && [ -z "$PR_SKIP_VERIFY" ]; then
            pr_msg "Fabrika imaji dogrulaniyor..."
            if ! (cd "$(dirname "$_img")" && sha256sum -c "$(basename "$_img").sha256" >/dev/null 2>&1); then
                pr_err "Fabrika imajinin saglama toplami uyusmuyor."
                return 1
            fi
        fi
        _mp="$PR_RUN/factory-mnt"
        mkdir -p "$_mp"
        if ! mount -t squashfs -o loop,ro "$_img" "$_mp"; then
            pr_err "Fabrika imaji baglanamadi."
            return 1
        fi
        _src="$_mp"
    fi
    _ex=$(pr_excl no)
    pr_msg "Fabrika durumu geri yukleniyor..."
    # shellcheck disable=SC2086
    rsync $PR_RSYNC_FLAGS --delete --exclude-from="$_ex" "$_src/" "$_tgt/"
    _rc=$?
    rm -f "$_ex"
    [ -n "$_mp" ] && umount "$_mp" 2>/dev/null
    if [ $_rc -ne 0 ] && [ $_rc -ne 24 ]; then
        pr_err "Fabrika sifirlama basarisiz (rsync kodu $_rc)."
        return 1
    fi
    if [ "$2" = yes ]; then
        pr_msg "/home temizleniyor ve fabrika kullanicilari yeniden olusturuluyor..."
        pr_wipe_home "$_tgt"
    fi
    pr_fix_dirs "$_tgt"
    [ "$2" = yes ] && pr_recreate_homes "$_tgt"
    pr_msg "Fabrika sifirlama tamamlandi."
    return 0
}
