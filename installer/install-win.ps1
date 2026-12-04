# Установщик ИИ-помощника (Hermes Agent) для интенсива HC7 — Windows 10/11, без WSL.
# Запуск (PowerShell):
#   $env:HC7_KEY="sk-..."; powershell -NoProfile -ExecutionPolicy Bypass -File install-win.ps1
# Что делает: ставит Hermes закреплённой версии с GitHub (сайт Hermes из России закрыт),
# подключает модель через ключ интенсива, кладёт характер, навыки и демо-файлы,
# проверяет связь. Повторный запуск безопасен.
# Continue, а не Stop: в Windows PowerShell 5.1 вывод программ в stderr при Stop роняет скрипт.
# Ошибки командлетов ловим явно через -ErrorAction Stop.
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$HermesCommit = 'a6d60eda2aa6d0bf59189a79647ca8e35600a141'   # Hermes v0.23.6, проверен 04.12.2026
$Site    = 'https://hardcoding.proaicommunity.online/hermes/setup'
$BaseUrl = 'https://api.unorouter.com/v1'
$Model   = 'gpt-6.2-sol'
$Work    = Join-Path $env:USERPROFILE 'HermesWork'
$script:Step = '?'

function Say($t) { Write-Host "`n==> $t" -ForegroundColor Cyan }
function Ok($t)  { Write-Host "    OK: $t" }
function Die($t) { Write-Host "`nОШИБКА: $t" -ForegroundColor Red; Write-Host "HC7_RESULT=FAIL step=$script:Step"; exit 1 }
function Refresh-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path','User') + ';' + [Environment]::GetEnvironmentVariable('Path','Machine')
}
function Find-Hermes {
  Refresh-Path
  $c = Get-Command hermes -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $cand = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'hermes') -Recurse -Depth 4 -Include 'hermes.exe','hermes.cmd' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cand) { $env:Path = $cand.DirectoryName + ';' + $env:Path; return $cand.FullName }
  return $null
}

