# Proje Genel Açıklaması — Pardus Recovery

**Pardus Recovery**, Pardus 25.x (Debian 13 tabanlı) sistemler için geliştirilmiş; ayrı ve korumalı bir **kurtarma (recovery) bölümü**, GRUB üzerinden açılan bağımsız bir **kurtarma ortamı**, artımlı **geri yükleme noktaları** ve **fabrika ayarlarına dönüş** yetenekleri sunan bir sistem kurtarma aracıdır. *(BİL461 – Pardus için Çözüm Geliştirme)*

---

## 1. Amaç ve Problem Tanımı

Masaüstü ve kurumsal Linux sistemlerinde hatalı güncelleme, yapılandırma bozulması, oturum yöneticisi kaybı veya çekirdek silinmesi gibi durumlarda sistem açılmaz hale gelebilir. Çoğu son kullanıcı bu durumda canlı (Live) USB hazırlamak, `chroot` ile elle onarım yapmak ya da sistemi baştan kurmak zorunda kalır.

**Pardus Recovery**, Windows'taki *"Sistem Geri Yükleme"* ve *"Bu Bilgisayarı Sıfırla"* deneyimini Pardus ortamına taşır:

- Ana işletim sistemi ve hatta ana çekirdek (`/boot/vmlinuz*`) bozulsa bile, GRUB menüsündeki **"Pardus Recovery (Kurtarma Ortami)"** girdisiyle sistem kendi bağımsız kurtarma çekirdeğinden açılır.
- Kişisel veriler (`/home`) varsayılan olarak korunur; sistem dosyaları seçilen sağlıklı bir noktaya veya ilk kurulum (fabrika) durumuna geri döndürülür.

---

## 2. Temel Özellikler

| Özellik | Açıklama |
|---|---|
| **Korumalı Recovery Bölümü** | Diskteki ayrılmamış alandan (~12 GB) veya boş bir bölümden `PARDUS_RECOVERY` etiketli `ext4` bölüm oluşturulur. Normal çalışma sırasında bağlı (`mounted`) tutulmaz; yalnızca işlem anında bağlanır ve işlem bitince ayrılır. |
| **Bağımsız Kurtarma Ortamı** | Kurtarma çekirdeği (`vmlinuz`) ve özel `initramfs` (`initrd.img`, `boot=recovery`) doğrudan recovery bölümünde saklanır. Ana kök dosya sistemi bozulsa dahi metin tabanlı kurtarma menüsü açılır. |
| **Artımlı Geri Yükleme Noktaları** | `rsync --link-dest` ile sabit bağlantılı (hardlink) artımlı anlık görüntüler alınır. Değişmeyen dosyalar tek kopya olarak paylaşılır; her nokta bağımsızdır ve birini silmek diğerlerini etkilemez. |
| **Bütünlük Doğrulama (SHA-256)** | Her nokta için `manifest.sha256` üretilir (`PR_MANIFEST=full`). Geri yükleme öncesinde veya istendiğinde dosya bütünlüğü doğrulanır; bozuk nokta tespit edilirse geri yükleme engellenir. |
| **Kişisel Veri Koruması** | `/home/*` varsayılan dışlama listesindedir; geri yükleme sırasında kullanıcı dosyalarına dokunulmaz. İstenirse `--with-home` seçeneği ile `/home` da noktaya dahil edilebilir. |
| **Fabrika Ayarlarına Dönüş** | Kurulum anında alınan sıkıştırılmış `factory.squashfs` imajı ile iki mod desteklenir: **(1) Kişisel dosyaları koru** ve **(2) `/home` dahil her şeyi sil** (fabrika kullanıcıları `/etc/skel` ile yeniden oluşturulur). |
| **Otomatik Nokta ve Budama** | `apt` kurulum/güncelleme işlemleri öncesi (`80pardus-recovery`, en az 6 saat arayla) ve haftalık `systemd` zamanlayıcısı (`pardus-recovery-auto.timer`) ile otomatik nokta alınır. Saklama sınırını aşan eski noktalar (`PR_KEEP_MANUAL=10`, `PR_KEEP_AUTO=5`) otomatik budanır; ilk (`initial`) nokta silinmez. |
| **CLI ve GTK4 Arayüzü** | Komut satırı (`pardus-recovery`) ve `pkexec` yetkilendirmeli GTK4/PyGObject grafik arayüzü (`pardus-recovery-gui`) birlikte sunulur. |

---

## 3. Bileşen ve Dizin Yapısı

