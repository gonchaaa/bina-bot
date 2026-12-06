<#
  bina.az yeni elan bildiriş botu (Telegram)
  ------------------------------------------
  config.json-dakı axtarışlara uyğun yeni elan çıxan kimi Telegram-a mesaj göndərir.

  İşə salmaq:
    powershell -ExecutionPolicy Bypass -File bina-bot.ps1            # daimi dövr (interval config-dən)
    powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -Once      # bir dəfə yoxla və çıx
    powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -GetChatId # chat_id-ni tap
    powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -Test      # Telegram-a test mesajı göndər
    powershell -ExecutionPolicy Bypass -File bina-bot.ps1 -DryRun    # Telegram-sız: tapılan elanları ekrana yaz
#>
param(
    [switch]$Once,
    [switch]$GetChatId,
    [switch]$Test,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Root       = $PSScriptRoot
$ConfigPath = Join-Path $Root 'config.json'
$SeenPath   = Join-Path $Root 'seen.json'
$LogPath    = Join-Path $Root 'bina-bot.log'

# bina.az saytının öz istifadə etdiyi GraphQL sorğusu (persisted query).
# Sayt yenilənəndə hash dəyişə bilər - onda logda "PersistedQueryNotFound" görünəcək.
$SearchHash = 'b781511a943a4d710eefdf811a24dd4ae353e55d836952603ce0b37fde97d073'
$UserAgent  = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) bina-bot/1.0'

function Write-Log([string]$msg) {
    $line = "{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Host $line
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

function Read-Config {
    if (-not (Test-Path $ConfigPath)) {
        throw "config.json tapılmadı. config.example.json faylını config.json adı ilə kopyalayıb doldurun."
    }
    $c = Get-Content -Raw -Encoding UTF8 $ConfigPath | ConvertFrom-Json
    # Token və chat_id config.json-da (GitHub-a yüklənir) saxlanılmır:
    #  - kompüterdə: secrets.local.json faylında (.gitignore-dadır, GitHub-a getmir)
    #  - GitHub Actions-da: TELEGRAM_TOKEN / TELEGRAM_CHAT_ID gizli dəyişənlərində (Secrets)
    $secretsPath = Join-Path $Root 'secrets.local.json'
    if (Test-Path $secretsPath) {
        $s = Get-Content -Raw -Encoding UTF8 $secretsPath | ConvertFrom-Json
        if ($s.telegram_token)   { $c.telegram_token   = $s.telegram_token }
        if ($s.telegram_chat_id) { $c.telegram_chat_id = $s.telegram_chat_id }
    }
    if ($env:TELEGRAM_TOKEN)   { $c.telegram_token   = $env:TELEGRAM_TOKEN }
    if ($env:TELEGRAM_CHAT_ID) { $c.telegram_chat_id = $env:TELEGRAM_CHAT_ID }
    return $c
}

# --- Telegram -------------------------------------------------------------

function Invoke-Telegram($cfg, [string]$method, [hashtable]$body) {
    $uri   = "https://api.telegram.org/bot$($cfg.telegram_token)/$method"
    $json  = $body | ConvertTo-Json -Depth 5 -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)   # Azərbaycan hərfləri düzgün getsin
    # -DisableKeepAlive: hər dəfə yeni bağlantı aç. İnternet kəsiləndən sonra köhnə "ölü"
    # bağlantının təkrar istifadəsi "The underlying connection was closed" xətası verirdi.
    for ($attempt = 1; ; $attempt++) {
        try {
            return Invoke-RestMethod -Uri $uri -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -DisableKeepAlive -TimeoutSec 30
        } catch {
            if ($attempt -ge 3) { throw }
            Start-Sleep -Seconds (3 * $attempt)
        }
    }
}

