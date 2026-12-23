# Yayın öncesi elle kontrol

Durum: ✅ yapıldı, ⬜ denenmedi. Son güncelleme: 2026-12-23, v0.2.0 öncesi.

| Kontrol | Windows 10 | Windows 11 |
|---|---|---|
| Otomatik testlerin tamamı | ✅ geliştirme makinesi (19045) | ⬜ |
| Gizli konsoldan açılan pencerenin görünmesi | ✅ geliştirme makinesi | ⬜ |
| Gerçek winget ile olmayan paketin "bulunamadı" vermesi | ✅ geliştirme makinesi | ⬜ |
| v0.1'in 30 kimliğinin winget'te bulunması | ✅ geliştirme makinesi | ⬜ |
| Yerel dosyayla açılış ve UAC onayı | ✅ geliştirme makinesi | ⬜ |
| Bir uygulamanın (7-Zip) pencereden kurulması | ✅ geliştirme makinesi | ⬜ |
| README komutuyla açılış (v0.1.0) | ✅ geliştirme makinesi | ⬜ |
| UAC reddi | ⬜ | ⬜ |
| winget'siz temiz Windows'ta açılış | ⬜ | ⬜ |
| v0.1'in 30 uygulamasının gerçekten kurulması (7-Zip ve Neovim dışında) | ⬜ | ⬜ |
| Kategori menüsü, seçilenler ve dil düğmesinin elle denenmesi | ⬜ | ⬜ |
| Docker sonrası yeniden başlatma | ⬜ | ⬜ |
| İkinci çalıştırmada "Zaten güncel" | ⬜ | ⬜ |
| Kurulum sırasında ağın kesilmesi, sonra "Tekrar dene" | ⬜ | ⬜ |
| `devkit-list` ilk kayıt (gerçek hesap) | ✅ geliştirme makinesi | ⬜ |
| Kaydedilen listenin GitHub'dan okunması (pencere dışında, aynı kodla) | ✅ geliştirme makinesi | ⬜ |
| Listenin pencereden getirilmesi ve var olan listenin güncellenmesi | ⬜ | ⬜ |
| PostgreSQL varsayılan parolası ve dışarıdan bağlantıya kapalı olması | ⬜ | ⬜ |
| Yalnızca klavyeyle kullanım ve Ekran Okuyucusu | ⬜ | ⬜ |

v0.2'nin 66 yeni uygulamasından 64'ü 2026-12-23'te GitHub'ın Windows Server 2025 makinesinde sıfırdan kuruldu. Azure CLI ve MySQL o makinede hazır geldiği için denenmedi. Deneme isteğe bağlıdır: `apps.yml` elle başlatılır.
