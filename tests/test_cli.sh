#!/bin/sh
# CLI testi: gecici dizinlerle (disk/GRUB gerektirmez).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export PR_LIBDIR="$ROOT/usr/lib/pardus-recovery" PR_SHARE="$ROOT/usr/share/pardus-recovery"
export PR_CONF_DIR="$T/conf" PR_STATE="$T/state" PR_STORE="$T/store" PR_SRC="$T/root" PR_RUN="$T/run"
export PR_LOCK="$T/lock" PR_INDEX="$T/index.tsv" PR_RSYNC_FLAGS="-aH --numeric-ids" PR_BOOT_SRC=""
mkdir -p "$PR_CONF_DIR" "$PR_STORE" "$PR_SRC/etc" "$PR_SRC/home/u" "$PR_SRC/tmp" "$PR_SRC/var/tmp"
cp "$ROOT/etc/pardus-recovery/excludes.conf" "$PR_CONF_DIR/"; touch "$PR_CONF_DIR/recovery.conf"
echo v1 > "$PR_SRC/etc/c"
CLI="sh $ROOT/usr/bin/pardus-recovery"
P=0; F=0
t() { if eval "$2"; then P=$((P+1)); echo "  [OK]   $1"; else F=$((F+1)); echo "  [FAIL] $1"; fi; }

t "help calisiyor"                  "$CLI help | grep -q 'Kullanim'"
t "kurulumsuz create reddedilir"    "! PR_CONF_DIR=$T/yok $CLI create >/dev/null 2>&1"
$CLI create -n "deneme" >/dev/null 2>&1
t "create nokta uretti"             "[ \$($CLI list --porcelain | wc -l) -eq 1 ]"
t "list ad iceriyor"                "$CLI list | grep -q deneme"
t "onbellek indeksi yazildi"        "[ -s $PR_INDEX ] && $CLI list --cached --porcelain | grep -q deneme"
ID=$($CLI list --porcelain | cut -f1)
t "verify basarili"                 "$CLI verify $ID >/dev/null 2>&1"
echo bozuk-surum > "$PR_SRC/etc/c"
t "restore --target yoksa reddedilir" "! $CLI restore $ID --yes >/dev/null 2>&1"
restore_ok() { $CLI restore "$ID" --target "$PR_SRC" --yes >/dev/null 2>&1; [ "$(cat "$PR_SRC/etc/c")" = v1 ]; }
t "restore --target calisir"        "restore_ok"
t "auto-snapshot aralik korumasi"   "$CLI auto-snapshot; $CLI auto-snapshot; [ \$($CLI list --porcelain | grep -c auto) -eq 1 ]"
t "auto-snapshot esik sonrasi calisir" "echo 0 > $PR_STATE/last-auto; sleep 1; $CLI auto-snapshot; [ \$($CLI list --porcelain | grep -c auto) -eq 2 ]"
t "delete calisir"                  "$CLI delete $ID --yes >/dev/null 2>&1 && ! $CLI list --porcelain | grep -q $ID"
t "bilinmeyen komut hata verir"     "! $CLI foo >/dev/null 2>&1"
t "kilit temizlendi"                "[ ! -d $PR_LOCK ]"
echo "CLI: $P basarili, $F basarisiz"; [ $F -eq 0 ]
