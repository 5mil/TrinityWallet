# TrinityWallet

Native wallet and daemon for the [Trinity](https://github.com/5mil/Trinity) network.
This tree is the original Trinity node (Bitcoin 0.8 era, MIT) brought up to date so
it builds with current GCC on Linux and with MSYS2 MinGW-w64 on Windows.

Consensus is unchanged: protocol version 70001, port 62621, address version byte
30 (addresses start with `D`), message magic `64 72 e8 a6`, and the same three
proof-of-work algorithms (SHA256d, scrypt, Groestl) and random subsidy rule.

`TrinityWallet` / `trinity-qt` speak the Trinity protocol. They are not a new coin.

## Wallet update

This tree includes the non-consensus wallet update from
[5mil/Trinity](https://github.com/5mil/Trinity) branch `copilot/upgrade-nonconsensus-logic`
(December 2025). Block and transaction rules are the same.

- Categorized logging: `trinityd -debug=net` or `-debug=net,mempool`. `LogPrintf` always logs.
- `estimatefee <blocks>` and `estimatepriority <blocks>` on RPC. Fee rates come from recently connected blocks, with a default fallback when history is short. Time estimates use the 1-minute target spacing.
- Send can set a confirmation target or a custom fee rate (sat/KB).
- Qt menu **Settings → Solo Mining Adventure**: hardware profile, runtime algorithm switching, block odds, and a wallet-backed blocks-found / maturity counter.
- `GetStrongRandBytes` uses the OS/OpenSSL CSPRNG and fails if entropy is unavailable. Existing `wallet.dat` files are copied into `backups/` before a newer client version loads them.

`NON_CONSENSUS_UPGRADES.md` is the original write-up of those changes.

## What you get

| Binary | Role |
| --- | --- |
| `src/trinityd` | Full node and wallet. JSON-RPC on port 6420, bound to localhost unless you change it. |
| `trinity-qt` | Qt5 desktop wallet. Same node, with a GUI. Needs Qt 5 on the machine you compile on. |

The user-agent is `TrinityWallet` 1.1.0. The protocol version is still 70001.

## Dependencies

The code still needs the libraries it was written against:

- **OpenSSL 1.0.2** — `CBigNum` publicly inherits OpenSSL's `BIGNUM`, which stopped being a usable base class in OpenSSL 1.1. 1.0.2 is end-of-life. Do not expose the RPC port. The daemon's default is localhost only.
- **Berkeley DB 4.8** — wallet file format. A later BDB will not open these wallets.
- **Boost 1.71** — filesystem, program_options, system, thread, chrono.
- **zlib**

`contrib/build-depends.sh` downloads those, applies the C++11 patch to Berkeley DB, and installs them into `depends/prefix` (gitignored). You do not need root, and you do not need distro `-dev` packages.

## Linux

```bash
sudo apt-get install build-essential curl perl python3   # compiler and the script's tools only
bash contrib/build-depends.sh
make -j"$(nproc)"
./src/trinityd -version
```

`PREFIX` and `SRC` override the install prefix and the tarball cache. Example: `PREFIX=/opt/trinity make`.

### Qt wallet

```bash
sudo apt-get install qtbase5-dev qtbase5-dev-tools qttools5-dev-tools
qmake -o Makefile.qt USE_UPNP=- \
  BOOST_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BOOST_LIB_PATH="$PWD/depends/prefix/lib" \
  BDB_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BDB_LIB_PATH="$PWD/depends/prefix/lib" \
  OPENSSL_INCLUDE_PATH="$PWD/depends/prefix/include" \
  OPENSSL_LIB_PATH="$PWD/depends/prefix/lib" \
  trinity-qt.pro
make -f Makefile.qt -j"$(nproc)"
./trinity-qt
```

QR codes in the receive dialog need `libqrencode` and `qmake USE_QRCODE=1` as well. UPnP needs miniupnpc and `USE_UPNP=0` or `USE_UPNP=1`. Both are optional.

## Windows (MSYS2)

The Windows build is the same sources, compiled in the **UCRT64** shell (the one whose prompt says `UCRT64`). Do not use the plain `MSYS` shell: that produces binaries linked to `msys-2.0.dll`. MSYS2 dropped Qt 5 from the older MinGW64 environment in 2026; UCRT64 still ships Qt 5.15.

```bash
pacman -S --needed base-devel mingw-w64-ucrt-x86_64-toolchain mingw-w64-ucrt-x86_64-qt5-base mingw-w64-ucrt-x86_64-qt5-tools
cd /c/path/to/TrinityWallet
PREFIX="$PWD/depends/prefix" bash contrib/build-depends.sh
make -C src -f makefile.mingw -j"$(nproc)" PREFIX="$PWD/depends/prefix"
```

Qt:

```bash
export PATH="$(pwd)/depends/prefix/lib:$PATH"
qmake -o Makefile.qt USE_UPNP=- \
  BOOST_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BOOST_LIB_PATH="$PWD/depends/prefix/lib" \
  BDB_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BDB_LIB_PATH="$PWD/depends/prefix/lib" \
  OPENSSL_INCLUDE_PATH="$PWD/depends/prefix/include" \
  OPENSSL_LIB_PATH="$PWD/depends/prefix/lib" \
  trinity-qt.pro
mingw32-make -f Makefile.qt -j"$(nproc)"
```

## macOS

Install the Xcode command-line tools (`xcode-select --install`) and Homebrew Qt 5.
The dependency script builds zlib, OpenSSL 1.0.2, Berkeley DB 4.8 and Boost 1.71
with clang into `depends/prefix`. Apple Silicon uses a `darwin64-arm64-cc`
OpenSSL target (no assembly) and forces Boost to emit arm64 objects.

```bash
bash contrib/build-depends.sh
make -j"$(sysctl -n hw.ncpu)"
./src/trinityd -version
```

Qt:

```bash
brew install qt@5
export PATH="$(brew --prefix qt@5)/bin:$PATH"
qmake -o Makefile.qt USE_UPNP=- \
  BOOST_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BOOST_LIB_PATH="$PWD/depends/prefix/lib" \
  BDB_INCLUDE_PATH="$PWD/depends/prefix/include" \
  BDB_LIB_PATH="$PWD/depends/prefix/lib" \
  OPENSSL_INCLUDE_PATH="$PWD/depends/prefix/include" \
  OPENSSL_LIB_PATH="$PWD/depends/prefix/lib" \
  trinity-qt.pro
make -f Makefile.qt -j"$(sysctl -n hw.ncpu)"
open Trinity-Qt.app
```

## Using the daemon

## Using the daemon

```bash
./src/trinityd -daemon
./src/trinityd getnewaddress
./src/trinityd getbalance
./src/trinityd stop
```

First start asks you to set `rpcuser` and `rpcpassword` in `trinity.conf` (Linux: `~/.trinity/trinity.conf`). Keep RPC on `127.0.0.1`. Port 6420 should not be reachable from the network.

```
rpcuser=trinity
rpcpassword=a-long-random-string
rpcallowip=127.0.0.1
server=1
```

## Checked

On Linux, `contrib/build-depends.sh` and `make` produce `src/trinityd`. A local start with listening and DNS seeding turned off reports protocol version 70001, genesis block `000003070f466e13150a395e05856c99c5f70f9934e1d1cc0aa6dd8024de7743`, and `getnewaddress` returns an address that starts with `D`.

GitHub Actions builds `trinityd` and `trinity-qt` on Linux, Windows (MSYS2 UCRT64) and macOS, and runs the Boost and Qt unit tests.

## Layout

- `src/makefile.unix` — Linux daemon
- `src/makefile.osx` — macOS daemon (clang, `depends/prefix`)
- `src/makefile.mingw` — Windows daemon (MinGW-w64)
- `trinity-qt.pro` — Qt 5 GUI
- `contrib/build-depends.sh` — zlib, OpenSSL 1.0.2u, Berkeley DB 4.8.30.NC, Boost 1.71 (SHA-256 verified)
- `contrib/patches/bdb-cxx11.diff` — renames BDB atomics that collide with C++11 / GCC builtins
- `contrib/patches/boost-pthread-stack-min.diff` — glibc 2.34+ `PTHREAD_STACK_MIN` is not a preprocessor constant
- `contrib/patches/bdb-mingw.diff` — MinGW pthread_t fixes for Berkeley DB 4.8
- OpenSSL 1.0.2u Apple Silicon Configure targets are inserted by `contrib/build-depends.sh`

## License

MIT. See [COPYING](COPYING). Original Trinity sources: <https://github.com/5mil/Trinity>.
