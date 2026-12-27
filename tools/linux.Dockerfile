FROM ubuntu:22.04 AS builder
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl python3-pip build-essential cmake ninja-build pkg-config \
    libgl-dev libegl-dev libvulkan-dev libxkbcommon-x11-0 libxcb-cursor0 \
    libxcb-icccm4 libxcb-keysyms1 libxcb-shape0 libxcb-xinerama0 libxcb-randr0 \
    libxcb-render-util0 libfontconfig1 libdbus-1-3 libwayland-egl1 libwayland-cursor0 \
    libvlc-dev vlc-plugin-base vlc-plugin-video-output vlc-plugin-access-extra \
    vlc-plugin-video-splitter vlc-plugin-visualization squashfs-tools \
    && rm -rf /var/lib/apt/lists/*
RUN pip3 install --no-cache-dir aqtinstall==3.3.0 \
    && aqt install-qt linux desktop 6.8.0 linux_gcc_64 -O /opt/Qt
ENV QT_ROOT=/opt/Qt/6.8.0/gcc_64
RUN curl -fsSL --retry 3 https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 -o /runtime \
    && echo "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  /runtime" | sha256sum -c -

RUN aqt install-qt linux desktop 6.8.0 linux_gcc_64 -O /opt/Qt --noarchives --modules qtwebsockets
WORKDIR /src
COPY CMakeLists.txt VERSION.txt README.md ./
COPY cmake cmake
COPY web/index.html web/
COPY resources resources
COPY third_party third_party
COPY src src
COPY tests tests
COPY qml qml
RUN cmake -S . -B /build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$QT_ROOT" \
    && cmake --build /build --target FLUX --parallel 4
COPY tools/package-appimage.sh tools/
RUN sed -i 's/\r$//' tools/package-appimage.sh && bash tools/package-appimage.sh

FROM scratch
COPY --from=builder /out/ /
