# GitHub-a yükləmək üçün təlimat

Bu qovluq bina.az → Telegram bildiriş botudur. GitHub Actions-da hər 5 dəqiqədən bir avtomatik işləyir.
Telegram token-i bu arxivdə **yoxdur**, o, GitHub Secrets-ə ayrıca əlavə olunur.

## 1. Repo yaradın

github.com → **+ → New repository**
- Name: `bina-bot`
- **Public**. Private repoda pulsuz Actions dəqiqələri hər 5 dəqiqəlik işə salınmaya çatmır.
- README, .gitignore, license seçimlərini **işarələməyin** (repo boş olmalıdır).

## 2. Faylları yükləyin

Arxivi açın. İçində hazır git reposu var (`.git` qovluğu), ona görə sadəcə remote əlavə edib push etmək kifayətdir:

```bash
cd bina-bot
git remote add origin https://github.com/<ISTIFADECI>/bina-bot.git
git push -u origin main
```

> Faylları GitHub-ın veb interfeysi ilə yükləməyin. Gizli `.github` qovluğu çox vaxt yüklənmir, onsuz isə bot işləmir.

## 3. Secrets əlavə edin

Repo → **Settings → Secrets and variables → Actions → New repository secret**:

| Name | Dəyər |
|---|---|
| `TELEGRAM_TOKEN` | Botun token-i. Botun sahibindən alın, **heç yerdə açıq yazmayın** |
| `TELEGRAM_CHAT_ID` | Bildirişləri alacaq adamın chat_id-si |

## 4. İşə salın və yoxlayın

Repo → **Actions** → (soruşsa *I understand, enable workflows*) → **bina.az yeni elanlar** → **Run workflow**.

- Yaşıl ✓ çıxırsa, bot işləyir. Bundan sonra hər 5 dəqiqədən bir avtomatik işə düşəcək.
- Qırmızı ✗ çıxırsa, run-a klikləyin, **Yeni elanları yoxla** addımının logunu açıb botun sahibinə göndərin.

Bot hər yeni elandan sonra `seen.json`-u repoya özü commit edir. Bu normaldır.

## 5. Vacib

GitHub-da bot işləməyə başlayandan sonra, botun sahibi öz kompüterindəki botu dayandırmalıdır. Əks halda hər elan iki dəfə gələcək.