function Send-Listing($cfg, [string]$searchName, $item) {
    $url   = "https://bina.az$($item.path)"
    $price = '{0:N0} {1}' -f $item.price.total, $item.price.currency
    $parts = @()
    if ($item.rooms)          { $parts += "$($item.rooms) otaq" }
    if ($item.area.value)     { $parts += "$($item.area.value) $($item.area.units)" }
    if ($item.floor)          { $parts += "mərtəbə $($item.floor)/$($item.floors)" }
    $flags = @()
    if ($item.hasBillOfSale)  { $flags += 'Çıxarış var' }
    if ($item.hasRepair)      { $flags += 'Təmirli' }
    if ($item.hasMortgage)    { $flags += 'İpoteka' }
    $who = if ($item.isBusiness) { 'Agentlik/biznes' } else { 'Mülkiyyətçi' }

    $text = @(
        "🏠 Yeni elan — $searchName"
        "💰 $price"
        ($parts -join ' · ')
        "📍 $($item.location.fullName), $($item.city.name)"
        ($(if ($flags) { $flags -join ' · ' } else { $null }))
        "👤 $who"
        $url
    ) | Where-Object { $_ }
    $caption = $text -join "`n"

    $photo = $item.preview.f460x345
    try {
        if ($photo) {
            Invoke-Telegram $cfg 'sendPhoto' @{ chat_id = $cfg.telegram_chat_id; photo = $photo; caption = $caption } | Out-Null
        } else {
            Invoke-Telegram $cfg 'sendMessage' @{ chat_id = $cfg.telegram_chat_id; text = $caption } | Out-Null
        }
    } catch {
        # Şəkil göndərilməsə, ən azı mətn getsin
        Invoke-Telegram $cfg 'sendMessage' @{ chat_id = $cfg.telegram_chat_id; text = $caption } | Out-Null
    }
}

# --- bina.az --------------------------------------------------------------

function Get-Listings($filter, [int]$count) {
    $vars = @{ first = $count; filter = $filter; sort = 'BUMPED_AT_DESC' } | ConvertTo-Json -Depth 5 -Compress
    $ext  = @{ persistedQuery = @{ version = 1; sha256Hash = $SearchHash } } | ConvertTo-Json -Depth 5 -Compress
    $uri  = 'https://bina.az/graphql?operationName=SearchItems' +
            '&variables='  + [uri]::EscapeDataString($vars) +
            '&extensions=' + [uri]::EscapeDataString($ext)

    $resp = Invoke-WebRequest -Uri $uri -UseBasicParsing -DisableKeepAlive -TimeoutSec 30 -ContentType 'application/json' -Headers @{
        'x-apollo-operation-name' = 'SearchItems'
        'User-Agent'              = $UserAgent
    }
    # Cavabı açıq şəkildə UTF-8 kimi oxu (PowerShell 5.1 bəzən yanlış kodlaşdırır)
    $text = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray())
    $data = $text | ConvertFrom-Json
    if ($data.errors) { throw "bina.az xətası: " + ($data.errors | ConvertTo-Json -Compress -Depth 5) }
    return @($data.data.itemsConnection.edges | ForEach-Object { $_.node })
}

function ConvertTo-Filter($search) {
    # config-dəki "filter" obyektini hashtable-a çevir
    $h = @{}
    foreach ($p in $search.filter.PSObject.Properties) { $h[$p.Name] = $p.Value }
    return $h
}

# --- Görülən elanlar -----------------------------------------------------

function Read-Seen {
    $seen = @{}
    if (Test-Path $SeenPath) {
        $obj = Get-Content -Raw -Encoding UTF8 $SeenPath | ConvertFrom-Json
        foreach ($p in $obj.PSObject.Properties) { $seen[$p.Name] = @($p.Value) }
    }
    return $seen
}

function Save-Seen($seen) {
    # Hər axtarış üçün son 1000 ID-ni saxla
    $out = [ordered]@{}
    foreach ($k in $seen.Keys) { $out[$k] = @($seen[$k] | Select-Object -Last 1000) }
    ($out | ConvertTo-Json -Depth 3) | Out-File -Encoding utf8 $SeenPath
}