try {
  $script:Step = 'проверка компьютера'
  Say '1/7 Проверяю компьютер'
  $os = [Environment]::OSVersion.Version
  if ($os.Major -lt 10) { Die "нужна Windows 10 или 11" }
  Ok ("Windows {0}.{1} build {2}, {3}" -f $os.Major, $os.Minor, $os.Build, $env:PROCESSOR_ARCHITECTURE)
  $drive = (Get-Item $env:LOCALAPPDATA).PSDrive
  $freeGb = [math]::Floor($drive.Free / 1GB)
  if ($freeGb -lt 5) { Die "мало места на диске ${drive}: свободно $freeGb ГБ, нужно от 5 ГБ" }
  Ok "свободно $freeGb ГБ"

  $script:Step = 'проверка ключа'
  Say '2/7 Проверяю ключ интенсива'
  $key = $env:HC7_KEY
  if (-not $key -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
    $sec = Read-Host 'Вставьте ключ интенсива (sk-...)' -AsSecureString
    $key = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
  }
  $key = ("$key").Trim()
  if (-not $key.StartsWith('sk-')) { Die 'ключ не задан или не похож на ключ (должен начинаться с sk-). Возьмите его в закрепе группы интенсива' }
  try { Invoke-RestMethod -ErrorAction Stop -Uri "$BaseUrl/models" -Headers @{ Authorization = "Bearer $key" } -TimeoutSec 30 | Out-Null }
  catch { Die "ключ не принят ($($_.Exception.Message)). Проверьте, что скопировали его целиком" }
  Ok 'ключ работает'

  $script:Step = 'установка Hermes'
  Say '3/7 Ставлю Hermes (5–15 минут, ничего не закрывайте)'
  $tmp = Join-Path $env:TEMP ('hc7-' + [guid]::NewGuid().ToString('N').Substring(0,8))
  New-Item -ErrorAction Stop -ItemType Directory -Path $tmp | Out-Null
  $inst = Join-Path $tmp 'hermes-install.ps1'
  try { Invoke-WebRequest -ErrorAction Stop -UseBasicParsing -TimeoutSec 120 -Uri "https://raw.githubusercontent.com/NousResearch/hermes-agent/$HermesCommit/scripts/install.ps1" -OutFile $inst }
  catch {
    try { Invoke-WebRequest -ErrorAction Stop -UseBasicParsing -TimeoutSec 120 -Uri "$Site/mirror/hermes-install.ps1" -OutFile $inst }
    catch { Die 'не скачался установщик Hermes ни с GitHub, ни с зеркала' }
  }
  & powershell -NoProfile -ExecutionPolicy Bypass -File $inst -NonInteractive -Commit $HermesCommit -SkipBrowser -SkipComputerUse
  if ($LASTEXITCODE -ne 0) { Die "официальный установщик Hermes завершился с кодом $LASTEXITCODE" }
  $hermes = Find-Hermes
  if (-not $hermes) { Die 'Hermes поставился, но команда hermes не найдена. Закройте окно, откройте PowerShell заново и запустите установку ещё раз' }
  Ok ((& hermes --version 2>$null | Select-Object -First 1))

  $script:Step = 'подключение модели'
  Say '4/7 Подключаю модель'
  & hermes config set model.provider custom | Out-Null
  & hermes config set model.base_url $BaseUrl | Out-Null
  & hermes config set model.default $Model | Out-Null
  & hermes config set model.key_env CUSTOM_API_KEY | Out-Null
  $envFile = (& hermes config env-path | Select-Object -Last 1).Trim()
  New-Item -ErrorAction Stop -ItemType Directory -Force -Path (Split-Path $envFile) | Out-Null
  $lines = @()
  if (Test-Path $envFile) { $lines = @(Get-Content $envFile | Where-Object { $_ -notmatch '^CUSTOM_API_KEY=' }) }
  $lines += "CUSTOM_API_KEY=$key"
  [IO.File]::WriteAllLines($envFile, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
  Ok "модель $Model, ключ сохранён в настройках Hermes"

  $script:Step = 'характер и навыки'
  Say '5/7 Кладу характер помощника, навыки и примеры'
  $hhome = Split-Path ((& hermes config path | Select-Object -Last 1).Trim())
  $kitTar = Join-Path $tmp 'kit.tar.gz'
  try { Invoke-WebRequest -ErrorAction Stop -UseBasicParsing -TimeoutSec 120 -Uri "$Site/hc7-kit.tar.gz" -OutFile $kitTar }
  catch { Die "не скачался комплект навыков с $Site" }
  $kit = Join-Path $tmp 'kit'; New-Item -ErrorAction Stop -ItemType Directory -Path $kit | Out-Null
  & tar.exe -xzf $kitTar -C $kit
  if ($LASTEXITCODE -ne 0) { Die 'не распаковался комплект навыков' }
  $soul = Join-Path $hhome 'SOUL.md'
  if ((Test-Path $soul) -and -not (Test-Path "$soul.original")) { Copy-Item -ErrorAction Stop $soul "$soul.original" }
  Copy-Item -ErrorAction Stop (Join-Path $kit 'SOUL.md') $soul -Force
  $skills = Join-Path $hhome 'skills\hc7'
  New-Item -ErrorAction Stop -ItemType Directory -Force -Path $skills | Out-Null
  Copy-Item -ErrorAction Stop (Join-Path $kit 'skills\hc7\*') $skills -Recurse -Force
  New-Item -ErrorAction Stop -ItemType Directory -Force -Path (Join-Path $Work 'vhod'), (Join-Path $Work 'rezultat') | Out-Null
  Get-ChildItem (Join-Path $kit 'demo') | ForEach-Object {
    $dst = Join-Path (Join-Path $Work 'vhod') $_.Name
    if (-not (Test-Path $dst)) { Copy-Item -ErrorAction Stop $_.FullName $dst }
  }
  Ok ('навыки: ' + ((Get-ChildItem $skills -Directory | ForEach-Object Name) -join ' '))
  Ok "рабочая папка: $Work (vhod — что дать помощнику, rezultat — что он сделал)"

  $script:Step = 'проверка связи'
  Say '6/7 Проверяю связь с моделью'
  Push-Location $Work
  $ans = (& hermes chat -Q -q 'Проверка связи. Ответь ровно одним словом: ГОТОВ' 2>&1 | Out-String)
  Pop-Location
  if ($ans -notmatch '(?i)готов') { Write-Host $ans; Die 'модель не ответила как ожидалось' }
  Ok 'помощник ответил'

  $script:Step = 'итог'
  Say '7/7 Готово'
  & hermes doctor *> $null
  if ($LASTEXITCODE -eq 0) { Ok 'hermes doctor без ошибок' } else { Write-Host '    (hermes doctor показал замечания — для интенсива это не мешает)' }
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Write-Host "`nВсё установлено."
  Write-Host '  Запуск помощника:  откройте PowerShell и напишите  hermes'
  Write-Host "  Рабочая папка:     $Work"
  Write-Host '  Первый шаг:        напишите помощнику «Давай познакомимся»'
  Write-Host 'HC7_RESULT=OK'
}
catch {
  Die ("команда упала на шаге «$script:Step»: " + $_.Exception.Message)
}
