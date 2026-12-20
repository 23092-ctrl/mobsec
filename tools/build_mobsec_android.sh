#!/usr/bin/env bash
# Builds MOBSEC's native library (coach + search, core/mobsec-ffi) for Android into the Flutter
# app's jniLibs: arm64-v8a (phones) and x86_64 (emulator). Needs rustup's Android targets and
# the Android NDK (ANDROID_NDK_HOME, default ~/Android/ndk/<latest>).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NDK="${ANDROID_NDK_HOME:-$(ls -d "$HOME"/Android/ndk/* | sort -V | tail -1)}"
BIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
API=24
export PATH="$HOME/.cargo/bin:$PATH"
# Keep machine paths (home directory, toolchain location) out of the shipped library.
export RUSTFLAGS="${RUSTFLAGS:-} --remap-path-prefix=$HOME=~"
cd "$ROOT/core"
for pair in "aarch64-linux-android:arm64-v8a" "x86_64-linux-android:x86_64"; do
  target="${pair%%:*}"; abi="${pair##*:}"
  upper="$(echo "$target" | tr 'a-z-' 'A-Z_')"
  export "CARGO_TARGET_${upper}_LINKER=$BIN/${target}${API}-clang"
  cargo build --release -p mobsec-ffi --target "$target"
  mkdir -p "$ROOT/app/android/app/src/main/jniLibs/$abi"
  cp "target/$target/release/libmobsec_core.so" "$ROOT/app/android/app/src/main/jniLibs/$abi/"
  ls -l "$ROOT/app/android/app/src/main/jniLibs/$abi/libmobsec_core.so"
done
