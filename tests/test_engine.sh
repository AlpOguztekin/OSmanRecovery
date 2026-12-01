#!/bin/sh
# Motor testleri: gercek disk/GRUB gerektirmez, gecici dizinlerle calisir.
# Kullanim: sh tests/test_engine.sh   (dash, bash veya busybox sh ile)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export PR_STORE="$T/store" PR_SRC="$T/root" PR_RUN="$T/run" PR_LOCK="$T/lock"
export PR_INDEX="$T/index.tsv" PR_EXCLUDES="$ROOT/etc/pardus-recovery/excludes.conf"
export PR_RSYNC_FLAGS="-aH --numeric-ids" PR_BOOT_SRC=""
. "$ROOT/usr/lib/pardus-recovery/prlib.sh"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  [OK]   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  [FAIL] $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

R="$PR_SRC"
mkdir -p "$R/etc" "$R/usr/bin" "$R/home/ali" "$R/proc" "$R/tmp" "$R/var/tmp" "$R/boot"
echo "ayar=eski"   > "$R/etc/config"
echo "uygulama-v1" > "$R/usr/bin/app"
echo "buyuk dosya degismeyen" > "$R/usr/bin/stable"
echo "belge-v1"    > "$R/home/ali/belge.txt"
echo "gecici"      > "$R/tmp/x"
ln -s app "$R/usr/bin/app-link"
mkdir -p "$PR_STORE"

echo "== 1. Nokta olusturma"
pr_snapshot_create "ilk" initial no >/dev/null; A=$PR_LAST_ID
check "nokta dizini var"            "[ -d $PR_STORE/snapshots/$A/rootfs ]"
check "/home dislandi"              "[ ! -e $PR_STORE/snapshots/$A/rootfs/home/ali ]"
check "/tmp icerigi dislandi"       "[ ! -e $PR_STORE/snapshots/$A/rootfs/tmp/x ]"
check "sembolik baglanti korundu"   "[ -L $PR_STORE/snapshots/$A/rootfs/usr/bin/app-link ]"
check "meta okunuyor (TYPE)"        "[ \"\$(pr_meta_get $PR_STORE/snapshots/$A TYPE)\" = initial ]"
check "dogrulama basarili"          "pr_snapshot_verify $A >/dev/null"

echo "== 2. Artimli nokta (hardlink)"
sleep 1
echo "ayar=yeni"   > "$R/etc/config"
rm "$R/usr/bin/app"
echo "yeni" > "$R/usr/bin/new"
echo "belge-v2"    > "$R/home/ali/belge.txt"
pr_snapshot_create "ikinci" manual no >/dev/null; B=$PR_LAST_ID
IA=$(stat -c %i "$PR_STORE/snapshots/$A/rootfs/usr/bin/stable")
IB=$(stat -c %i "$PR_STORE/snapshots/$B/rootfs/usr/bin/stable")
check "degismeyen dosya paylasildi (ayni inode)" "[ $IA = $IB ]"
check "degisen dosya ayri kopya"    "[ \"\$(cat $PR_STORE/snapshots/$B/rootfs/etc/config)\" = ayar=yeni ]"
check "listede 2 nokta var"         "[ \$(pr_snapshot_list | wc -l) -eq 2 ]"

echo "== 3. Geri yukleme (A noktasina)"
pr_snapshot_restore "$A" "$R" no >/dev/null
check "silinen dosya geri geldi"    "[ -f $R/usr/bin/app ]"
check "ayar eski haline dondu"      "[ \"\$(cat $R/etc/config)\" = ayar=eski ]"
check "sonradan eklenen dosya silindi" "[ ! -e $R/usr/bin/new ]"
check "/home DEGISMEDEN korundu"    "[ \"\$(cat $R/home/ali/belge.txt)\" = belge-v2 ]"
check "/tmp ve /proc dizinleri var" "[ -d $R/tmp ] && [ -d $R/proc ]"
check "/tmp 1777"                   "[ \"\$(stat -c %a $R/tmp)\" = 1777 ]"

