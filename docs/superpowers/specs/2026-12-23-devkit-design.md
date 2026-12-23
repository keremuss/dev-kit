# DevKit: tasarım

Tarih: 2026-12-23. Durum: sahibin onayını bekliyor.
Ad ve depo (`keremuss/dev-kit`) sahibin kararıdır. **[S]** sahibin kararı, **[Ö]** onaya sunulan öneridir.

## 1. Amaç

Format atmış ya da yeni bilgisayar almış bir yazılımcı CMD'ye tek satır yazar, açılan pencerede
araçlarını seçer ve hepsini son sürümleriyle tek tıkla kurar. **[S]**

Neden: format sonrası tek tek site gezip indirme ve kurma işini birkaç dakikalık ilgiye indirmek. **[Ö]**

### Hedefler
- CMD'den tek komutla açılma, gerçek pencere, tek "Kur" düğmesi. **[S]**
- Hazır yazılımcı kataloğu ve kişinin GitHub'ında duran kendi listesi. **[S]**
- GitHub'da açık kaynak. **[S]**
- Boş bir Windows'ta ön hazırlık istememe. **[Ö]**

### İlk sürümde yok **[Ö]**
- Mac ve Linux desteği.
- Uygulama ayarlarını yedekleme (VS Code eklentileri, git ayarları, SSH anahtarları).
- Uygulama kaldırma, Windows ayarı değiştirme, belirli bir sürümü seçme.
- Katalog dışı uygulama kurma. Eksik uygulama kataloğa katkıyla eklenir.

### Bunlar olursa başarısızdır
- Bir uygulama kurulamadığında kalanların da durması ya da hatanın gizlenmesi.
- Başkasının listesini açmanın bilgisayarda kod çalıştırabilmesi.
- Aracın şifre veya token istemesi.

## 2. Yaklaşımlar

| Yol | Artısı | Eksisi |
|---|---|---|
| **A. PowerShell + Windows penceresi (seçildi [S])** | Ek indirme yok, fareyle tıklanır, kod okunur | Sadece Windows |
| B. PowerShell, terminal menüsü | En hafif | Tıklama yok, uzun listede zor |
| C. Go ile tek .exe | Akıcı, taşınabilir | İmzasız .exe şüphe çeker, derleme gerekir |

A seçildi, çünkü sahibin tarifi "komut CMD'ye yazılır, ekran gelir, tek tıkla kurulur".

## 3. Kullanıcının gördüğü

### Komut
```
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://github.com/<sahip>/<repo>/releases/latest/download/devkit.ps1 | iex"
```
Windows bir kez yönetici izni sorar, sonra pencere açılır. İzin verilmezse açık bir mesajla kapanır.

### Pencere
```
┌ DevKit ───────────────────────────────────────────┐
│ GitHub: [ali       ] [Listemi getir]   Ara: [    ] │
│ Editörler       Diller          Araçlar            │
│ [x] VS Code     [x] Node.js     [x] Git            │
│ [ ] Cursor      [ ] Python      [x] Docker *       │
│ * kurulumdan sonra yeniden başlatma gerekebilir    │
│ 4 seçili  [Temizle]  [Listemi kaydet]   [ KUR ]    │
└────────────────────────────────────────────────────┘
```
"Kur"un altında, kurulumun uygulamaların lisans koşullarını kabul etmek anlamına geldiği yazar.

### Kurulum sırasında
- Uygulamalar sırayla kurulur. Pencere donmaz.
- Her satırın durumu: Bekliyor, Kuruluyor, Kuruldu, Zaten güncel, Yeniden başlatma gerekli, Başarısız.
- Başarısız satır anlaşılır bir neden gösterir. Sonda "Başarısızları tekrar dene" ve "Günlüğü aç" çıkar.
- "Durdur", süren kurulumu yarıda kesmez; o bitince kalanları başlatmaz.
- Kurulum sürerken pencere kapatılırsa onay sorulur. Kur düğmesi o sırada kapalıdır.

### Kendi listem
- Liste, kullanıcının GitHub'ındaki herkese açık `devkit-list` deposunda `devkit.json` dosyasıdır.
- **İlk kayıt:** "Listemi kaydet" içeriği panoya kopyalar. Depo yoksa GitHub'ın yeni depo sayfasını
  adı dolu olarak açar; kullanıcı depoyu oluşturup araca döner ve "Devam" ile dolu dosya ekleme
  sayfasını açar, orada onaylar.
