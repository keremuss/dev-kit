# DevKit

[English](README.md)

Bilgisayara format mı attın? CMD'ye tek satır yapıştır, yazılımcı araçlarını işaretle, hepsini son sürümleriyle tek tıkla kur.

> **Erken sürüm.** DevKit hâlâ geliştiriliyor ve yeni kurulmuş bir Windows'ta henüz denenmedi. Eksik veya bozuk bir şey görürsen [Issues](https://github.com/keremuss/dev-kit/issues) bölümüne yaz.

![DevKit penceresi](docs/screenshot-tr.png)

## Başla

CMD veya PowerShell aç ve yapıştır:

```
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1 | iex"
```

Windows bir kez izin ister, sonra pencere açılır. Windows 10 (1809 veya sonrası) ya da Windows 11 gerekir. Önceden bir şey kurman gerekmez: Windows Paket Yöneticisi (winget) yoksa DevKit onu hazırlar.

> **Ne çalıştırdığını bil.** Bu komut bir betik indirir ve yönetici olarak çalıştırır; yani bu depoya güvenmiş olursun. Önce okumak istersen [Çalıştırmadan önce kontrol et](#çalıştırmadan-önce-kontrol-et) bölümüne bak.

## Kendi listen

Seçimini bir kez kaydet, her formattan sonra geri getir.

1. Uygulamalarını seç, GitHub kullanıcı adını yaz ve **Listemi kaydet** düğmesine bas.
2. İlk seferde GitHub'da `devkit-list` adlı herkese açık bir depo oluşturman gerekir. Oluştur, DevKit'e dön ve **Depoyu oluşturdum, devam** düğmesine bas.
3. GitHub, listen dolu olarak açılır. **Commit changes** düğmesine bas.

Listeni değiştirmek için uygulamaları seçip yine **Listemi kaydet** düğmesine bas. GitHub bu kez eski listeni gösterir; yenisi panoda hazırdır. Kutuya tıkla, Ctrl+A ve Ctrl+V tuşlarına bas, sonra **Commit changes** düğmesine bas.

Formattan sonra: komutu çalıştır, kullanıcı adını yaz, **Listemi getir**, sonra **Kur**.

DevKit hiçbir zaman parola veya token istemez. Listen herkese açıktır ve yalnızca katalogdaki uygulama adlarını içerir, komut içermez; başkasının listesini açmak bilgisayarında kod çalıştıramaz.

## Çalıştırmadan önce kontrol et

```
curl.exe -LO https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1
curl.exe -LO https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1.sha256
certutil -hashfile devkit.ps1 SHA256
type devkit.ps1.sha256
```

[GitHub CLI](https://cli.github.com) ile dosyanın birinin bilgisayarında değil, GitHub tarafından bu depodan üretildiğini de doğrulayabilirsin:

```
gh attestation verify devkit.ps1 --repo keremuss/dev-kit
```

İki özet aynı olmalı. Bu, bozuk indirmeyi yakalar; deponun kendisi ele geçirilirse korumaz. `devkit.ps1` dosyasını oku, sonra `powershell -ExecutionPolicy Bypass -File devkit.ps1` ile çalıştır.

## Bilmen gerekenler

- Uygulamalar Microsoft'un paket yöneticisi [winget](https://learn.microsoft.com/windows/package-manager/) üzerinden gelir. DevKit kurulum dosyası barındırmaz.
- Kurulu bir uygulamanın yeni sürümü varsa güncellenir, yoksa dokunulmaz. DevKit'i iki kez çalıştırmak zararsızdır.
- Bir uygulama kurulamazsa diğerleri devam eder. **Tekrar dene** yalnızca başarısız olanları kurar.
- PostgreSQL parola sormadan kurulur. Kullanmadan önce `postgres` kullanıcısının parolasını değiştir.
- MongoDB arka planda parolasız çalışır ve yalnızca bu bilgisayardan bağlantı kabul eder. Ağa açmadan önce erişim denetimini aç.
- Docker Desktop yeniden başlatma isteyebilir.
- Günlükler bilgisayarında, `%LOCALAPPDATA%\DevKit\logs` klasöründe kalır. DevKit kullanım verisi toplamaz.
- Kapsam dışı: Mac ve Linux, uygulama ayarlarını yedekleme, uygulama kaldırma, eski sürüm seçme.

## Katkı

Eksik uygulama mı var? [CONTRIBUTING.md](CONTRIBUTING.md). Güvenlik sorunu mu? [SECURITY.md](SECURITY.md). [MIT Lisansı](LICENSE).
