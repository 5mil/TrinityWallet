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
# macOS (clang, Xcode command-line tools):
#   bash contrib/build-depends.sh
#   make -j"$(sysctl -n hw.ncpu)"
#
# Windows (MSYS2 UCRT64 shell; MINGW64 no longer ships Qt 5):
#   pacman -S --needed base-devel mingw-w64-ucrt-x86_64-toolchain
#   PREFIX="$PWD/depends/prefix" bash contrib/build-depends.sh
#   make -C src -f makefile.mingw -j"$(nproc)" PREFIX="$PWD/depends/prefix"
#
# Already-installed pieces are skipped when a stamp file is present.
# Downloaded tarballs are checked against the SHA-256 sums below.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${PREFIX:-$ROOT/depends/prefix}"
SRC="${SRC:-${TMPDIR:-/tmp}/trinity-deps-src}"

njobs() {
    if [ -n "${JOBS:-}" ]; then
        printf '%s\n' "$JOBS"
    elif command -v nproc >/dev/null 2>&1; then
        nproc
    elif command -v sysctl >/dev/null 2>&1; then
        sysctl -n hw.ncpu
    else
        echo 2
    fi
}
JOBS="$(njobs)"

UNAME_S="$(uname -s)"
UNAME_M="$(uname -m)"

if [ "$UNAME_S" = "Darwin" ]; then
    CC="${CC:-clang}"
    CXX="${CXX:-clang++}"
else
    CC="${CC:-gcc}"
    CXX="${CXX:-g++}"
fi

ZLIB_URL="https://github.com/madler/zlib/releases/download/v1.3.1/zlib-1.3.1.tar.gz"
ZLIB_SHA256="9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23"
OPENSSL_URL="https://www.openssl.org/source/old/1.0.2/openssl-1.0.2u.tar.gz"
OPENSSL_MIRROR="https://github.com/openssl/openssl/releases/download/OpenSSL_1_0_2u/openssl-1.0.2u.tar.gz"
OPENSSL_SHA256="ecd0c6ffb493dd06707d38b14bb4d8c2288bb7033735606569d8f90f89669d16"
BDB_URL="https://download.oracle.com/berkeley-db/db-4.8.30.NC.tar.gz"
BDB_SHA256="12edc0df75bf9abd7f82f821795bcee50f42cb2e5f76a6a281b85732798364ef"
BOOST_URL="https://archives.boost.io/release/1.71.0/source/boost_1_71_0.tar.bz2"
BOOST_SHA256="d73a8da01e8bf8c7eda40b4c84915071a8c8a0df4a6734537ddde4a8580524ee"

# GCC 14 (and some Debian-hardened specs) turn old C into errors.
C_RELAX="-fPIC -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion -Wno-error=incompatible-pointer-types"

log() { printf '\n==> %s\n' "$*"; }

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        echo "need sha256sum or shasum to verify downloads" >&2
        exit 1
    fi
}

verify_sha256() {
    local file="$1" expected="$2"
    local actual
    actual="$(sha256_of "$file")"
    if [ "$actual" != "$expected" ]; then
        echo "SHA-256 mismatch for $file" >&2
        echo "  expected $expected" >&2
        echo "  actual   $actual" >&2
        return 1
    fi
}

untar() {
    # Sandboxes often reject chown to the uid stored in the tarball.
    # GNU tar accepts --no-same-owner; bsdtar on macOS does too.
    tar --no-same-owner --no-same-permissions -xf "$1" -C "$2"
}

download_one() {
    local url="$1" out="$2"
    log "download $url"
    curl -fL --retry 5 --retry-delay 2 -o "$out.partial" "$url"
    mv "$out.partial" "$out"
}

fetch() {
    local url="$1" out="$2" sha="$3" mirror="${4:-}"
    if [ -f "$out" ]; then
        if verify_sha256 "$out" "$sha"; then
            return 0
        fi
        rm -f "$out"
    fi
    if ! download_one "$url" "$out"; then
        if [ -n "$mirror" ]; then
            log "primary download failed, trying mirror"
            download_one "$mirror" "$out"
        else
            return 1
        fi
    fi
    if ! verify_sha256 "$out" "$sha"; then
        rm -f "$out"
        exit 1
    fi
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
    fetch "$ZLIB_URL" "$SRC/zlib-1.3.1.tar.gz" "$ZLIB_SHA256"
    rm -rf "$SRC/zlib-1.3.1"
    untar "$SRC/zlib-1.3.1.tar.gz" "$SRC"
    (
        cd "$SRC/zlib-1.3.1"
        # Static only, so the daemon does not need a private libz.so.
        CC="$CC" ./configure --prefix="$PREFIX" --static
        make -j"$JOBS"
        make install
    )
    touch "$PREFIX/.stamp-zlib"
}