function Invoke-Check($cfg, $seen) {
    $count = if ($cfg.items_per_check) { [int]$cfg.items_per_check } else { 30 }
    foreach ($search in $cfg.searches) {
        $name = $search.name
        try {
            $items = Get-Listings (ConvertTo-Filter $search) $count
        } catch {
            Write-Log "[$name] sorğu alınmadı: $($_.Exception.Message)"
            $script:CheckFailed = $true
            continue
        }

        $firstRun = -not $seen.ContainsKey($name)
        if ($firstRun) { $seen[$name] = @() }
        $known = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($id in $seen[$name]) { [void]$known.Add([string]$id) }

        # Saytın filtrində olmayan əlavə şərtlər (config-də istəyə bağlı)
        if ($search.exclude_daily_rent) { $items = @($items | Where-Object { -not $_.isPaidDaily }) }
        if ($search.owner_only)         { $items = @($items | Where-Object { -not $_.isBusiness }) }

        $new = @($items | Where-Object { -not $known.Contains([string]$_.id) })

        if ($firstRun -and -not $DryRun) {
            # İlk dəfə: mövcud elanları "görülmüş" say, köhnələri göndərmə
            Write-Log "[$name] ilk işə salınma: $($items.Count) mövcud elan yadda saxlanıldı (göndərilmədi)."
        } else {
            # Köhnədən yeniyə doğru göndər
            [array]::Reverse($new)
            foreach ($item in $new) {
                if ($DryRun) {
                    Write-Host ("[{0}] {1} | {2} otaq | {3} {4} | {5} | https://bina.az{6}" -f $name, $item.id, $item.rooms, $item.price.total, $item.price.currency, $item.location.fullName, $item.path)
                } else {
                    try {
                        Send-Listing $cfg $name $item
                        Write-Log "[$name] göndərildi: $($item.id)"
                        Start-Sleep -Milliseconds 1200   # Telegram limitinə düşməmək üçün
                    } catch {
                        Write-Log "[$name] Telegram-a göndərilmədi ($($item.id)): $($_.Exception.Message)"
                        continue   # göndərilməyəni "görülmüş" etmə, növbəti dəfə yenə cəhd et
                    }
                }
                $seen[$name] += [string]$item.id
            }
            if ($new.Count -eq 0) { Write-Host "$(Get-Date -Format 'HH:mm:ss')  [$name] yeni elan yoxdur." }
        }

        if ($firstRun) { $seen[$name] += @($items | ForEach-Object { [string]$_.id }) }
        Start-Sleep -Seconds 2   # sayta yük verməmək üçün axtarışlar arasında fasilə
    }
}

# --- Əsas -----------------------------------------------------------------

$cfg = Read-Config

if ($GetChatId) {
    $u = Invoke-RestMethod "https://api.telegram.org/bot$($cfg.telegram_token)/getUpdates"
    if (-not $u.result) { Write-Host "Mesaj tapılmadı. Telegram-da botunuza istənilən mesaj yazın (məs. /start) və yenidən işə salın."; exit }
    $u.result | ForEach-Object { $_.message.chat } | Sort-Object id -Unique |
        ForEach-Object { Write-Host "chat_id: $($_.id)   ($($_.first_name) $($_.username))" }
    exit
}

if ($Test) {
    Invoke-Telegram $cfg 'sendMessage' @{ chat_id = $cfg.telegram_chat_id; text = '✅ bina.az botu işləyir. Yeni elanlar bura gələcək.' } | Out-Null
    Write-Host 'Test mesajı göndərildi.'
    exit
}

$seen = Read-Seen
$interval = if ($cfg.check_interval_minutes) { [double]$cfg.check_interval_minutes } else { 3 }

if ($Once -or $DryRun) {
    $script:CheckFailed = $false
    Invoke-Check $cfg $seen
    if (-not $DryRun) { Save-Seen $seen }
    # GitHub Actions-da bina.az-a qoşulmaq alınmasa, işə salınma "uğursuz" görünsün (GitHub e-poçtla xəbər verir)
    if ($script:CheckFailed -and $env:GITHUB_ACTIONS) { exit 1 }
    exit
}

Write-Log "Bot başladı. Axtarışlar: $(($cfg.searches | ForEach-Object name) -join ', '). Hər $interval dəqiqədən bir yoxlanılır."
# Hər yoxlama ayrıca, yeni PowerShell prosesində (-Once) işləyir.
# Uzun yaşayan proses internet kəsintisindən sonra "ilişib" qalırdı (DNS və TLS xətaları
# saatlarla davam edirdi, halbuki internet artıq işləyirdi). Yeni proses həmişə təmiz başlayır.
# config.json hər dəfə yenidən oxunur, ona görə kriteriyaları dəyişəndə botu yenidən başlatmaq lazım deyil.
$self = $PSCommandPath
while ($true) {
    try {
        $child = Start-Process -FilePath 'powershell.exe' -WorkingDirectory $Root -WindowStyle Hidden -PassThru -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$self`"", '-Once')
        if (-not $child.WaitForExit(10 * 60 * 1000)) {   # 10 dəqiqədən çox çəksə, dayandır
            Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue
            Write-Log "Yoxlama 10 dəqiqədə bitmədi, dayandırıldı."
        }
    } catch {
        Write-Log "Xəta: $($_.Exception.Message)"
    }
    try { $interval = [double](Read-Config).check_interval_minutes } catch {}
    if (-not $interval -or $interval -lt 1) { $interval = 3 }
    Start-Sleep -Seconds ([int]($interval * 60))
}
