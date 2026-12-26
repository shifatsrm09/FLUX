# FLUX AppImage for Linux x86_64

Download the AppImage from [GitHub Releases](https://github.com/shifatsrm09/FLUX/releases/latest).

In your file manager, open the AppImage properties, allow execution as a program, and double-click it.
Alternatively, in the download directory run the following commands, replacing VERSION with the release number.

~~~sh
chmod +x FLUX-VERSION-x86_64.AppImage
./FLUX-VERSION-x86_64.AppImage
~~~

The AppImage includes Qt and VLC. Docker is only used for packaging.
If the system cannot mount the AppImage with FUSE, run it with the --appimage-extract-and-run option.

To update, close FLUX, download the newer AppImage, and allow it to run.
