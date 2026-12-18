# FLUX Desktop MSIX

Run from the repository root in PowerShell on Windows x64. The script uses
VS 2022 with the C++ tools, Windows 10/11 SDK, CMake, Qt 6.8 MSVC x64
(override with -Qt), VLC x64 in Program Files, and FFmpeg on PATH.

```powershell
.\installer\msix\make-msix.ps1 -Preview
```

This builds a separate Release target under build/msix-build with the standalone
updater disabled. The unsigned preview in dist has a placeholder identity.
Do not submit it or expect it to install directly.

For the Store build, use the packaged product's exact Package/Identity/Name,
Package/Identity/Publisher and Package/Properties/PublisherDisplayName from
Partner Center under Product management > Product identity.

```powershell
.\installer\msix\make-msix.ps1 -IdentityName 'CFAT.FLUXDesktop' -Publisher 'CN=365BDB04-0030-4000-B36F-5193B219CE03' -PublisherDisplayName 'CFAT'
```

The unsigned Store package is written to dist with the suffix -store.msix.
The version comes from CMake with a zero fourth component. For a new release,
increment the project version before packaging. Test installation, playback,
library access and updates on Windows before publishing. The runFullTrust
capability is for the existing Win32 Qt application and its native VLC runtime.