echo "== 4. Bozulma tespiti"
chmod u+w "$PR_STORE/snapshots/$B/rootfs/etc/config"
echo "bozuk" >> "$PR_STORE/snapshots/$B/rootfs/etc/config"
pr_snapshot_verify "$B" >/dev/null 2>&1; rc=$?
check "bozuk nokta dogrulamada yakalandi" "[ $rc -eq 1 ]"

echo "== 5. Silme (A hardlink paylasimi bozulmamali)"
pr_snapshot_delete "$B"
check "B silindi"                   "[ ! -d $PR_STORE/snapshots/$B ]"
check "A saglam kaldi"              "pr_snapshot_verify $A >/dev/null"

echo "== 6. /home dahil nokta ve geri yukleme"
sleep 1
pr_snapshot_create "home dahil" manual yes >/dev/null; H=$PR_LAST_ID
echo "belge-v3" > "$R/home/ali/belge.txt"
pr_snapshot_restore "$H" "$R" yes >/dev/null
check "--with-home ile /home geri geldi" "[ \"\$(cat $R/home/ali/belge.txt)\" = belge-v2 ]"

echo "== 7. Budama"
export PR_KEEP_MANUAL=1
sleep 1; pr_snapshot_create "m1" manual no >/dev/null
sleep 1; pr_snapshot_create "m2" manual no >/dev/null
pr_prune >/dev/null
N=$(pr_snapshot_list | awk -F'\t' '$2=="manual"' | wc -l)
check "yalniz 1 elle nokta kaldi"   "[ $N -eq 1 ]"
check "initial silinmedi"           "[ -d $PR_STORE/snapshots/$A ]"
export PR_KEEP_MANUAL=10

echo "== 8. Fabrika sifirlama (dizin imaji ile)"
F="$T/factory-img"; mkdir -p "$F/etc" "$F/usr/bin" "$F/home" "$F/etc/skel"
echo "fabrika" > "$F/etc/config"; echo "app0" > "$F/usr/bin/app"
echo "ali:x:1000:1000::/home/ali:/bin/sh" > "$F/etc/passwd"; echo ".bashrc" > "$F/etc/skel/.bashrc"
export PR_FACTORY_IMG="$F"
echo "kirli" > "$R/usr/bin/yabanci"
pr_factory_reset "$R" no >/dev/null
check "fabrika ayari geldi"         "[ \"\$(cat $R/etc/config)\" = fabrika ]"
check "yabanci dosya silindi"       "[ ! -e $R/usr/bin/yabanci ]"
check "/home korundu (wipe yok)"    "[ -f $R/home/ali/belge.txt ]"
pr_factory_reset "$R" yes >/dev/null
check "/home temizlendi"            "[ ! -e $R/home/ali/belge.txt ]"
check "fabrika kullanicisinin evi yeniden olustu (skel)" "[ -f $R/home/ali/.bashrc ]"
unset PR_FACTORY_IMG

echo "== 9. Fabrika imaji uretimi (mksquashfs)"
if command -v mksquashfs >/dev/null 2>&1; then
  rm -rf "$R"; mkdir -p "$R/etc" "$R/home/ali" "$R/proc" "$R/tmp" "$R/var/tmp" "$R/usr"
  echo x > "$R/etc/a"; echo y > "$R/home/ali/gizli"; echo z > "$R/proc/p"
  pr_factory_create >/dev/null
  check "factory.squashfs olustu"   "[ -s $PR_STORE/factory/factory.squashfs ]"
  check "sha256 dosyasi var"        "[ -s $PR_STORE/factory/factory.squashfs.sha256 ]"
  L=$(unsquashfs -l "$PR_STORE/factory/factory.squashfs" 2>/dev/null)
  check "imaj /etc/a iceriyor"      "echo \"\$L\" | grep -q 'etc/a'"
  check "imaj /home icerigini icermiyor" "! echo \"\$L\" | grep -q 'home/ali/gizli'"
  check "imaj /proc icerigini icermiyor" "! echo \"\$L\" | grep -q 'proc/p'"
  check "bos /tmp dizini tanimli"   "echo \"\$L\" | grep -q 'squashfs-root/tmp\$'"
else echo "  (mksquashfs yok, atlandi)"; fi

echo; echo "Sonuc: $PASS basarili, $FAIL basarisiz"
[ $FAIL -eq 0 ]
