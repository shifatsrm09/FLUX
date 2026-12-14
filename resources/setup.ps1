$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($action -eq 'ipa') {
    $release = Invoke-RestMethod 'https://api.github.com/repos/shifatsrm09/FLUX-ios/releases/tags/v0.1.0' -TimeoutSec 30 -UserAgent 'FLUX-Desktop'
    $asset = $release.assets | Where-Object name -eq 'FLUX.ipa'
    if ($asset.digest -notmatch '^sha256:[a-f0-9]{64}$') { throw 'Missing digest' }
    $dir = Join-Path $env:LOCALAPPDATA 'FLUX\iOS\v0.1.0'
    New-Item -Path $dir -ItemType Directory -Force | Out-Null
    $file = Join-Path $dir 'FLUX.ipa'
    $tmp = Join-Path $dir ([guid]::NewGuid().ToString())
    try {
        Invoke-WebRequest -UseBasicParsing 'https://github.com/shifatsrm09/FLUX-ios/releases/download/v0.1.0/FLUX.ipa' -OutFile $tmp -TimeoutSec 300
        if (('sha256:' + (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash) -ne $asset.digest) { throw 'Checksum mismatch' }
        Move-Item -LiteralPath $tmp -Destination $file -Force
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp }
    }
    Start-Process explorer.exe -ArgumentList ('/select,"' + $file + '"')
    return
}

try { $itunes = [bool](Get-AppxPackage -Name AppleInc.iTunes) }
catch { $itunes = $null }
$alt = (Test-Path "$env:ProgramFiles\AltServer\AltServer.exe") -or
       (Test-Path "${env:ProgramFiles(x86)}\AltServer\AltServer.exe") -or
       [bool](Get-Process AltServer -ErrorAction SilentlyContinue)
if ($action -eq 'check') {
    try { $phone = [bool](Get-CimInstance Win32_PnPEntity -Filter "Name LIKE '%iPhone%' AND Status='OK' AND Present=TRUE") }
    catch { $phone = $null }
    @{itunes=$itunes; alt=$alt; phone=$phone} | ConvertTo-Json -Compress
} elseif ($action -eq 'dependencies') {
    if (!$itunes) { Start-Process 'ms-windows-store://pdp/?ProductId=9PB2MZ1ZMB1S' }
    if (!$alt) {
        $dir = Join-Path $env:TEMP ('FluxSetup-' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $dir | Out-Null
        $zip = Join-Path $dir 'AltInstaller.zip'
        Invoke-WebRequest -UseBasicParsing 'https://cdn.altstore.io/file/altstore/altinstaller.zip' -OutFile $zip -TimeoutSec 120
        Expand-Archive -LiteralPath $zip -DestinationPath $dir
        $setup = Get-ChildItem -LiteralPath $dir -Filter Setup.exe -Recurse -File | Select-Object -First 1
        if (!$setup) { throw 'Missing installer' }
        Start-Process explorer.exe -ArgumentList ('/select,"' + $setup.FullName + '"')
    }
}
