# Pardus Recovery

Pardus için ayrı, korumalı bir **recovery bölümü**, GRUB'dan açılan **kurtarma ortamı**,
**geri yükleme noktaları** ve **fabrika ayarlarına dönüş** sağlayan araç. (BİL461 – Pardus için Çözüm Geliştirme)

- Ana sistem açılmasa bile GRUB menüsündeki **"Pardus Recovery"** girdisi ile geri dönüş yapılabilir.
- Geri yükleme noktaları rsync + sabit bağlantı (hardlink) ile **artımlı** tutulur; her nokta tek başına eksiksizdir.
- Kişisel dosyalar (`/home`) varsayılan olarak **hiç dokunulmaz**.
- Her nokta SHA-256 listesiyle doğrulanabilir.
- Windows'taki "Sistem Geri Yükleme" ve "Bu bilgisayarı sıfırla" deneyimine karşılık gelir.

> ⚠️ Bölümleme ve önyükleyici işlemleri içerir. **Önce sanal makinede deneyin**; gerçek cihazda yalnızca yedek aldıktan sonra kullanın.

## Gereksinimler
Pardus 25.x (Debian 13 tabanlı), UEFI veya BIOS, **şifrelenmemiş ext4 kök** bölüm,
diskte ayrılmamış ~12 GB boş alan (veya önceden hazırlanmış boş bir bölüm).
Kapsam dışı: LUKS, LVM, Btrfs kök, kök bölümü küçültme.

## Kurulum
Proje Virtual Box'da kurulurken "Grafik Arayüz İle Kurulum" seçilip diskin ![alt text](image.png)
görseldeki gibi parçalanması gerekmektedir. (Proje sadece belirtilen alnlar ile test edilmiştir.)
```bash
sh build-deb.sh                        # dist/pardus-recovery_0.1.0_all.deb
sudo apt install ./dist/pardus-recovery_0.1.0_all.deb

# Diskte boş alan varsa (ör. kurulumda 12 GB boş bırakıldıysa):
sudo pardus-recovery setup --disk /dev/sda --size 12G --dry-run   # önce planı gör
sudo pardus-recovery setup --disk /dev/sda --size 12G
# veya GParted ile açtığınız boş bölümü kullanın:
sudo pardus-recovery setup --partition /dev/sda4
```
`setup` şunları yapar: bölümü oluşturur ve `PARDUS_RECOVERY` etiketiyle ext4 biçimlendirir →
kurtarma çekirdeği ve özel initramfs'i hazırlar → GRUB girdisini ekler →
fabrika imajını (squashfs) alır → ilk geri yükleme noktasını oluşturur → haftalık zamanlayıcıyı açar.

## Kullanım
```bash
sudo pardus-recovery create -n "Sürücü güncellemesi öncesi"   # nokta oluştur
sudo pardus-recovery list                                      # listele
sudo pardus-recovery verify YYYYMMDD-HHMMSS                    # bütünlük doğrula (Yıl, Ay, Gün-Saat, Dakika, Saniye)
sudo pardus-recovery delete YYYYMMDD-HHMMSS
sudo pardus-recovery reboot-to-recovery                        # kurtarma ortamında yeniden başlat
pardus-recovery-gui                                            # GTK4 arayüz
```
**Geri dönüş:** sistem bozulduysa açılışta GRUB'dan *Pardus Recovery* seçin → menüden
1) geri yükleme noktası,
2) fabrika ayarları (kişisel dosyaları koru),
3) fabrika ayarları (her şeyi sil).

`apt` işlemlerinden önce otomatik nokta alınır (en az 6 saat arayla; `PR_AUTO_MIN_INTERVAL`).
Ayarlar: `/etc/pardus-recovery/pardus-recovery.conf`, dışlama listesi: `/etc/pardus-recovery/excludes.conf`
(değiştirince `sudo pardus-recovery rebuild`).

## Geliştirme ve test
```bash
make lint && make test      # kabuk testleri: gerçek disk/GRUB gerektirmez
```
Genel açıklama: `docs/PROJECT_OVERVIEW.md` · Mimari: `docs/ARCHITECTURE.md` · Test talimatı: `docs/TESTING_GUIDE.md` · Test sonuçları: `docs/TEST_PLAN.md` · Demo: `docs/DEMO.md`

## Bilinen sınırlamalar
- Fabrika sıfırlama kullanıcı hesaplarını **kurulum anındaki** haline döndürür (`/etc/passwd`);
  sonradan eklenen kullanıcıların `/home` dizinleri kalır ama hesapları yeniden oluşturulmalıdır.
- Çalışan sistemin anlık görüntüsü "crash-consistent"tir (açık veritabanı dosyaları için tutarlılık garantisi yok).
- `/boot/efi` (ESP) nokta kapsamında değildir; geri yüklemeden sonra `update-grub` çalıştırılır.
- Ayrı bir `/home` bölümü `--with-home` kapsamına girmez (zaten geri yüklemeden etkilenmez).
- Kurtarma çekirdeği kurulum anındaki çekirdektir; yeni çekirdekte `pardus-recovery rebuild` ile yenilenir.
