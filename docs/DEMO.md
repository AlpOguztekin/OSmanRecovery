# Demo Senaryosu (VM)

1. `sudo apt install ./pardus-recovery_0.1.0_all.deb` → `sudo pardus-recovery setup --disk /dev/sda --size 12G`
2. `pardus-recovery list` ile ilk noktayı göster; masaüstünde bir dosya oluştur (kişisel veri).
3. Sistemi kasten boz (**yalnız VM'de**): `sudo sh tests/demo-break.sh --i-know-this-is-a-vm` → yeniden başlat; masaüstünün açılmadığını göster.
4. GRUB'da **Pardus Recovery** seç → menüden **1** → noktayı seç → doğrula **E** → **EVET**.
5. Menüden **7** (yeniden başlat) → sistem açılır; kişisel dosyanın durduğunu göster.
6. (İsteğe bağlı) GUI: `pardus-recovery-gui`; fabrika sıfırlama: menü **2**.
