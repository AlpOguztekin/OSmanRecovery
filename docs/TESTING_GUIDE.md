# Test Uygulama Talimatı

Bu belge, **Pardus Recovery** projesinin hem otomatik kabuk testlerinin hem de gerçek bir **Pardus 25.x sanal makinesi (VirtualBox)** üzerindeki uçtan uca kurtarma testlerinin nasıl uygulanacağını adım adım açıklar.

> ⚠️ **Uyarı:** Bölüm 3 ve 4 disk bölümleme, önyükleyici (GRUB) değişikliği ve sistemi kasten bozma adımları içerir. **Yalnızca sanal makinede (VM)** uygulayın; gerçek bilgisayarda çalıştırmayın.

---

## 1. Otomatik Testler (Gerçek Disk ve GRUB Gerektirmez)

Otomatik testler geçici bir dizinde (`mktemp -d`) çalışır; gerçek diske, GRUB'a veya sistem dosyalarına dokunmaz. Herhangi bir Debian/Pardus/Linux ortamında çalıştırılabilir.

### Gerekli araçlar
```bash
sudo apt update
sudo apt install -y rsync squashfs-tools make shellcheck python3
```

### Statik analiz ve testlerin çalıştırılması
Proje kök dizininde:
```bash
make lint
make test
```
Alternatif olarak `make` olmadan doğrudan:
```bash
sh tests/test_engine.sh      # 32 kontrol (nokta, hardlink, geri yükleme, /home koruma, bozulma tespiti, fabrika sıfırlama)
sh tests/test_cli.sh         # 13 kontrol (CLI komutları, önbellek indeksi, restore güvenlik reddi, auto aralık, kilit)
sh tests/test_env_menu.sh    # 2 kontrol (kurtarma menüsü geri yükleme ve onay reddi akışı)
```
**Beklenen çıktı:** Tüm test gruplarında `0 basarisiz` / tüm satırlarda `[OK]`.

---

## 2. Sanal Makine (VirtualBox) Hazırlığı

Gerçek kurtarma, GRUB ve fabrika sıfırlama testleri için **şifrelenmemiş düz `ext4` köklü** ve diskinde **en az 12 GB ayrılmamış boş alan** bulunan bir Pardus 25.x sanal makinesi gerekir.

### 2.1. VirtualBox VM Ayarları
1. **Yeni Sanal Makine** oluştururken Pardus 25.x ISO dosyasını seçin ve **"Katılımsız Kurulumu Atla" (Skip Unattended Installation)** kutusunu mutlaka işaretleyin.
2. **Donanım:**
   - Bellek (RAM): `4096 MB`
   - İşlemci (CPU): **`1` çekirdek** *(Windows ana makinede VirtualBox 2 vCPU kullanıldığında initramfs içi `chroot update-grub` sırasında `rcu_preempt` zamanlayıcı takılması yaşanabildiğinden 1 vCPU önerilir.)*
   - **EFI'yi Etkinleştir:** İşaretli *(UEFI kurulum)*
3. **Sanal Sabit Disk:** `40 GB`, `VDI (VirtualBox Disk Kalıbı)`, dinamik boyutlu.

### 2.2. Pardus Kurulumu — Elle Bölümleme (Kritik Adım)
Kurulumun **Diskleri bölümle** adımında **Elle (Manual)** seçeneğini seçin (**LVM ve disk şifreleme kullanmayın**):

1. `/dev/sda` diskini seçip yeni boş bölümleme tablosu oluşturun.
2. Şu bölümleri sırayla oluşturun:
   - **512 MB** → Kullanım şekli: **`EFI Sistem Bölümü`** (`/boot/efi`)
   - **25 GB** → Kullanım şekli: **`Ext4 günlüklü dosya sistemi`**, Bağlama noktası: **`/`**
   - **2 GB** → Kullanım şekli: **`takas alanı (swap)`**
3. **Kalan ~13–15 GB alana dokunmayın**; ayrılmamış **`BOŞ ALAN`** olarak bırakın.
4. Kurulumu tamamlayın. Yeniden başlatırken VM ayarlarından Pardus ISO dosyasını çıkarın.

