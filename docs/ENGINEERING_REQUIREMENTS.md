# Mühendislik gereksinimleri

Sahibin mühendislik anayasasının (bölüm 18) DevKit için sınıflandırması. DevKit bir masaüstü aracıdır:
sunucusu, veritabanı, kullanıcı hesabı ve merkezi verisi yoktur. Bir koşul değişirse bu belge de değişir.

## Öncelikli 10 gereksinim

| Konu | Sınıf | DevKit'teki karşılığı |
|---|---|---|
| Idempotency | MUST | Aynı liste tekrar kurulabilir: kurulu uygulama "Zaten güncel" olur (`src/Installer.ps1`). İkinci "Kur" tıklaması ve ikinci kopya engellenir (`Ui.ps1`, `Bootstrap.ps1`). |
| Yetkilendirme ve RBAC | NOT REQUIRED | Hesap ve rol yok. En az yetki ilkesi geçerli: tek UAC izni, tarayıcı normal kullanıcıyla açılır, CI varsayılan olarak yalnızca okur. |
| Transaction | NOT REQUIRED | Veritabanı yok. Bozuk liste bütünüyle reddedilir; yarım seçim uygulanmaz. |
| Rate limiting | NOT REQUIRED | Sunulan API yok. DevKit GitHub'a yalnızca tıklamada bir-iki istek gönderir. |
| Retry, backoff, circuit breaker | MUST / NOT REQUIRED | Yalnızca geçici kodlarda en çok 2 yeniden deneme (5 ve 15 sn, rastgele payla). Devre kesici gereksiz: iş kısa ve sınırlı. |
| Loglama | MUST | Yerel JSON günlük, son 10 dosya, kullanıcı klasörü gizli. Merkezi toplama bilinçli olarak yok: kullanıcı verisi toplanmaz. |
| Dağıtık izleme | NOT REQUIRED | Tek süreç. Her satırdaki `run` ve `attempt` yeterli. |
| Yedekleme ve kurtarma | SHOULD | Kod ve sürümler GitHub'da, kullanıcı listesi kendi hesabında. Merkezi veri olmadığından RPO/RTO tanımsız. |
| Yük dengeleme | NOT REQUIRED | Dağıtımı GitHub Releases yapar. |
| CI/CD ve test | MUST | `ci.yml`, `release.yml`; `apps.yml` elle başlatılır ve yeni uygulamaları temiz makinede gerçekten kurar; ön sürüm etiketi staging görevini görür, geri dönüş `SECURITY.md`'de. |

## Diğer bölümler

| Bölüm | MUST | SHOULD | CONDITIONAL | NOT REQUIRED |
|---|---|---|---|---|
| 3 Mimari | Mantığın pencereden ayrı olması | Kararların yazılması (tasarım belgesi) | | DDD, Repository, Unit of Work |
| 4 Güvenlik | Girdi doğrulama, komut enjeksiyonu önleme, boyut sınırı, HTTPS, sır barındırmama | Statik analiz, action'ları SHA'ya sabitleme, sürümün kaynak kanıtı | Kod imzalama: kullanıcı kitlesi oluşunca (gerekçe: v0.2 tasarımı, bölüm 5) | Oturum, JWT, CSRF, SQL enjeksiyonu |
| 5 Dayanıklılık | Zaman sınırı, hatada devam, düzgün durdurma, tek kopya | | | Saga, Outbox, kuyruk |
| 6, 7, 13 Ölçek, veritabanı, kuyruk | | | | Tümü |
| 8 API | Yanıt doğrulama, zaman sınırı | Liste biçiminde sürüm alanı | | Sayfalama, OpenAPI |
| 9 İzlenebilirlik | Hatanın kullanıcıya ve günlüğe yansıması | Haftalık katalog denetimi | | Prometheus, SLO |
| 10, 14 DevOps, kod kalitesi | Otomatik derleme, etiketten sürüm, SHA-256 | Semantik sürüm | | Docker, Kubernetes |
| 11 Test | Birim, sahte winget, eş zamanlılık, hata senaryoları | Temiz Windows denemesi | | Yük testi |
| 12 Performans | Pencerenin donmaması | | Paralel kurulum: Windows Installer aynı anda tek kuruluma izin verdiği için yok | |
| 16 Arayüz | Yükleniyor, boş, hata ve başarı durumları | Klavye, erişilebilir adlar | | Token saklama |
| 17 Kurumsal | Gizlilik | Türkçe ve İngilizce, UTC günlük | Yeni diller | Çok kiracılık, para birimi |

## Bölüm 21'in soruları

| Soru | Cevap |
|---|---|
| Aynı işlem iki kez, iki kopya aynı anda | İkinci tıklama yok sayılır, ikinci kopya kapanır, kurulu uygulama atlanır |
| Dış servis yanıt vermezse | GitHub 15 sn, ağ kontrolü 5 sn sonra hata verir; seçim korunur |
| Ortasında kapanırsa | Süren kurulum biter, kalan başlamaz; yeniden açıp aynı liste kurulur |
| Kötü niyetli veri | Liste yalnızca katalogdaki adları seçebilir |
| Trafik 10 katına çıkarsa | Dosyayı GitHub dağıtır; DevKit tarafında kaynak yok |
| Hata nasıl fark edilir | Satırda neden, özette sayı, günlükte kod ve çıktı |
| Yayın ve geri alma | Etiketle yayın, sürüm silerek geri dönüş |

## Bilinen riskler ve borçlar

- Betik imzasız; açılış komutu yönetici olarak uzaktan kod çalıştırır. Güven, depo sahibinin hesabına dayanır.
- winget onarımı PowerShell Galerisi'nden modül indirir ve kendi zaman sınırı yoktur; pencere bu sırada kullanılabilir kalır.
- 30 dakikayı aşan kurulum zorla kapatılmaz; yarım kurulum bırakmamak için bilinçli karar.
- Temiz Windows denemeleri yapılmadı: [release-checklist.md](release-checklist.md).
