# bina.az → Telegram bildiriş botu

Kriteriyalarınıza uyğun yeni elan bina.az-da çıxan kimi Telegram-a şəkli, qiyməti və linki ilə mesaj göndərir.
Windows-un öz PowerShell-i ilə işləyir, heç nə quraşdırmaq lazım deyil.

## 1. Telegram botu yaradın (bir dəfə)

1. Telegram-da **@BotFather**-ı açın → `/newbot` yazın → ad verin.
2. Verdiyi **token**-i kopyalayın (`123456:ABC...` kimi).
3. `config.example.json` faylını **`config.json`** adı ilə kopyalayın və `telegram_token`-ə token-i yazın.
4. Telegram-da yeni botunuzu açıb **/start** yazın.
5. chat_id-ni tapın:
   ```powershell
   powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -GetChatId
   ```
   Çıxan rəqəmi `config.json`-da `telegram_chat_id`-ə yazın.
6. Yoxlayın:
   ```powershell
   powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -Test
   ```

> Token şifrə kimidir: heç kimə göndərməyin, `config.json`-u paylaşmayın.

## 2. Kriteriyalarınızı yazın (`config.json` → `searches`)

Bir neçə axtarış ola bilər. Hər birinin adı (`name`) mesajda göstərilir.

| Sahə | Mənası | Nümunə |
|---|---|---|
| `cityId` | Şəhər (`"1"` = Bakı) | `"1"` |
| `categoryId` | `"1"` Mənzil (hamısı), `"2"` Yeni tikili, `"3"` Köhnə tikili, `"5"` Həyət evi/Bağ evi, `"7"` Ofis, `"8"` Qaraj, `"9"` Torpaq, `"10"` Obyekt | `"2"` |
| `leased` | `false` alqı-satqı, `true` kirayə | `false` |
| `roomIds` | Otaq sayı: `"1"`…`"4"`, `"5+"` | `["2","3"]` |
| `priceFrom` / `priceTo` | Qiymət (AZN) | `150000` |
| `areaFrom` | Minimum sahə (m²) | `60` |
| `locationIds` | Rayon/metro/qəsəbə ID-ləri: **`rayonlar.txt`** faylına baxın | `["8","5"]` |
| `hasRepair` | Yalnız təmirli | `true` |

Saytın filtrində olmayan əlavə seçimlər (`filter`-in yanında yazılır, içində yox):

- `"exclude_daily_rent": true`: günlük kirayələri göstərmə
- `"owner_only": true`: yalnız mülkiyyətçilər (agentlik yox)

Kriteriyaları yoxlamaq üçün Telegram-a heç nə göndərmədən hazırda uyğun gələn elanlara baxın:
```powershell
powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -DryRun
```

## 3. İşə salın

`start.bat` faylını iki dəfə klikləyin. Pəncərə açıq qaldıqca bot hər 3 dəqiqədən bir yoxlayır
(`check_interval_minutes` ilə dəyişmək olar, 1 dəqiqədən az etməyin).

İlk işə salınmada bot mövcud elanları sadəcə yadda saxlayır və göndərmir. Bundan sonra yalnız **yeni** elanlar gəlir.

### Kompüter açılanda avtomatik başlasın

`Win+R` düyməsini basın, `shell:startup` yazın və açılan qovluğa `start.bat`-ın **qısayolunu** (shortcut) qoyun.

## 4. Kompüter bağlı olanda da işləsin: GitHub Actions (pulsuz)

Bot GitHub-ın serverində hər 5 dəqiqədən bir işə düşür. Sizin kompüteriniz açıq olmamalıdır.

1. https://github.com-da hesab açın (yoxdursa).
2. **New repository** → ad verin (məs. `bina-bot`) → **Public** seçin → *Create*.
   > **Public** olmalıdır: private repoda pulsuz limit (ayda 2000 dəqiqə) hər 5 dəqiqəlik yoxlamaya çatmır.
   > Repoda yalnız kod, kriteriyalarınız və elan ID-ləri olacaq. Token orada **olmayacaq**.
3. Repoda **Settings → Secrets and variables → Actions → New repository secret** ilə iki secret əlavə edin:
   - `TELEGRAM_TOKEN`: BotFather-ın verdiyi token
   - `TELEGRAM_CHAT_ID`: `-GetChatId` ilə tapdığınız rəqəm
4. Bu qovluğu repoya yükləyin (PowerShell-də, `<istifadeci>` yerinə GitHub adınızı yazın):
   ```powershell
   cd C:\oracle-ai\bina-bot
   git init -b main
   git add .
   git commit -m "bina.az botu"
   git remote add origin https://github.com/<istifadeci>/bina-bot.git
   git push -u origin main
   ```
   > `config.json`-a token yazmısınızsa, yükləmədən **əvvəl** onu yenidən `BURAYA_BOTFATHER_TOKENI` edin. Serverdə token secret-dən götürülür.
5. Repoda **Actions** tabına keçin → *bina.az yeni elanlar* → **Run workflow**. İlk işə salınmada bot mövcud elanları yadda saxlayır, sonra yeni elanlar Telegram-a gəlir.

Kriteriyaları dəyişmək üçün GitHub-da `config.json`-u redaktə edib *Commit* etmək kifayətdir.

**GitHub-ın məhdudiyyətləri:** cədvəl dəqiq deyil, yoğun vaxtlarda yoxlamalar 5 yox, 10–15 dəqiqədən bir ola bilər.
Repo 60 gün ərzində heç dəyişməsə, GitHub cədvəli dayandırır. Bot hər yeni elanda `seen.json`-u yenilədiyi üçün bu, adətən baş vermir.
Dayansa, **Actions** tabında *Enable workflow* düyməsini basın.

Bot GitHub-da işləyəndə öz kompüterinizdə `start.bat`-ı işə salmayın, yoxsa hər elan iki dəfə gələ bilər.

## Qeydlər

- Görülmüş elanlar `seen.json`-da saxlanılır, log isə `bina-bot.log`-dadır. `seen.json`-u silsəniz, bot yenidən "ilk işə salınma" rejiminə keçir.
- Axtarışın adını dəyişsəniz, o axtarış yeni hesab olunur (ilk dəfə göndərmədən yadda saxlayır).
- Saytda **irəli çəkilmiş (bumped)** köhnə elan ilk dəfə sizin axtarışınıza düşürsə, o da yeni kimi gələ bilər.
- Bot bina.az-ın öz veb-saytının istifadə etdiyi sorğudan istifadə edir. Sayt yenilənsə və logda `PersistedQueryNotFound` görünsə, `bina-bot.ps1`-dəki `$SearchHash`-i yeniləmək lazımdır.
