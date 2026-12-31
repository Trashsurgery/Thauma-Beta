#!/usr/bin/env bash
# Builds the LGPL FFmpeg that Thauma ships, from FFmpeg's own release source.
# Run in MSYS2 with the UCRT64 compiler on the PATH (MSYSTEM=UCRT64), with `make` and `nasm` installed:
#   tools/build-ffmpeg.sh <ffmpeg source folder> <build folder> <install folder>
# The result is LGPL v2.1 or later: no --enable-gpl, no --enable-nonfree, no --enable-version3 and no
# outside libraries (--disable-autodetect), so only FFmpeg's own code is inside; the compiler's own
# support code (libgcc, winpthreads) is linked in statically, so the DLLs need nothing but Windows. The exact
# configure line is written to <install folder>/CONFIGURE.txt and shipped with the DLLs.
set -euo pipefail
src=$(cd "$1" && pwd)
build=$2
prefix=$3
mkdir -p "$build" "$prefix"
build=$(cd "$build" && pwd)
prefix=$(cd "$prefix" && pwd)
# The compiler bakes source paths into the DLLs (assertion messages, __FILE__), and configure
# writes its whole command line, these folders included, into avutil. A folder under Users would
# put the PC's user name into every package (clean-room audit, 3 Nov 2026, finding 1), so the
# three folders may not be under one: build from somewhere like C:\ffmpeg-build. The source and
# build folders are also mapped to short names in what the compiler bakes in (the compiler sees
# them in Windows form, C:/..., so both forms are mapped); the configure line in avutil still
# names the folders, which is harmless once they hold no user name.
for folder in "$src" "$build" "$prefix"; do
  case "$folder" in
    *[Uu]sers[/\\]*) echo "refusing: $folder is under a Users folder; build FFmpeg from a folder such as C:\\ffmpeg-build" >&2; exit 1 ;;
  esac
done
srcw=$(cd "$src" && pwd -W 2>/dev/null || pwd)
buildw=$(cd "$build" && pwd -W 2>/dev/null || pwd)

opts=(
  --prefix="$prefix"
  --target-os=mingw32 --arch=x86_64
  --enable-shared --disable-static
  --disable-programs --disable-doc
  --disable-autodetect --enable-w32threads
  --disable-avdevice --disable-avfilter --disable-swresample
  --disable-network --disable-protocols --enable-protocol=file
  --disable-debug --enable-stripping
  --extra-ldflags=-static-libgcc --extra-libs=-l:libwinpthread.a
  --extra-cflags=-ffile-prefix-map="$srcw"=ffmpeg-source
  --extra-cflags=-ffile-prefix-map="$src"=ffmpeg-source
  --extra-cflags=-ffile-prefix-map="$buildw"=ffmpeg-build
  --extra-cflags=-ffile-prefix-map="$build"=ffmpeg-build
)

cd "$build"
"$src/configure" "${opts[@]}" | tee configure-output.txt
if grep -qE '^CONFIG_GPL=yes|^CONFIG_NONFREE=yes|^CONFIG_VERSION3=yes' ffbuild/config.mak; then
  echo "refusing: this configuration is not LGPL v2.1" >&2
  exit 1
fi
make -j"$(nproc)"
make install
# The DLLs may need only Windows itself and each other: nothing else is shipped with them.
for dll in "$prefix"/bin/*.dll; do
  bad=$(objdump -p "$dll" | sed -n 's/^\s*DLL Name: //p' | grep -viE '^(kernel32|bcrypt|user32|advapi32|ole32|api-ms-win-[a-z0-9-]+|avutil-[0-9]+|avcodec-[0-9]+|avformat-[0-9]+|swscale-[0-9]+)\.dll$' || true)
  if [ -n "$bad" ]; then echo "refusing: $(basename "$dll") needs $bad" >&2; exit 1; fi
done
# No DLL holds a Users path (the packager checks the same again, clean-room-words.ps1 -Folder).
# grep -a reads the DLL as text; -c counts the lines that hold a hit.
for dll in "$prefix"/bin/*.dll; do
  hits=$(grep -a -c -i -E 'users[/\\]' "$dll" || true)
  if [ "$hits" != "0" ]; then echo "refusing: $(basename "$dll") holds a Users path ($hits places)" >&2; exit 1; fi
done
{
  echo "FFmpeg $(cat "$src/VERSION" 2>/dev/null || echo unknown), built for Thauma"
  line="${opts[*]//$prefix/<install folder>}"
  line="${line//$srcw/<source folder>}"; line="${line//$src/<source folder>}"
  line="${line//$buildw/<build folder>}"; line="${line//$build/<build folder>}"
  echo "configure $line"
  echo
  grep -E '^License' configure-output.txt
} > "$prefix/CONFIGURE.txt"
echo "FFmpeg installed in $prefix"