build_openssl() {
    [ -f "$PREFIX/lib/libssl.a" ] && [ -f "$PREFIX/include/openssl/ssl.h" ] && [ -f "$PREFIX/.stamp-openssl" ] && return 0
    fetch "$OPENSSL_URL" "$SRC/openssl-1.0.2u.tar.gz" "$OPENSSL_SHA256" "$OPENSSL_MIRROR"
    rm -rf "$SRC/openssl-1.0.2u"
    untar "$SRC/openssl-1.0.2u.tar.gz" "$SRC"
    local ospfx target
    ospfx="$(openssl_prefix "$PREFIX")"
    (
        cd "$SRC/openssl-1.0.2u"
        case "${MSYSTEM:-}" in
            MINGW64|UCRT64|CLANG64) target=mingw64 ;;
            MINGW32) target=mingw ;;
            *) target="" ;;
        esac
        if [ -n "$target" ]; then
            perl ./Configure "$target" --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 -fPIC
        elif [ "$UNAME_S" = "Darwin" ]; then
            if ! grep -q 'darwin64-arm64-cc' Configure; then
                # Insert Apple Silicon targets next to the existing darwin64 lines.
                # A context diff is brittle here because Configure escapes $(SHLIB_*).
                perl -i -pe 'if (/^"darwin64-x86_64-cc"/ && !$done++) { $_ .= qq{"darwin64-arm64-cc","cc:-arch arm64 -O3 -DL_ENDIAN -Wall::-D_REENTRANT:MACOSX:-Wl,-search_paths_first%:SIXTY_FOUR_BIT_LONG RC4_CHUNK DES_INT DES_UNROLL:\${no_asm}:dlfcn:darwin-shared:-fPIC -fno-common:-arch arm64 -dynamiclib:.\\\$(SHLIB_MAJOR).\\\$(SHLIB_MINOR).dylib",\n} }' Configure
                perl -i -pe 'if (/^"debug-darwin64-x86_64-cc"/ && !$done++) { $_ .= qq{"debug-darwin64-arm64-cc","cc:-arch arm64 -ggdb -g2 -O0 -DL_ENDIAN -Wall::-D_REENTRANT:MACOSX:-Wl,-search_paths_first%:SIXTY_FOUR_BIT_LONG RC4_CHUNK DES_INT DES_UNROLL:\${no_asm}:dlfcn:darwin-shared:-fPIC -fno-common:-arch arm64 -dynamiclib:.\\\$(SHLIB_MAJOR).\\\$(SHLIB_MINOR).dylib",\n} }' Configure
            fi
            if [ "$UNAME_M" = "arm64" ]; then
                perl ./Configure darwin64-arm64-cc --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 no-asm -fPIC
            else
                perl ./Configure darwin64-x86_64-cc --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 -fPIC
            fi
        else
            ./config --prefix="$ospfx" --openssldir="$ospfx/ssl" no-shared no-zlib no-ssl2 no-ssl3 -fPIC
        fi
        # 1.0.2's Makefile does not like a parallel build.
        make CC="$CC $C_RELAX"
        make install_sw
    )
    touch "$PREFIX/.stamp-openssl"
}

build_bdb() {
    [ -f "$PREFIX/lib/libdb_cxx.a" ] && [ -f "$PREFIX/include/db_cxx.h" ] && [ -f "$PREFIX/.stamp-bdb" ] && return 0
    fetch "$BDB_URL" "$SRC/db-4.8.30.NC.tar.gz" "$BDB_SHA256"
    rm -rf "$SRC/db-4.8.30.NC"
    untar "$SRC/db-4.8.30.NC.tar.gz" "$SRC"
    (
        cd "$SRC/db-4.8.30.NC"
        patch -p1 < "$ROOT/contrib/patches/bdb-cxx11.diff"
        bdb_cflags="$C_RELAX"
        bdb_cxxflags="-fPIC -std=c++11 $C_RELAX"
        if [ -n "${MSYSTEM:-}" ]; then
            patch -p1 < "$ROOT/contrib/patches/bdb-mingw.diff"
            # MinGW has no sys/uio.h; keep a stub on the include path if
            # configure still emits the Unix include.
            mkdir -p "$SRC/win-compat/sys"
            if [ ! -f "$SRC/win-compat/sys/uio.h" ]; then
                cat > "$SRC/win-compat/sys/uio.h" <<'EOF'
#ifndef TRINITY_SYS_UIO_H
#define TRINITY_SYS_UIO_H
#include <stddef.h>
struct iovec {
    void *iov_base;
    size_t iov_len;
};
#endif
EOF
            fi
            bdb_cflags="$bdb_cflags -I$SRC/win-compat"
            bdb_cxxflags="$bdb_cxxflags -I$SRC/win-compat"
        fi
        mkdir -p build_unix
        cd build_unix
        bdb_configure=(
            --prefix="$PREFIX"
            --enable-cxx
            --disable-shared
            --disable-replication
            --with-pic
        )
        if [ -n "${MSYSTEM:-}" ]; then
            bdb_configure+=(--enable-mingw)
        fi
        ../dist/configure \
            "${bdb_configure[@]}" \
            CC="$CC" \
            CXX="$CXX" \
            CFLAGS="$bdb_cflags" \
            CXXFLAGS="$bdb_cxxflags"
        make -j"$JOBS"
        make install
    )
    touch "$PREFIX/.stamp-bdb"
}

