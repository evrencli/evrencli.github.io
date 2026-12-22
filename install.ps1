# EVREN CLI kurucu (Windows x64 / ARM64, PowerShell 5.1+).
#
#   irm https://evrencli.github.io/install.ps1 | iex
#   & ([scriptblock]::Create((irm https://evrencli.github.io/install.ps1))) -Uninstall
#
# Yaptigi: son surumun bu bilgisayara uygun .zip arsivini GitHub Releases'ten indirir,
# SHA256SUMS.txt ile dogrular, acar ve paketteki install.ps1'i calistirir (evren zaten
# kuruluysa yukseltir). Yonetici izni gerekmez. Sistem genelindeki betik politikasi
# degismez; izin yalniz dogrulanmis paketin kurucusu icin, o surecte verilir.
# EVREN CLI bagimsiz bir topluluk projesidir; SSYZ veya EVREN tarafindan
# yayimlanmis resmi bir istemci degildir. (Dosya bilerek ASCII'dir.)
& {
  param([switch]$Uninstall)
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $base = if ($env:EVREN_RELEASE_BASE) { $env:EVREN_RELEASE_BASE } else { 'https://github.com/evrencli/evrencli/releases/latest/download' }

  # 32 bit PowerShell'de gercek mimari PROCESSOR_ARCHITEW6432'dedir.
  $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
  switch ($arch) {
    'AMD64' { $target = 'x86_64-pc-windows-msvc' }
    'ARM64' { $target = 'aarch64-pc-windows-msvc' }
    default { throw "evren kurucu: desteklenmeyen islemci: $arch (x64 ve ARM64 destekleniyor)" }
  }

  $tmp = Join-Path ([IO.Path]::GetTempPath()) ('evren-kur-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $tmp | Out-Null
  try {
    Write-Host "evren kurucu: surum bilgisi aliniyor ($target)..."
    $sums = Join-Path $tmp 'SHA256SUMS.txt'
    Invoke-WebRequest -UseBasicParsing -Uri "$base/SHA256SUMS.txt" -OutFile $sums
    $want = $null; $file = $null
    foreach ($line in (Get-Content -LiteralPath $sums)) {
      if ($line -match ('^([0-9a-fA-F]{64})\s+\*?(evren-[0-9A-Za-z.\-]+-' + [regex]::Escape($target) + '\.zip)$')) {
        $want = $Matches[1]; $file = $Matches[2]; break
      }
    }
    if (-not $file) { throw "evren kurucu: bu sistem icin arsiv surumde yok ($target)" }

    Write-Host "evren kurucu: $file indiriliyor..."
    $zip = Join-Path $tmp $file
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$file" -OutFile $zip
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $want) {
      throw 'evren kurucu: SHA256 tutmadi: dosya bozuk ya da degistirilmis; kurulum durduruldu'
    }
    Write-Host 'evren kurucu: SHA256 dogrulandi.'

    Expand-Archive -LiteralPath $zip -DestinationPath $tmp
    $setup = Join-Path (Join-Path $tmp ($file -replace '\.zip$', '')) 'install.ps1'
    if (-not (Test-Path -LiteralPath $setup)) { throw 'evren kurucu: pakette install.ps1 yok' }
    $opts = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $setup)
    if ($Uninstall) { $opts += '-Uninstall' }
    elseif (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\EvrenCLI\evren.exe')) { $opts += '-Upgrade' }
    & powershell.exe @opts
    if ($LASTEXITCODE -ne 0) { throw "evren kurucu: kurulum tamamlanamadi (cikis $LASTEXITCODE)" }
  } finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }
} @args
