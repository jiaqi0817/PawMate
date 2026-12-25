#!/bin/zsh
set -eu
cd "${0:A:h}/../.build"
version=1.6.0
if [[ ! -f libwebp-$version.tar.gz ]]; then
  curl -fsSL --retry 2 --max-time 70 https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-$version.tar.gz -o libwebp-$version.tar.gz
fi
echo "e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564  libwebp-$version.tar.gz"|shasum -a 256 -c -
[[ -d libwebp-$version ]] || tar xzf libwebp-$version.tar.gz
export PATH="$PWD/llvm/bin:$PATH"
cd libwebp-$version
./configure --build=arm-apple-darwin --host=x86_64-w64-mingw32 --disable-shared --enable-static --enable-libwebpdecoder --disable-libwebpdemux --disable-libwebpmux --disable-experimental --disable-gl --disable-png --disable-tiff --disable-gif --disable-jpeg --disable-wic --disable-sdl --disable-threading --disable-libwebpextras > ../webp.configure 2>&1 || { tail -25 ../webp.configure; exit 2;}
make -j 6 -C sharpyuv >../webp.sharp 2>&1
make -j 6 -C src >../webp.make 2>&1 || { tail -25 ../webp.make; exit 2;}
ls -lh src/.libs/libwebpdecoder.a
