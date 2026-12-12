param (
    [string]$MinApi = "24",
    [string]$Version = "2.0.0",
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$NDK = $env:ANDROID_NDK_HOME
if (-not $NDK) {
    $ndkRoot = Join-Path $env:ANDROID_HOME "ndk"
    if (Test-Path $ndkRoot) {
        $NDK_VERSIONS = Get-ChildItem -Path $ndkRoot -Directory | Sort-Object Name -Descending
        if ($NDK_VERSIONS) {
            $NDK = $NDK_VERSIONS[0].FullName
        }
    }
}

if (-not $NDK -or -not (Test-Path $NDK)) {
    Write-Error "Android NDK not found. Please set ANDROID_NDK_HOME or install NDK under ANDROID_HOME\ndk."
    exit 1
}

Write-Host "Using NDK: $NDK"

$TOOLCHAIN_BIN_FULL = "$NDK\toolchains\llvm\prebuilt\windows-x86_64\bin"
if (-not (Test-Path $TOOLCHAIN_BIN_FULL)) {
    $TOOLCHAIN_ROOT = Get-ChildItem -Path "$NDK\toolchains\llvm\prebuilt" -Directory | Select-Object -First 1
    if ($TOOLCHAIN_ROOT) {
        $TOOLCHAIN_BIN_FULL = Join-Path $TOOLCHAIN_ROOT.FullName "bin"
    }
}

if (-not (Test-Path $TOOLCHAIN_BIN_FULL)) {
    Write-Error "Toolchain bin directory not found at $TOOLCHAIN_BIN_FULL"
    exit 1
}

$fso = New-Object -ComObject Scripting.FileSystemObject
$TOOLCHAIN_BIN = $fso.GetFolder($TOOLCHAIN_BIN_FULL).ShortPath
if (-not $TOOLCHAIN_BIN) {
    $TOOLCHAIN_BIN = $TOOLCHAIN_BIN_FULL
}

$DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
$TARGET = Join-Path $DIR "bin"
$KCPTUN_ROOT = Join-Path $DIR "kcptun"

$ABIS = @(
    @{ Arch = "arm"; Abi = "armeabi-v7a"; CC = "armv7a-linux-androideabi$MinApi-clang.cmd"; GoArm = "7" },
    @{ Arch = "arm64"; Abi = "arm64-v8a"; CC = "aarch64-linux-android$MinApi-clang.cmd" },
    @{ Arch = "386"; Abi = "x86"; CC = "i686-linux-android$MinApi-clang.cmd" },
    @{ Arch = "amd64"; Abi = "x86_64"; CC = "x86_64-linux-android$MinApi-clang.cmd" }
)

foreach ($ABI in $ABIS) {
    New-Item -ItemType Directory -Force -Path (Join-Path $TARGET $ABI.Abi) | Out-Null
}

$latestSrcTime = Get-ChildItem -Path $KCPTUN_ROOT -Recurse -File -Include *.go,go.mod,go.sum |
    Where-Object { $_.FullName -notlike "*\vendor\*" } |
    Sort-Object LastWriteTimeUtc -Descending |
    Select-Object -First 1 -ExpandProperty LastWriteTimeUtc

Push-Location $KCPTUN_ROOT
try {
    foreach ($ABI in $ABIS) {
        $ABI_NAME = $ABI.Abi
        $SO_PATH = Join-Path $TARGET "$ABI_NAME\libkcptun.so"

        $needsBuild = $Force -or -not (Test-Path $SO_PATH)
        if (-not $needsBuild -and $latestSrcTime) {
            $soTime = (Get-Item $SO_PATH).LastWriteTimeUtc
            if ($latestSrcTime -gt $soTime) {
                $needsBuild = $true
            }
        }

        if ($needsBuild) {
            Write-Host "Cross-compiling kcptun for $ABI_NAME (API $MinApi, 16KB page aligned)..."

            $env:GO111MODULE = "on"
            $env:CGO_ENABLED = "1"
            $env:GOOS = "android"
            $env:GOARCH = $ABI.Arch
            if ($ABI.GoArm) { $env:GOARM = $ABI.GoArm } else { Remove-Item Env:GOARM -ErrorAction SilentlyContinue }
            $env:CC = Join-Path $TOOLCHAIN_BIN $ABI.CC
            $env:CGO_LDFLAGS = "-Wl,-z,max-page-size=16384"

            $tmpBin = Join-Path $env:TEMP "libkcptun-$ABI_NAME.so"
            Remove-Item $tmpBin -ErrorAction SilentlyContinue

            go build -mod=vendor -trimpath -ldflags="-s -w -X main.VERSION=$Version" -o $tmpBin ./client
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path $tmpBin)) {
                Write-Error "Failed to build kcptun for $ABI_NAME"
                exit 1
            }

            $STRIP = Join-Path $TOOLCHAIN_BIN "llvm-strip.exe"
            if (Test-Path $STRIP) {
                & $STRIP $tmpBin
            }
            Move-Item -Path $tmpBin -Destination $SO_PATH -Force
        }
    }
} finally {
    Pop-Location
}

Write-Host "Successfully built kcptun for all ABIs"