### 2.3. Kurulum Doğrulaması ve Anlık Görüntü
Kurulu Pardus açılınca terminalde disk düzenini kontrol edin:
```bash
lsblk
```
Beklenen düzen (`loop0` / `/run/live` ve `lvm` **olmamalıdır**):
```text
sda      40G disk
├─sda1  512M part /boot/efi
├─sda2   25G part /
└─sda3    2G part [SWAP]
```
Bu aşamada VirtualBox'tan **Makine → Anlık Görüntü Al** (`Temiz kurulum`) ile bir snapshot alın.

---

## 3. Paketin Derlenmesi, Kurulumu ve Recovery Bölümünün Hazırlanması

Proje klasörünü VM içine aktardıktan sonra proje kök dizininde:

```bash
# 1. .deb paketini üret ve bağımlılıklarıyla birlikte kur
sh build-deb.sh
sudo apt update
sudo apt install -y ./dist/pardus-recovery_0.1.0_all.deb

# 2. Kurulum planını değişiklik yapmadan ön izle
sudo pardus-recovery setup --disk /dev/sda --size 12G --dry-run

# 3. Recovery bölümünü oluştur (onay istendiğinde EVET yazın)
sudo pardus-recovery setup --disk /dev/sda --size 12G
```

Kurulum tamamlandığında doğrulayın (**Senaryo #1**):
```bash
sudo pardus-recovery status
sudo pardus-recovery list
```
- `PARDUS_RECOVERY` bölümünün (`/dev/sda4`), fabrika imajının (`factory.squashfs`), kurtarma çekirdeği/initrd'sinin ve ilk geri yükleme noktasının (`initial`) oluştuğunu doğrulayın.
- İsteğe bağlı olarak VirtualBox'tan ikinci bir snapshot (`Recovery kurulu`) alın.

---

## 4. VM Test Senaryoları (`TEST_PLAN.md` Bölüm B)

### Senaryo #2, #3, #4, #5 — Oturum Yöneticisi Bozma, `/etc` Bozma, `/home` Koruması ve GRUB Kurtarma
1. Kişisel veri koruması ve `/etc` değişikliğini hazırlayın:
   ```bash
   echo "benim onemli dosyam" > ~/test_belge.txt
   sha256sum ~/test_belge.txt
   echo "bozuk_ayar" | sudo tee /etc/test-bozulma.conf
   ```
2. Oturum yöneticisini kasten bozun (**yalnızca VM'de**) ve yeniden başlatın:
   ```bash
   sudo sh tests/demo-break.sh --i-know-this-is-a-vm
   sudo reboot
   ```
3. Açılışta GRUB menüsünde **`Pardus Recovery (Kurtarma Ortami)`** girdisini seçin (**#2**).
4. Kurtarma menüsünde:
   - **`1`** (Geri yükleme noktasından geri dön) → sağlıklı noktayı seçin → doğrulama **`E`** → onay için **`EVET`** yazın.
   - İşlem bitince **`7`** (Yeniden başlat) ile normal Pardus'a dönün.
5. Normal masaüstü açılınca doğrulayın:
   ```bash
   sha256sum ~/test_belge.txt       # önceki SHA-256 ile birebir aynı olmalı (#5)
   ls /etc/test-bozulma.conf        # "Böyle bir dosya ya da dizin yok" demeli (#4)
   ```

### Senaryo #7 — `apt` Öncesi Otomatik Nokta
```bash
sudo apt install -y sl
sudo pardus-recovery list
```
Listede `auto` türünde (`apt islemi oncesi (otomatik)`) yeni bir nokta oluştuğunu doğrulayın.
*(Not: `PR_AUTO_MIN_INTERVAL` varsayılan 360 dakikadır; 6 saat içinde ikinci kez `apt` çalıştırıldığında art arda nokta oluşturmaz.)*

### Senaryo #8 — Ana Çekirdeği Silip Recovery ile Kurtarma
```bash
sudo rm /boot/vmlinuz*
sudo reboot
```
- Normal Pardus çekirdeği silindiği için açılamaz; GRUB menüsünden **`Pardus Recovery`** seçin.
- Kurtarma ortamının kendi çekirdeğiyle açıldığını doğrulayın → menüden **`1`** ile son noktaya dönün → **`7`** ile yeniden başlatın.
- Normal Pardus tekrar sorunsuz açılacaktır.

### Senaryo #9 — Kurtarma Ortamını Yenileme (`rebuild`)
```bash
sudo pardus-recovery rebuild
```
Kurtarma çekirdeği, initramfs ve GRUB yapılandırmasının hatasız yenilendiğini doğrulayın.

### Senaryo #10 — Grafik Arayüz (GTK4 GUI)
```bash
pardus-recovery-gui
```
Arayüzün açıldığını; noktaların listelendiğini, nokta oluşturma, doğrulama, silme ve kurtarma ortamında yeniden başlatma işlevlerinin `pkexec` onayıyla çalıştığını doğrulayın.

### Senaryo #6 — Fabrika Sıfırlama (Koru ve Sil Modları — En Son Çalıştırın)
1. **Kişisel dosyaları koruyarak sıfırlama (Menü 2):**
   ```bash
   sudo pardus-recovery reboot-to-recovery
   ```
   - Menüde **`2`** → onay **`EVET`** → bitince **`7`** (Yeniden başlat).
   - Açılınca sonradan kurulan paketlerin (ör. `sl`) kaldırıldığını, ancak `~/test_belge.txt` dosyasının korunduğunu doğrulayın.
2. **Her şeyi silerek sıfırlama (Menü 3):**
   ```bash
   sudo pardus-recovery reboot-to-recovery
   ```
   - Menüde **`3`** → onay **`EVET`** → bitince **`7`** (Yeniden başlat).
   - Açılınca kullanıcı hesabıyla giriş yapılabildiğini ve `ls -la ~` çıktısında ev dizininin temizlendiğini (önceki kişisel dosyaların silindiğini) doğrulayın.

---

## 5. Performans ve Disk Ölçümleri (`TEST_PLAN.md` Bölüm C)

### Artımlı nokta süresi ve ek disk kullanımı
```bash
sudo sh tests/measure.sh
```
Çıktıdaki `SURE` ve `EK_MiB` sütunları ilk nokta ve artımlı nokta ölçümlerini gösterir.

### Geri yükleme süresi ölçümü
Mevcut sisteme dokunmadan boş bir hedef dizine tam geri yükleme süresini ölçmek için:
```bash
mkdir -p /var/tmp/test-restore
time sudo pardus-recovery restore <NOKTA_KIMLIGI> --target /var/tmp/test-restore --yes
sudo rm -rf /var/tmp/test-restore
```
Çıktıdaki `real` değeri tam geri yükleme süresini verir.

---

## 6. Sık Karşılaşılan Durumlar ve Sorun Giderme

- **`Kok dosya sistemi desteklenmiyor` hatası:** Kurulumda LVM, LUKS veya Btrfs seçilmiş ya da sistem Live ISO üzerinden açılmış olabilir. `lsblk` çıktısında `/` bağlama noktasının doğrudan `ext4` bir bölüm (ör. `/dev/sda2`) olduğunu doğrulayın.
- **`... uzerinde 12288 MiB bos alan yok` hatası:** Diskin tamamı bölümlendirilmiş demektir. Kurulumda ~14–15 GB ayrılmamış boş alan bırakın veya VM'e ikinci bir boş disk ekleyip (`parted -s /dev/sdb mklabel gpt`) `--disk /dev/sdb` ile kurun.
- **`measure.sh` sonunda `udev /dev` görünmesi:** Recovery bölümü güvenlik amacıyla işlem bittikten sonra otomatik olarak ayrıldığı (`umount`) için `df` bağlı olmayan aygıta bakınca `/dev` gösterir; hata değildir. Gerçek durum için `sudo pardus-recovery status` kullanın.
- **VirtualBox (Windows) 2 vCPU `rcu_preempt` takılması:** Windows ana makinede 2 vCPU ile çalışan VM'de initramfs içi `update-grub` sırasında çekirdek zamanlayıcısı kilitlenebilir. VM işlemci sayısını `1` yapmak bu sorunu önler; yaşanırsa VM sıfırlandıktan sonra açılan sistemde `sudo update-grub` çalıştırılması yeterlidir.
