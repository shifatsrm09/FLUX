param([hashtable]$ProgressState = @{})
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Set-Location -LiteralPath $root
function Invoke-Tool($program, [string[]]$arguments) {
    # Windows PowerShell treats redirected native warnings as error records.
    $ErrorActionPreference = 'Continue'
    & $program @arguments *>> $ProgressState.Log
    if ($LASTEXITCODE -ne 0) { throw "$program failed (exit $LASTEXITCODE)" }
}

try {
    $version = $env:FLUX_RELEASE_VERSION
    if ($version -notmatch '^[1-9][0-9]{0,4}(\.(0|[1-9][0-9]{0,4})){2}$' -or
        ($version.Split('.') | Where-Object { [int]$_ -gt 65535 })) {
        throw 'Expected build MAJOR.MINOR.PATCH (each component up to 65535, major at least 1).'
    }
    $release = "$root\dist\Release-v$version"
    if (Test-Path -LiteralPath $release) { throw "$release already exists. No changes made." }

    $qt = 'C:\Qt\6.8.0\msvc2022_64'
    $vlc = "$env:ProgramFiles\VideoLAN\VLC"
    $nsis = "$root\tools\nsis\nsis-3.10\Bin\makensis.exe"
    if (!(Test-Path $nsis)) { $nsis = (Get-Command makensis.exe).Source }
    $cmake = (Get-Command cmake.exe).Source
    Get-Command ffmpeg.exe | Out-Null
    $deploy = "$qt\bin\windeployqt.exe"
    foreach ($path in $deploy,"$vlc\plugins","$vlc\libvlc.dll") {
        if (!(Test-Path $path)) { throw "Missing dependency: $path" }
    }

    # Concurrent releases would share VERSION.txt and the CMake build tree.
    [IO.Directory]::CreateDirectory("$root\build") | Out-Null
    try {
        $lock = [IO.File]::Open("$root\build\release.lock",'OpenOrCreate','ReadWrite','None')
    } catch [IO.IOException] {
        throw "Cannot lock build\release.lock. Check for another running release build."
    }
    $ProgressState.Log = "$root\build\release-$version.log"
    Set-Content -LiteralPath $ProgressState.Log -Value "FLUX $version" -Encoding Unicode
    $ProgressState.Step = 1
    Set-Content VERSION.txt $version -Encoding ascii
    $build = "$root\build\standalone"
    Invoke-Tool $cmake @('-S',$root,'-B',$build,'-G','Visual Studio 17 2022','-A','x64',"-DCMAKE_PREFIX_PATH=$qt",'-DFLUX_STORE_BUILD=OFF')
    $ProgressState.Step = 2
    Invoke-Tool $cmake @('--build',$build,'--config','Release','--target','FLUX','FluxSetupSplash','--parallel','4')

    $ProgressState.Step = 3
    $stage = "$root\dist\.stage-$([guid]::NewGuid())"
    $app = "$stage\app"
    $out = "$stage\output"
    New-Item -ItemType Directory -Path $app,$out | Out-Null
    $bin = "$build\Release"
    foreach ($exe in 'FLUX.exe','FluxSetupSplash.exe') {
        if ((Get-Item "$bin\$exe").VersionInfo.FileVersion -ne "$version.0") {
            throw "Unexpected version in $exe"
        }
    }
    Copy-Item "$bin\FLUX.exe" $app
    foreach ($item in 'libvlc.dll','libvlccore.dll','plugins','lua','COPYING.txt') {
        Copy-Item "$vlc\$item" $app -Recurse
    }
    New-Item -ItemType Directory "$app\resources" | Out-Null
    foreach ($item in 'flux.ico','media_library.json','icc_library.json','circle_library.json') {
        Copy-Item "resources\$item" "$app\resources"
    }
    Invoke-Tool $deploy @('--release','--no-compiler-runtime','--qmldir',"$root\qml","$app\FLUX.exe")
    $crt = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2022\*\VC\Redist\MSVC\14.*\x64\Microsoft.VC143.CRT" |
        Sort-Object { [version]$_.Parent.Parent.Name } -Descending | Select-Object -First 1
    if (!$crt) { throw 'Missing Visual Studio 2022 x64 CRT' }
    Copy-Item "$($crt.FullName)\*.dll" $app
    foreach ($item in 'platforms\qwindows.dll','Qt6Quick.dll','msvcp140.dll','plugins\codec\libavcodec_plugin.dll') {
        if (!(Test-Path "$app\$item")) { throw "Missing runtime component: $item" }
    }

    $ProgressState.Step = 4
    Invoke-Tool $nsis @('/V2',"/DAPPDIR=$app","/DOUTDIR=$out","/DBINDIR=$bin","$root\installer\installer.nsi")
    $installer = "$out\FLUX-$version-Setup.exe"
    if (!(Test-Path -LiteralPath $installer -PathType Leaf)) { throw "Missing $installer" }
    $ProgressState.Step = 5
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($app,"$out\FLUX-$version-win64-portable.zip")

    # Build the Store binary separately so it never uses the GitHub updater.
    $ProgressState.Step = 7
    $msix = "$out\FLUX-$version.msix"
    & "$root\installer\msix\make-msix.ps1" -Qt $qt -OutputPath $msix -ProgressState $ProgressState `
        -IdentityName 'CFAT.FLUXDesktop' `
        -Publisher 'CN=365BDB04-0030-4000-B36F-5193B219CE03' -PublisherDisplayName 'CFAT' *>> $ProgressState.Log
    $ProgressState.Step = 12
    if (!(Test-Path -LiteralPath $msix -PathType Leaf)) { throw "Missing $msix" }

    [IO.Directory]::Move($out,$release)
    $ProgressState.Published = $true
} finally {
    if ($lock) { $lock.Dispose() }
    if ($stage -and (Test-Path -LiteralPath $stage)) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