boost_toolset_args() {
    BOOST_B2_ARGS=()
    if [ "$UNAME_S" = "Darwin" ]; then
        BOOST_B2_ARGS+=(toolset=clang)
        if [ "$UNAME_M" = "arm64" ]; then
            # Boost 1.71's darwin.jam emits "-arch arm" for architecture=arm.
            # Force Apple Silicon with explicit -arch arm64 and skip that guess.
            BOOST_B2_ARGS+=(
                architecture=arm
                address-model=64
                abi=aapcs
                cxxflags="-std=c++11 -fPIC -arch arm64"
                cflags="-fPIC -arch arm64"
                linkflags="-arch arm64"
            )
            return 0
        fi
        BOOST_B2_ARGS+=(
            cxxflags="-std=c++11 -fPIC -arch x86_64"
            cflags="-fPIC -arch x86_64"
            linkflags="-arch x86_64"
        )
        return 0
    fi
    if [ -n "${MSYSTEM:-}" ]; then
        # Keep install properties consistent; mixed 32/64 models clash on Windows.
        BOOST_B2_ARGS+=(toolset=gcc target-os=windows address-model=64 architecture=x86)
    fi
    BOOST_B2_ARGS+=(cxxflags="-std=c++11 -fPIC" cflags="-fPIC")
}

build_boost() {
    [ -f "$PREFIX/lib/libboost_system.a" ] && [ -f "$PREFIX/lib/libboost_unit_test_framework.a" ] && [ -f "$PREFIX/include/boost/version.hpp" ] && [ -f "$PREFIX/.stamp-boost" ] && return 0
    fetch "$BOOST_URL" "$SRC/boost_1_71_0.tar.bz2" "$BOOST_SHA256"
    if [ ! -d "$SRC/boost_1_71_0" ]; then
        untar "$SRC/boost_1_71_0.tar.bz2" "$SRC"
    fi
    local pybin="$SRC/pybin"
    mkdir -p "$pybin"
    if [ ! -x "$pybin/python" ]; then
        if command -v python3 >/dev/null 2>&1; then
            ln -sf "$(command -v python3)" "$pybin/python"
        elif command -v python >/dev/null 2>&1; then
            ln -sf "$(command -v python)" "$pybin/python"
        fi
    fi
    (
        cd "$SRC/boost_1_71_0"
        export PATH="$pybin:$PATH"
        if [ ! -x ./b2 ]; then
            ./bootstrap.sh --prefix="$PREFIX" --with-libraries=chrono,filesystem,program_options,system,thread,test
        fi
        if ! grep -q 'stack_min = static_cast' boost/thread/pthread/thread_data.hpp; then
            patch -p1 < "$ROOT/contrib/patches/boost-pthread-stack-min.diff"
        fi
        # Clang 16+ rejects Boost 1.71 mpl::integral_c on enum types.
        if ! grep -q '__cplusplus >= 201103L' boost/mpl/aux_/integral_wrapper.hpp; then
            patch -p1 < "$ROOT/contrib/patches/boost-mpl-clang-enum.diff"
        fi
        if grep -q 'mpl::integral_c<int_float_mixture_enum' boost/numeric/conversion/detail/int_float_mixture.hpp; then
            patch -p1 < "$ROOT/contrib/patches/boost-numeric-conversion-clang.diff"
        fi
        # Boost 1.71 predates Apple Silicon: darwin.jam emits -arch arm.
        if [ "$UNAME_S" = "Darwin" ] && [ "$UNAME_M" = "arm64" ]; then
            if grep -q 'options = -arch arm ;' tools/build/src/tools/darwin.jam 2>/dev/null; then
                sed -i.bak 's/options = -arch arm ;/options = -arch arm64 ;/' tools/build/src/tools/darwin.jam
            elif grep -q 'options = -arch arm ;' tools/build/v2/tools/darwin.jam 2>/dev/null; then
                sed -i.bak 's/options = -arch arm ;/options = -arch arm64 ;/' tools/build/v2/tools/darwin.jam
            fi
        fi
        boost_toolset_args
        # --layout=system -> libboost_system.a (what makefile.unix looks up).
        ./b2 -j"$JOBS" \
            --prefix="$PREFIX" \
            link=static \
            threading=multi \
            runtime-link=shared \
            variant=release \
            --layout=system \
            "${BOOST_B2_ARGS[@]}" \
            install
    )
    touch "$PREFIX/.stamp-boost"
}

mkdir -p "$PREFIX" "$SRC"
log "prefix $PREFIX"
log "sources $SRC"
log "compiler $CC / $CXX  jobs $JOBS"
build_zlib
build_openssl
build_bdb
build_boost
log "dependencies installed in $PREFIX"
