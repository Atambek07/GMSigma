#!/usr/bin/env bash
# Сборка Stockfish 11 (GPLv3) для Android без NDK: статически через zig (musl).
# Исходники: https://github.com/official-stockfish/Stockfish/archive/refs/tags/sf_11.tar.gz
# Использование: tools/build_stockfish.sh <путь к Stockfish-sf_11/src> <путь к zig>
set -euo pipefail
SRC=${1:?путь к src}; ZIG=${2:?путь к zig}
OUT=$(cd "$(dirname "$0")/.." && pwd)/engine_bin
mkdir -p "$OUT"
cd "$SRC"
FLAGS="-O3 -std=c++11 -DNDEBUG -w -static -s"
"$ZIG" c++ -target aarch64-linux-musl $FLAGS -DIS_64BIT *.cpp syzygy/*.cpp -o "$OUT/stockfish-arm64-v8a" -lpthread
"$ZIG" c++ -target arm-linux-musleabihf -mcpu=cortex_a7 $FLAGS *.cpp syzygy/*.cpp -o "$OUT/stockfish-armeabi-v7a" -lpthread
"$ZIG" c++ -target x86_64-linux-musl $FLAGS -DIS_64BIT -DUSE_POPCNT -mpopcnt *.cpp syzygy/*.cpp -o "$OUT/stockfish-x86_64" -lpthread
ls -la "$OUT"