- **Güncelleme:** içerik panoya kopyalanır, dosyanın düzenleme sayfası açılır, kullanıcı yapıştırır.
- **Getirme:** kullanıcı adını yazıp "Listemi getir" der. Katalogdakiler işaretlenir, tanınmayanlar
  "atlandı" diye adıyla gösterilir. Kurulum kendiliğinden başlamaz.
- Liste herkese açıktır; kaydetmeden önce bu söylenir.
- GitHub güncellenen dosyayı birkaç dakika eski hâliyle verebilir; arayüz kayıttan sonra bunu belirtir.

```json
{ "version": 1, "apps": ["vscode", "git", "node-lts"] }
```

## 4. Parçalar

| Parça | Görevi |
|---|---|
| Başlatıcı | Yönetici izni, Windows sürümü ve winget kontrolü, pencereyi açma |
| Katalog (`catalog.json`) | Kısa ad, görünen ad, kategori, winget kimliği, not |
| Liste | Okuma, doğrulama, GitHub adreslerini üretme |
| Kurucu | winget çağırma, çıkış kodunu duruma çevirme, günlük yazma |
| Pencere | Gösterim ve düğmeler; iş kuralı içermez |
| Derleme | Parçaları ve kataloğu tek `devkit.ps1` dosyasında birleştirme |

Katalog, liste ve kurucu, pencere açılmadan test edilebilir olmalı.

### Kurulum çağrısı
```
winget install --id <kimlik> --exact --source winget --silent
  --accept-package-agreements --accept-source-agreements --disable-interactivity
```
Kurulu uygulamada bu çağrı yeni sürüm varsa günceller. "Zaten kurulu/güncel" kodları başarı sayılır;
bu yüzden aracı ikinci kez çalıştırmak zararsızdır.

### winget yoksa
Önce Windows'ta bulunan ama henüz etkinleşmemiş winget kaydedilir. Olmazsa Microsoft'un resmî
onarım yolu (`Microsoft.WinGet.Client` modülü, `Repair-WinGetPackageManager`) denenir. O da olmazsa
Microsoft Store'daki "App Installer" sayfasına yönlendirilir.

## 5. İlk katalog **[Ö]**

2026-12-23'te 30 kimliğin tamamı winget'te bulundu; kurulumları denenmedi.

- **Editörler:** VS Code, Cursor, Notepad++, JetBrains Toolbox, Visual Studio Community, Neovim
- **Diller:** Node.js LTS, Python, Go, Rust, Java (Temurin), .NET SDK, Bun
- **Araçlar:** Git, GitHub CLI, GitHub Desktop, Docker Desktop, Windows Terminal, PowerShell 7,
  Postman, Bruno, 7-Zip, PowerToys
- **Veritabanı:** DBeaver, PostgreSQL
- **Tarayıcı ve iletişim:** Chrome, Firefox, Discord, Slack, Figma

**PostgreSQL:** sessiz kurulumda yönetici parolasının nasıl belirlendiği yapımda denenir. Varsayılan
parola kullanıyorsa satırda "parolayı değiştir" notu gösterilir; güvenli değilse katalogdan çıkar.

