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

# TTY'de -echo acik olsa bile menude girilen numara ekranda gorunmeli
if command -v python3 >/dev/null 2>&1; then
    ROOT="$ROOT" python3 - <<'PY' || { echo "[FAIL] tty girdi yankisi (echo)"; exit 1; }
import os, pty, select, subprocess, sys, termios, time

master, slave = pty.openpty()
attrs = termios.tcgetattr(slave)
attrs[3] &= ~(termios.ECHO | termios.ICANON)
attrs[0] &= ~termios.ICRNL
termios.tcsetattr(slave, termios.TCSANOW, attrs)

env = os.environ.copy()
env["PR_ENV_NOAUTORUN"] = "1"
script = (
    '. "$ROOT/usr/lib/pardus-recovery/recovery-env.sh"\n'
    'env_wait_store() { return 0; }\n'
    'pr_store_mount() { return 0; }\n'
    'env_mount_target() { TARGET_OK=1; ROOT_DEV=/dev/null; return 0; }\n'
    'act_restore() { say "OPT1_OK"; exit 0; }\n'
    'env_main\n'
)
p = subprocess.Popen(
    ["/bin/sh", "-c", script],
    stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True,
)
os.close(slave)

def read_until(needle, timeout=3.0):
    buf = b""
    end = time.time() + timeout
    while time.time() < end:
        r, _, _ = select.select([master], [], [], 0.1)
        if not r:
            continue
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        if needle in buf:
            break
    return buf

prompt = read_until(b"Seciminiz: ")
assert b"Seciminiz: " in prompt, f"prompt missing: {prompt!r}"

os.write(master, b"1")
echoed = read_until(b"1", timeout=1.0)
assert b"1" in echoed, f"typed '1' was not echoed: {echoed!r}"

os.write(master, b"\r")
after = read_until(b"OPT1_OK", timeout=2.0)
assert b"OPT1_OK" in after, f"option 1 not selected: {after!r}"

p.wait(timeout=3)
os.close(master)
PY
    echo "[OK]   tty girdi yankisi (echo) korunuyor"
fi
