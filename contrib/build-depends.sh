#!/usr/bin/env bash
# Build the libraries TrinityWallet still requires, from source.
#
# OpenSSL 1.0.2, Berkeley DB 4.8 and Boost 1.71 match the Bitcoin 0.8-era
# code (CBigNum inherits BIGNUM; the wallet database format is BDB 4.8).
# They are installed into $PREFIX (default: <repo>/depends/prefix).
#
# Linux:
#   bash contrib/build-depends.sh
#   make -j"$(nproc)"
#
# Windows (MSYS2, "MinGW64" shell, not the MSYS shell):
#   pacman -S --needed base-devel mingw-w64-x86_64-toolchain
#   PREFIX="$PWD/depends/prefix" bash contrib/build-depends.sh
#   make -C src -f makefile.mingw -j"$(nproc)" PREFIX="$PWD/depends/prefix"
#
# Already-installed pieces are skipped when a stamp file is present.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${PREFIX:-$ROOT/depends/prefix}"
SRC="${SRC:-${TMPDIR:-/tmp}/trinity-deps-src}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 2)}"

ZLIB_URL="https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz"
OPENSSL_URL="https://www.openssl.org/source/old/1.0.2/openssl-1.0.2u.tar.gz"
BDB_URL="https://download.oracle.com/berkeley-db/db-4.8.30.NC.tar.gz"
BOOST_URL="https://archives.boost.io/release/1.71.0/source/boost_1_71_0.tar.bz2"

# GCC 14 (and some Debian-hardened specs) turn old C into errors.
C_RELAX="-fPIC -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion -Wno-error=incompatible-pointer-types"

log() { printf '\n==> %s\n' "$*"; }

untar() {
    # Sandboxes often reject chown to the uid stored in the tarball.
    tar --no-same-owner --no-same-permissions -xf "$1" -C "$2"
}

fetch() {
    local url="$1" out="$2"
    if [ -f "$out" ]; then
        return 0
    fi
    log "download $url"
    curl -fL --retry 5 --retry-delay 2 -o "$out.partial" "$url"
    mv "$out.partial" "$out"
}

openssl_prefix() {
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -m "$1"
    else
        printf '%s\n' "$1"
    fi
}

build_zlib() {
    [ -f "$PREFIX/lib/libz.a" ] && [ -f "$PREFIX/.stamp-zlib" ] && return 0
    fetch "$ZLIB_URL" "$SRC/zlib-1.3.1.tar.gz"
    rm -rf "$SRC/zlib-1.3.1"
    untar "$SRC/zlib-1.3.1.tar.gz" "$SRC"
    (
        cd "$SRC/zlib-1.3.1"
        # Static only, so the daemon does not need a private libz.so.
        ./configure --prefix="$PREFIX" --static
        make -j"$JOBS"
        make install
    )
    touch "$PREFIX/.stamp-zlib"
}

build_openssl() {
    [ -f "$PREFIX/lib/libssl.a" ] && [ -f "$PREFIX/include/openssl/ssl.h" ] && [ -f "$PREFIX/.stamp-openssl" ] && return 0
    fetch "$OPENSSL_URL" "$SRC/openssl-1.0.2u.tar.gz"
    rm -rf "$SRC/openssl-1.0.2u"
    untar "$SRC/openssl-1.0.2u.tar.gz" "$SRC"
    local ospfx target
    ospfx="$(openssl_prefix "$PREFIX")"
    (
        cd "$SRC/openssl-1.0.2u"
        case "${MSYSTEM:-}" in
            MINGW64) target=mingw64 ;;
            MINGW32) target=mingw ;;
            *) target="" ;;
        esac
        if [ -n "$target" ]; then
            perl ./Configure "$target" --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 -fPIC
        else
            ./config --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 -fPIC
        fi
        # 1.0.2's Makefile does not like a parallel build.
        make CC="gcc $C_RELAX"
        make install_sw
    )
    touch "$PREFIX/.stamp-openssl"
}

build_bdb() {
    [ -f "$PREFIX/lib/libdb_cxx.a" ] && [ -f "$PREFIX/include/db_cxx.h" ] && [ -f "$PREFIX/.stamp-bdb" ] && return 0
    fetch "$BDB_URL" "$SRC/db-4.8.30.NC.tar.gz"
    rm -rf "$SRC/db-4.8.30.NC"
    untar "$SRC/db-4.8.30.NC.tar.gz" "$SRC"
    (
        cd "$SRC/db-4.8.30.NC"
        patch -p1 < "$ROOT/contrib/patches/bdb-cxx11.diff"
        mkdir -p build_unix
        cd build_unix
        ../dist/configure \
            --prefix="$PREFIX" \
            --enable-cxx \
            --disable-shared \
            --disable-replication \
            --with-pic \
            CC="gcc" \
            CXX="g++" \
            CFLAGS="$C_RELAX" \
            CXXFLAGS="-fPIC -std=c++11 $C_RELAX"
        make -j"$JOBS"
        make install
    )
    touch "$PREFIX/.stamp-bdb"
}

build_boost() {
    [ -f "$PREFIX/lib/libboost_system.a" ] && [ -f "$PREFIX/include/boost/version.hpp" ] && [ -f "$PREFIX/.stamp-boost" ] && return 0
    fetch "$BOOST_URL" "$SRC/boost_1_71_0.tar.bz2"
    if [ ! -d "$SRC/boost_1_71_0" ]; then
        untar "$SRC/boost_1_71_0.tar.bz2" "$SRC"
    fi
    local pybin="$SRC/pybin"
    mkdir -p "$pybin"
    if [ ! -x "$pybin/python" ]; then
        ln -sf "$(command -v python3)" "$pybin/python"
    fi
    (
        cd "$SRC/boost_1_71_0"
        export PATH="$pybin:$PATH"
        if [ ! -x ./b2 ]; then
            ./bootstrap.sh --prefix="$PREFIX" --with-libraries=chrono,filesystem,program_options,system,thread
        fi
        if ! grep -q 'stack_min = static_cast' boost/thread/pthread/thread_data.hpp; then
            patch -p1 < "$ROOT/contrib/patches/boost-pthread-stack-min.diff"
        fi
        # --layout=system -> libboost_system.a (what makefile.unix looks up).
        ./b2 -j"$JOBS" \
            --prefix="$PREFIX" \
            link=static \
            threading=multi \
            runtime-link=shared \
            variant=release \
            --layout=system \
            cxxflags="-std=c++11 -fPIC" \
            cflags="-fPIC" \
            install
    )
    touch "$PREFIX/.stamp-boost"
}

mkdir -p "$PREFIX" "$SRC"
log "prefix $PREFIX"
log "sources $SRC"
build_zlib
build_openssl
build_bdb
build_boost
log "dependencies installed in $PREFIX"