```text
pardus-recovery/
├── usr/
│   ├── bin/
│   │   ├── pardus-recovery          # Ana CLI (setup, create, list, verify, delete, prune, rebuild, reboot-to-recovery)
│   │   └── pardus-recovery-gui      # GTK4 / PyGObject masaüstü yönetim arayüzü
│   ├── lib/
│   │   ├── pardus-recovery/
│   │   │   ├── prlib.sh             # Çekirdek motor (POSIX sh: dash ve busybox ash uyumlu)
│   │   │   └── recovery-env.sh      # initramfs içinde çalışan metin tabanlı kurtarma menüsü
│   │   └── systemd/system/          # Haftalık otomatik nokta servisi ve zamanlayıcısı
│   └── share/
│       ├── applications/            # Masaüstü başlatıcı (.desktop)
│       ├── polkit-1/actions/        # GUI için pkexec yetkilendirme politikası
│       └── pardus-recovery/
│           └── initramfs-tools/     # Özel kurtarma initramfs hook, modül ve boot=recovery betiği
├── etc/
│   ├── apt/apt.conf.d/80pardus-recovery   # apt öncesi otomatik nokta kancası
│   ├── grub.d/40_pardus_recovery          # GRUB "Pardus Recovery" menü girdisi
│   └── pardus-recovery/
│       ├── pardus-recovery.conf           # Saklama, aralık ve doğrulama ayarları
│       └── excludes.conf                  # Tek kaynaklı rsync/squashfs dışlama listesi
├── tests/
│   ├── test_engine.sh               # Motor testleri (32 kontrol)
│   ├── test_cli.sh                  # CLI testleri (13 kontrol)
│   ├── test_env_menu.sh             # Kurtarma menüsü akış testleri (2 kontrol)
│   ├── measure.sh                   # Gerçek sistem süre ve ek disk ölçüm betiği
│   └── demo-break.sh                # Yalnızca VM için oturum yöneticisi bozma demo betiği
├── docs/
│   ├── PROJECT_OVERVIEW.md          # Proje genel açıklaması (bu dosya)
│   ├── ARCHITECTURE.md              # Teknik mimari ve tasarım kararları
│   ├── TESTING_GUIDE.md             # Adım adım test uygulama talimatı
│   ├── TEST_PLAN.md                 # Test planı, VM sonuçları ve ölçüm tablosu
│   └── DEMO.md                      # Kısa sunum/demo akışı
├── build-deb.sh                     # .deb paket derleme betiği
└── Makefile                         # lint, test, deb hedefleri
```

---

## 4. Güvenlik ve Bütünlük Tasarımı

- **Tek kaynaklı motor (`prlib.sh`):** Ana sistemde (`dash`) ve kurtarma initramfs'inde (`busybox ash`) birebir aynı POSIX `sh` kitaplığı çalışır.
- **Atomik nokta oluşturma:** Nokta önce `.tmp-<kimlik>` dizinine yazılır; işlem yarıda kesilirse geçici dizin temizlenir, nokta yalnızca eksiksiz bittiğinde görünür hale gelir.
- **Kilit mekanizması:** Eşzamanlı disk/nokta işlemleri kilit dizini ile engellenir.
- **Çalışan sistem koruması:** `pardus-recovery restore` komutu canlı kök dosya sistemi üzerine yazmayı reddeder; gerçek geri yükleme yalnızca kurtarma ortamında yapılır.
- **Açık onay ve ön izleme:** `setup` yalnızca ayrılmamış boş alanı veya bağlı olmayan boş bölümü kabul eder; `--dry-run` ile plan gösterilir ve disk değişikliği öncesi açık `EVET` onayı istenir.

---

## 5. Gereksinimler ve Kapsam Sınırları

- **Desteklenen ortam:** Pardus 25.x (Debian 13 tabanlı), UEFI veya BIOS, **şifrelenmemiş düz `ext4` kök bölüm**, diskte ayrılmamış ~12 GB boş alan (veya önceden ayrılmış boş bir bölüm).
- **Kapsam dışı:** LUKS disk şifreleme, LVM kök bölümü, Btrfs kök, mevcut kök bölümü küçültme.
- **Bilinen notlar:** Fabrika sıfırlama kullanıcı hesaplarını kurulum anındaki durumuna döndürür (`/etc/passwd`); yeni çekirdek kurulduğunda `sudo pardus-recovery rebuild` ile kurtarma çekirdeği yenilenir.

---

## 6. Doğrulama ve Ölçüm Özeti

Proje hem **47 otomatik kabuk kontrolü** (`make test`) hem de **Pardus 25.x UEFI VirtualBox sanal makinesinde 10/10 elle senaryo testi** ile doğrulanmıştır. Ayrıntılı sonuçlar [TEST_PLAN.md](TEST_PLAN.md), adım adım uygulama adımları [TESTING_GUIDE.md](TESTING_GUIDE.md) dosyasındadır.

- **İlk nokta oluşturma:** `207 sn` (`5472 MiB`)
- **Artımlı nokta oluşturma:** `62 sn` (`74 MiB` ek disk kullanımı)
- **Boş hedefe tam geri yükleme:** `108 sn` (`1m47,6s`)
- **VM geri dönüş başarı oranı:** `4/4` *(oturum yöneticisi bozma, çekirdek silme, fabrika sıfırlama-koru, fabrika sıfırlama-sil)*