**"Son sürüm" sınırı:** Python, Java, .NET ve PostgreSQL'de ana sürüm winget
kimliğinin içindedir (`Python.Python.3.13` gibi).
Visual Studio için sürümsüz `Microsoft.VisualStudio.Community` kimliği kullanılır. Yeni ana sürümde katalog güncellenmelidir.
Haftalık otomatik kontrol, kaybolan kimlikleri ve yeni ana sürümleri bildirir. Yapım sırasında
bu dördü için o günkü en yeni kararlı ana sürüm (Java'da LTS) seçilir.

## 6. Kısıtlar

- Windows 10 1809+ ve Windows 11; Windows'la gelen PowerShell 5.1.
- **Yayınlanan dosya yalnızca ASCII içerir.** PowerShell 5.1 indirilen metindeki Türkçe harfleri
  bozabilir; arayüz metinleri kaçışlı yazılır. Derleme, ASCII dışı karakterde hata verir.
- Doğrulananlar: bu makinede PowerShell 5.1 ile pencere bileşeni yüklendi; GitHub sürüm dosyası
  `irm` ile metin olarak indi.

## 7. Güvenlik

- Liste güvenilmeyen girdidir: en çok 64 KB ve 200 kayıt, bilinen `version`, yalnızca katalogdaki
  kısa adlar. winget'e listeden gelen metin değil, katalogdaki kimlik verilir.
- GitHub kullanıcı adı, adres oluşturulmadan önce GitHub'ın ad kurallarıyla doğrulanır.
- Araç kullanıcı verisi toplamaz ve token saklamaz.
- Komut yönetici olarak uzaktan kod çalıştırır; güven, depo sahibinin hesabına dayanır. Bu README'de
  açıkça yazılır, önce indirip okuma yolu verilir ve sürüm dosyasının SHA-256 özeti yayınlanır.
- Sürümler yalnızca GitHub Actions'ta, sürüm etiketinden üretilir.

## 8. Hata durumları

| Durum | Davranış |
|---|---|
| İnternet yok | Kurulumdan önce söylenir, tekrar denenebilir |
| Kullanıcı veya liste yok | "Liste bulunamadı", seçimler korunur |
| Liste bozuk | Hiçbiri uygulanmaz, neden gösterilir |
| İndirme geçici olarak başarısız | Artan beklemeyle en çok 2 yeniden deneme |
| Kalıcı kurulum hatası | Yeniden denenmez, sonraki uygulamaya geçilir |
| Uygulama 30 dakikada bitmedi | "Uzun sürüyor" uyarısı; süreç zorla kapatılmaz |
| Araç yarıda kapandı | Yeniden açılıp aynı liste kurulur; kurulular atlanır |
| İkinci kopya açıldı | Uyarı verir ve kapanır |
| Yönetici izni başka bir hesapla verildi | Uygulamalar o hesaba kurulabileceği için uyarılır, devam için onay istenir |

Günlük `%LOCALAPPDATA%\DevKit\logs` altında, her çalıştırma ayrı dosyada; son 10 dosya tutulur.

## 9. Test

- **Birim (Pester):** katalog biçimi, liste doğrulama, adres üretimi, çıkış kodları, yeniden deneme.
- **Sahte winget ile:** başarı, hata, zaten kurulu, durdurma, yeniden başlatma.
- **CI:** her değişiklikte test, kod analizi, derleme ve ASCII kontrolü; Windows'ta küçük bir gerçek kurulum.
- **Yayın öncesi elle:** temiz Windows 10 ve 11 sanal makinelerinde komuttan kuruluma tam deneme.

## 10. Mühendislik gereksinimleri

Depoda `docs/ENGINEERING_REQUIREMENTS.md` olarak ayrıntılandırılır.

- **MUST:** girdi doğrulama, tekrar çalıştırılabilirlik, zaman sınırı ve sınırlı yeniden deneme,
  yerel günlük, CI ve otomatik test, sürüm bütünlüğü, sır barındırmama.
- **SHOULD:** haftalık katalog kontrolü, klavye ve ekran okuyucu erişimi, önceki sürüme dönüş yolu.
- **CONDITIONAL:** kod imzalama (kullanıcı sayısı artarsa), İngilizce dışı ek diller.
- **NOT REQUIRED:** veritabanı ve transaction, RBAC, rate limiting, yük dengeleme, dağıtık izleme,
  mesaj kuyruğu, yedekleme altyapısı. Sunucu ve merkezi veri yoktur; geri dönüş Git ile sağlanır.

## 11. Benim kararlarım (onaya açık)

- Lisans: MIT.
- Arayüz Türkçe ve İngilizce; Windows diline göre açılır. README iki dilde.
- Yönetici izni uygulama başına değil, başta bir kez istenir.
- Katalog dışı uygulamalar ilk sürümde kurulmaz.

## 12. Yapımcıya bırakılanlar

Renkler ve aralıklar, dosya düzeni, winget çıkış kodlarının tam tablosu (resmî belgeden),
arka plan işleme yöntemi, derleme betiğinin ayrıntıları.
