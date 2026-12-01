#!/bin/sh
# Kurtarma menusunun geri yukleme akisini (act_restore) sahte girdiyle test eder.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export PR_STORE="$T/store" PR_SRC="$T/root" PR_RUN="$T/run" PR_LOCK="$T/lock" PR_INDEX=""
export PR_EXCLUDES="$ROOT/etc/pardus-recovery/excludes.conf" PR_RSYNC_FLAGS="-aH --numeric-ids" PR_BOOT_SRC=""
export PR_LIBDIR="$ROOT/usr/lib/pardus-recovery" PR_ENV_NOAUTORUN=1 PR_TARGET="$T/root"
mkdir -p "$PR_STORE" "$PR_SRC/etc" "$PR_SRC/home/u" "$PR_SRC/tmp" "$PR_SRC/var/tmp"
echo eski > "$PR_SRC/etc/c"; echo belge > "$PR_SRC/home/u/f"
. "$ROOT/usr/lib/pardus-recovery/recovery-env.sh"
pr_snapshot_create "t" manual no >/dev/null
echo bozuldu > "$PR_SRC/etc/c"; rm -rf "$PR_SRC/tmp"
env_finalize() { :; }
# girdi: 1. nokta, dogrula (Enter=E), onay EVET
printf '1\n\nEVET\n' | act_restore >/dev/null 2>&1
[ "$(cat "$PR_SRC/etc/c")" = eski ] && [ -f "$PR_SRC/home/u/f" ] && [ -d "$PR_SRC/tmp" ] \
  && echo "[OK]   menu geri yukleme akisi" || { echo "[FAIL] menu geri yukleme akisi"; exit 1; }
# yanlis onay -> degisiklik yok
echo bozuldu2 > "$PR_SRC/etc/c"
printf '1\n\nhayir\n' | act_restore >/dev/null 2>&1
[ "$(cat "$PR_SRC/etc/c")" = bozuldu2 ] && echo "[OK]   onay verilmezse geri yukleme yapilmaz" || { echo "[FAIL] onay kontrolu"; exit 1; }
