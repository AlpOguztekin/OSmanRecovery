# Mimari

## Disk düzeni
```
 +--------+---------------+------------------+--------------------+--------+
 |  ESP   |  Pardus kök   |  (swap)          |  PARDUS_RECOVERY   |        |
 | (UEFI) |  ext4         |                  |  ext4, ~12 GB      |        |
 +--------+---------------+------------------+--------------------+--------+
                                               /boot/vmlinuz, initrd.img   (kurtarma çekirdeği + özel initramfs)
                                               /factory/factory.squashfs   (+ .sha256, factory.meta)
                                               /snapshots/<kimlik>/{rootfs,boot?,meta,manifest.sha256}
                                               /recovery.conf              (kök UUID, çekirdek argümanları)
```

## Bileşenler
| Bileşen | Dosya | Görev |
|---|---|---|
| Çekirdek kitaplığı | `usr/lib/pardus-recovery/prlib.sh` | Nokta oluştur/listele/doğrula/sil/geri yükle, fabrika imajı, budama. POSIX sh: dash ve busybox ash'te çalışır, böylece ana sistemde de kurtarma ortamında da **aynı kod** kullanılır. |
| CLI | `usr/bin/pardus-recovery` | setup, create, list, verify, delete, prune, rebuild, reboot-to-recovery, otomatik nokta. |
| Kurtarma ortamı | `usr/lib/pardus-recovery/recovery-env.sh` + `usr/share/pardus-recovery/initramfs-tools/` | `boot=recovery` ile açılan, initramfs içinde çalışan metin menüsü. |
| GRUB girdisi | `etc/grub.d/40_pardus_recovery` | Etiket ile (`search --label`) recovery bölümünü bulur, çekirdek+initrd yükler. |
| Arayüz | `usr/bin/pardus-recovery-gui` | GTK4/PyGObject; listeyi önbellekten okur, değiştiren işlemleri `pkexec` ile çalıştırır. |
| Otomasyon | `etc/apt/apt.conf.d/80pardus-recovery`, `pardus-recovery-auto.timer` | apt öncesi ve haftalık otomatik nokta. |

## Açılış ve geri yükleme akışı
```
GRUB menü -> "Pardus Recovery" -> recovery bölümündeki vmlinuz + initrd.img
   -> init (initramfs-tools) -> boot=recovery -> scripts/recovery: mountroot()
   -> recovery-env.sh: bölümü etiketle bul -> store bağla (/run/pardus-recovery/store)
   -> recovery.conf'taki UUID ile kök bölümü /target'a bağla (+ fstab'taki /boot, /boot/efi)
   -> menü -> prlib: rsync --delete (snapshot/rootfs -> /target) -> chroot update-grub -> yeniden başlat
```
Kurtarma ortamı **ana sistemin çekirdeğine/kök dosya sistemine bağımlı değildir**: çekirdek, sürücü modülleri
(MODULES=most), rsync ve betikler recovery bölümündeki kendi initrd'sinin içindedir. Ana kök bozulsa bile açılır.

## Tasarım kararları (öneriden farklar)
- **Kurtarma ortamı = özel initramfs** (önerideki "live-build/squashfs rootfs" yerine). Gerekçe: ayrı bir kök imajı
  kurmak/bakımını yapmak yerine rsync + birkaç araçla yetinen küçük bir initrd daha az hata yüzeyi sunar.
  squashfs, **fabrika imajı** için kullanılır.
- **Anlık görüntü = rsync `--link-dest`**: değişmeyen dosyalar önceki noktayla aynı inode'u paylaşır
  (artımlı, her nokta bağımsız; birini silmek diğerini bozmaz). Btrfs/LVM ek işlev olarak kapsam dışı.
- **Geri yükleme yalnızca kurtarma ortamında** yapılır; çalışan sistem üzerine yazmak tutarsızlık yaratacağı için CLI reddeder.
- **`/home` varsayılan dışlanır**: "kişisel dosyalar korunur" gereksinimi mimariden gelir; `--with-home` isteğe bağlı.
- **Fabrika sıfırlama**: squashfs imajı → rsync `--delete`; "sil" modunda `/home` temizlenip fabrika kullanıcıları `/etc/skel` ile yeniden oluşturulur.
- **Güvenlik önlemleri**: `setup` sadece boş alan/boş bölüm kullanır, kökü ve bağlı bölümleri reddeder,
  `--dry-run` ve açık onay ister; nokta oluşturma yarım kalırsa `.tmp-*` dizini atılır, nokta ancak tamamlanınca görünür (atomik `mv`).
- **Dışlama listesi** tek kaynaktır: nokta, geri yükleme ve fabrika imajı aynı listeyi kullanır (`/proc`, `/sys`, `/dev`, `/run`, `/tmp`, `/home`, `/boot/efi`, …).

## Dosya biçimleri
`meta`: `ID, NAME, TYPE (initial|manual|auto), DATE, EPOCH, KERNEL, WITH_HOME, INC_KB, DURATION`.
`index.tsv` (GUI önbelleği): kimlik, tür, tarih, ad, çekirdek, ek KiB, süre (sn), home — sekmeyle ayrılmış, boş alan `-`.
