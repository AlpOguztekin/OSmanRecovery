# Test Planı ve Sonuçlar

## A. Otomatik testler (gerçek disk gerektirmez)
`make test` — dash, busybox ash ve bash ile çalıştırıldı.

| Test | Kapsam |
|---|---|
| `tests/test_engine.sh` (32 kontrol) | Nokta oluşturma, `/home`/`/tmp` dışlama, symlink, hardlink paylaşımı, geri yükleme (silinen/değişen/eklenen dosya), `/home`'un korunması, bozulma tespiti, silme, `--with-home`, budama, fabrika sıfırlama (koru/sil), squashfs imajı içeriği |
| `tests/test_cli.sh` (13 kontrol) | CLI komutları, kurulumsuz reddi, önbellek indeksi, `restore` güvenlik reddi, otomatik nokta aralık koruması, kilit |
| `tests/test_env_menu.sh` (2 kontrol) | Kurtarma menüsünün geri yükleme akışı, onay verilmezse işlem yapılmaması |

## B. Sanal makine testleri (elle — Pardus 25.x, VirtualBox/QEMU, UEFI + tek disk)
Hazırlık: kurulumda ≥12 GB boş alan bırakın; VM anlık görüntüsü alın.  
Test ortamı: VirtualBox, Pardus 25.x (UEFI, 40 GB tek VDI disk: `sda1` EFI, `sda2` 23,3 GB ext4 `/`, `sda3` 1,9 GB swap, `sda4` 12 GB `PARDUS_RECOVERY`).

| # | Senaryo | Beklenen | Sonuç |
|---|---|---|---|
| 1 | `setup --disk /dev/sda --size 12G` | Bölüm, initrd, fabrika imajı, GRUB girdisi, ilk nokta oluşur | ☑ Başarılı |
| 2 | Yeniden başlat → GRUB'da "Pardus Recovery" görünür, menü açılır | Menü gelir, kök bağlanır | ☑ Başarılı |
| 3 | `tests/demo-break.sh` ile oturum yöneticisini boz (yalnız VM) → recovery → nokta geri yükle | Açılış düzelir | ☑ Başarılı |
| 4 | `/etc` yapılandırmasını boz → geri yükle | Dosyalar eski haline döner | ☑ Başarılı |
| 5 | Kişisel dosya oluştur → geri yükle | `/home` değişmez (sağlama toplamı aynı) | ☑ Başarılı |
| 6 | Fabrika sıfırlama (koru) / (sil) | İlk kurulum durumu; sil modunda `/home` boş + kullanıcı evi var | ☑ Başarılı (koru ve sil) |
| 7 | `apt install <paket>` | Önce otomatik nokta oluşur | ☑ Başarılı (`auto` noktası oluştu) |
| 8 | Ana kök dosya sistemini kasten boz (`/boot/vmlinuz*` sil) | Recovery yine açılır | ☑ Başarılı |
| 9 | Çekirdek güncellemesi sonrası `rebuild` | Recovery yeni çekirdekle açılır | ☑ Başarılı |
| 10 | GUI: oluştur/doğrula/sil, kurtarma ortamına geç | Çalışır | ☑ Başarılı |

## C. Ölçümler (başarı ölçütleri tablosu için)
`tests/measure.sh` komutu süreleri ve disk kullanımını tek seferde yazdırır. Sonuçları buraya kaydedin:

| Ölçüt | Hedef | Ölçülen |
|---|---|---|
| İlk nokta süresi | – | 207 sn (`5472 MiB`) |
| Artımlı nokta süresi | – | 62 sn |
| Nokta başına ek disk | – | 74 MiB (`76620 KiB`) |
| Geri yükleme süresi | – | 108 sn (`1m47,6s`, boş hedefe tam geri yükleme) |
| Geri dönüş başarı oranı (N deneme) | ≥ 9/10 | 4/4 (oturum bozma, çekirdek silme, fabrika sıfırlama-koru, fabrika sıfırlama-sil) |

## D. VM Testlerinde Tespit Edilen Bulgular ve Düzeltmeler
1. **Fabrika imajında GRUB girdisinin eksik kalması (düzeltildi):**
   - **Gözlem:** Fabrika sıfırlama (her şeyi sil) sonrası `env_finalize` içindeki `update-grub` kesintiye uğradığında, yeniden başlatma sonrası GRUB menüsünde `Pardus Recovery` girdisi görünmedi (`sudo update-grub` ile geri geldi).
   - **Kök neden:** `usr/bin/pardus-recovery` (`cmd_setup`) içinde `pr_factory_create` adımı `install_grub_bits` adımından önce çalışıyordu; bu nedenle `factory.squashfs` içindeki `/boot/grub/grub.cfg` ve `/etc/default/grub.d/90-pardus-recovery.cfg` kurulum öncesi halde kalıyordu.
   - **Çözüm:** `cmd_setup` içinde `install_grub_bits` adımı `pr_factory_create` öncesine alındı. Böylece fabrika imajı baştan `Pardus Recovery` girdili GRUB yapılandırmasını içerir.
2. **VirtualBox (Windows) 2 vCPU zamanlayıcı takılması (ortam notu):**
   - **Gözlem:** Windows ana makinede 2 vCPU ile çalışan VirtualBox VM'de, initramfs kurtarma ortamında `chroot /target /usr/sbin/update-grub` çalışırken çekirdekte `rcu_preempt self-detected stall` oluştu.
   - **Etki ve çözüm:** Dosya geri yükleme ve fabrika sıfırlama adımları bu noktadan önce tamamlandığı için sistem veri kaybı olmadan açıldı; açılış sonrası `sudo update-grub` sorunsuz çalıştı. VirtualBox'ta 1 vCPU kullanımı bu zamanlayıcı takılmasını önler.
