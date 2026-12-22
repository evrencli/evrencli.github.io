#!/bin/sh
# EVREN CLI kurucu (macOS Apple Silicon/Intel, Linux x86_64/ARM64; Windows: install.ps1).
#
#   curl -fsSL https://evrencli.github.io/install.sh | sh
#   curl -fsSL https://evrencli.github.io/install.sh | sh -s -- --prefix /opt/evren
#
# Yaptığı: son sürümün bu sisteme uygun arşivini GitHub Releases'ten indirir,
# SHA256SUMS.txt ile doğrular, açar ve paketteki install.sh'yi çalıştırır.
# Ek argümanlar paketteki install.sh'ye aynen geçer (--prefix, --no-modify-path…).
# EVREN CLI bağımsız bir topluluk projesidir; SSYZ veya EVREN tarafından
# yayımlanmış resmî bir istemci değildir.
set -eu

REPO="evrencli/evrencli"
BASE="${EVREN_RELEASE_BASE:-https://github.com/$REPO/releases/latest/download}"

say() { printf '%s\n' "$*"; }
die() { printf 'evren kurucu: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

os=$(uname -s)
arch=$(uname -m)
case "$os" in
  Darwin)
    case "$arch" in
      arm64 | aarch64) target="aarch64-apple-darwin" ;;
      x86_64)
        # Rosetta altındaki kabukta uname x86_64 der; asıl işlemciye bakılır.
        if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then
          target="aarch64-apple-darwin"
        else
          target="x86_64-apple-darwin"
        fi
        ;;
      *) die "desteklenmeyen işlemci: $arch" ;;
    esac
    ;;
  Linux)
    case "$arch" in
      x86_64 | amd64) target="x86_64-unknown-linux-gnu" ;;
      aarch64 | arm64) target="aarch64-unknown-linux-gnu" ;;
      *) die "desteklenmeyen işlemci: $arch (x86_64 ve ARM64 destekleniyor)" ;;
    esac
    ;;
  *) die "desteklenmeyen sistem: $os (macOS ve Linux; Windows için PowerShell: irm https://evrencli.github.io/install.ps1 | iex)" ;;
esac

if have curl; then
  fetch() { curl -fsSL --retry 2 -o "$2" "$1"; }
elif have wget; then
  fetch() { wget -q -O "$2" "$1"; }
else
  die "curl ya da wget gerekli"
fi
have tar || die "tar gerekli"
if have sha256sum; then
  sha() { sha256sum "$1" | cut -d' ' -f1; }
elif have shasum; then
  sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
else
  die "sha256sum ya da shasum gerekli (doğrulama atlanmaz)"
fi

# Linux: ses kütüphanesi (ALSA) yoksa program açılmaz; kurmadan önce söyle.
if [ "$os" = Linux ]; then
  if ! { have ldconfig && ldconfig -p 2>/dev/null | grep -q 'libasound\.so\.2'; } &&
    ! ls /usr/lib*/libasound.so.2 /usr/lib/*-linux-gnu/libasound.so.2 /lib/*-linux-gnu/libasound.so.2 >/dev/null 2>&1; then
    say "evren kurucu: ses kütüphanesi (libasound.so.2) bulunamadı. Önce kurun:"
    say "  Debian/Ubuntu:   sudo apt install libasound2   (Ubuntu 24.04+: libasound2t64)"
    say "  Fedora/RHEL:     sudo dnf install alsa-lib"
    say "  Arch:            sudo pacman -S alsa-lib"
    die "ses kütüphanesi eksik"
  fi
fi

tmp=$(mktemp -d 2>/dev/null || mktemp -d -t evren)
cleanup() { rm -rf "$tmp"; }
trap cleanup EXIT INT TERM

say "evren kurucu: sürüm bilgisi alınıyor ($target)…"
fetch "$BASE/SHA256SUMS.txt" "$tmp/SHA256SUMS.txt" || die "SHA256SUMS.txt indirilemedi ($BASE)"
line=$(grep -E "[[:space:]]\*?evren-[^[:space:]]+-$target\.tar\.gz$" "$tmp/SHA256SUMS.txt" | head -n 1) ||
  die "bu sistem için arşiv sürümde yok ($target)"
want=$(printf '%s' "$line" | awk '{print $1}')
file=$(printf '%s' "$line" | awk '{print $2}' | sed 's/^\*//')
[ -n "$want" ] && [ -n "$file" ] || die "SHA256SUMS.txt okunamadı"

say "evren kurucu: $file indiriliyor…"
fetch "$BASE/$file" "$tmp/$file" || die "$file indirilemedi"
got=$(sha "$tmp/$file")
[ "$got" = "$want" ] || die "SHA256 tutmadı: dosya bozuk ya da değiştirilmiş; kurulum durduruldu"
say "evren kurucu: SHA256 doğrulandı."

tar -xzf "$tmp/$file" -C "$tmp" || die "arşiv açılamadı"
dir="$tmp/${file%.tar.gz}"
[ -f "$dir/install.sh" ] || die "pakette install.sh yok"
sh "$dir/install.sh" "$@"
