#!/bin/bash
set -euo pipefail

MIN_API="${1:-24}"
VERSION="${2:-2.0.0}"

NDK="${ANDROID_NDK_HOME:-}"
if [ -z "$NDK" ] && [ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/ndk" ]; then
    NDK=$(find "$ANDROID_HOME/ndk" -maxdepth 1 -mindepth 1 -type d | sort -V | tail -n 1)
fi
if [ -z "$NDK" ] || [ ! -d "$NDK" ]; then
    echo "Android NDK not found. Please set ANDROID_NDK_HOME or ANDROID_HOME." >&2
    exit 1
fi

TOOLCHAIN=$(find "$NDK/toolchains/llvm/prebuilt" -maxdepth 2 -type d -name bin | head -n 1)
if [ -z "$TOOLCHAIN" ] || [ ! -d "$TOOLCHAIN" ]; then
    echo "LLVM toolchain bin directory not found under $NDK" >&2
    exit 1
fi

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
TARGET="$DIR/bin"
mkdir -p "$TARGET/armeabi-v7a" "$TARGET/arm64-v8a" "$TARGET/x86" "$TARGET/x86_64"

pushd "$DIR/kcptun" >/dev/null

build_abi() {
    local arch="$1" abi="$2" cc="$3" goarm="${4:-}"
    local out="$TARGET/$abi/libkcptun.so"
    echo "Cross-compiling kcptun for $abi (API $MIN_API, 16KB page aligned)..."
    env GO111MODULE=on CGO_ENABLED=1 GOOS=android GOARCH="$arch" GOARM="$goarm" \
        CC="$TOOLCHAIN/$cc" CGO_LDFLAGS="-Wl,-z,max-page-size=16384" \
        go build -mod=vendor -trimpath -ldflags="-s -w -X main.VERSION=$VERSION" -o "$out" ./client
    if [ -x "$TOOLCHAIN/llvm-strip" ]; then
        "$TOOLCHAIN/llvm-strip" "$out"
    fi
}

build_abi arm armeabi-v7a "armv7a-linux-androideabi${MIN_API}-clang" 7
build_abi arm64 arm64-v8a "aarch64-linux-android${MIN_API}-clang"
build_abi 386 x86 "i686-linux-android${MIN_API}-clang"
build_abi amd64 x86_64 "x86_64-linux-android${MIN_API}-clang"

popd >/dev/null
echo "Successfully built kcptun for all ABIs"
