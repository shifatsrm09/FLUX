#!/usr/bin/env bash
set -euo pipefail
version=$(tr -d '[:space:]' < VERSION.txt)
app=/AppDir
lib=$app/usr/lib
multi=/usr/lib/x86_64-linux-gnu
mkdir -p "$app/usr/bin" "$lib" "$app/usr/plugins" "$app/usr/qml" /out
install -m755 /build/bin/FLUX "$app/usr/bin/"
cp -r /build/bin/resources "$app/usr/bin/"
cp resources/flux.png "$app/flux.png"
ln -s flux.png "$app/.DirIcon"
cat > "$app/flux.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=FLUX
Exec=FLUX
Icon=flux
Categories=AudioVideo;Player;
Terminal=false
EOF

# Keep native Qt modules, QML imports and dynamically loaded VLC plugins together.
for module in QtQml QtQuick; do
    cp -a "$QT_ROOT/qml/$module" "$app/usr/qml/"
done
for dir in platforms platforminputcontexts imageformats iconengines networkinformation tls \
           xcbglintegrations wayland-*; do
    for path in "$QT_ROOT/plugins"/$dir; do
        if [[ -d $path ]]; then cp -a "$path" "$app/usr/plugins/"; fi
    done
done
cp -a "$multi/vlc" "$lib/"
rm -f "$lib/vlc/plugins/plugins.dat"
cp -L "$multi"/libssl.so.3 "$multi"/libcrypto.so.3 "$lib/"
cat > "$app/usr/bin/qt.conf" <<'EOF'
[Paths]
Prefix=..
Plugins=plugins
QmlImports=qml
EOF
cat > "$app/AppRun" <<'EOF'
#!/bin/sh
base="$(dirname "$(readlink -f "$0")")/usr"
export LD_LIBRARY_PATH="$base/lib:$base/lib/vlc:$base/lib/pulseaudio"
export QT_PLUGIN_PATH="$base/plugins"
export QML_IMPORT_PATH="$base/qml"
export VLC_PLUGIN_PATH="$base/lib/vlc/plugins"
exec "$base/bin/FLUX" "$@"
EOF
chmod 755 "$app/AppRun"

# Include transitive dependencies of dynamically loaded modules as well as FLUX.
# Leave glibc and graphics driver interfaces to the host.
export LD_LIBRARY_PATH="$QT_ROOT/lib:$multi/vlc:$multi/pulseaudio"
find "$app/usr" -type f \( -name FLUX -o -name '*.so' -o -name '*.so.*' \) \
    -print0 | xargs -0 -n 64 ldd > /tmp/dependencies
if grep '=> not found' /tmp/dependencies; then exit 1; fi
awk '$2 == "=>" && $3 ~ /^\// { print $3 }' /tmp/dependencies | sort -u > /tmp/libraries
while read -r src; do
    case "$src" in
        "$lib"/*) continue ;;
    esac
    case "$(basename "$src")" in
        libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libresolv.so.*|libutil.so.*|\
        libGL.so.*|libGLX*.so.*|libEGL*.so.*|libGLdispatch.so.*|libOpenGL.so.*|libdrm*.so.*|libgbm.so.*) continue ;;
    esac
    cp -L "$src" "$lib/"
done < /tmp/libraries

# Device sync needs both the WebSocket library and the dynamically loaded TLS backend.
for dependency in "$lib/libQt6WebSockets.so.6" "$app/usr/plugins/tls/libqopensslbackend.so"; do
    if [[ ! -s "$dependency" ]]; then
        echo "Missing sync runtime: $dependency" >&2
        exit 1
    fi
done

image="/out/FLUX-$version-x86_64.AppImage"
mksquashfs "$app" /filesystem.squashfs -noappend -all-root -comp gzip -no-progress
cat /runtime /filesystem.squashfs > "$image"
chmod 755 "$image"
