# TrinityWallet
# The checked-in qmake Makefile used to hardcode another machine's paths.
# This one builds the daemon. The Qt GUI is a separate qmake step (see README).

PREFIX ?= $(CURDIR)/depends/prefix
UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
  JOBS ?= $(shell sysctl -n hw.ncpu 2>/dev/null || echo 2)
  DAEMON_MAKEFILE := makefile.osx
else
  JOBS ?= $(shell nproc 2>/dev/null || echo 2)
  DAEMON_MAKEFILE := makefile.unix
endif

# Optional extra flags: make CXXFLAGS=-g LDFLAGS=-g
CXXFLAGS ?=
LDFLAGS ?=

.PHONY: all depends trinityd test check clean

all: trinityd

depends:
	PREFIX="$(PREFIX)" bash contrib/build-depends.sh

trinityd: depends
	$(MAKE) -C src -f $(DAEMON_MAKEFILE) -j$(JOBS) trinityd \
	  USE_UPNP=- \
	  PREFIX="$(PREFIX)" \
	  BOOST_INCLUDE_PATH="$(PREFIX)/include" \
	  BOOST_LIB_PATH="$(PREFIX)/lib" \
	  BDB_INCLUDE_PATH="$(PREFIX)/include" \
	  BDB_LIB_PATH="$(PREFIX)/lib" \
	  OPENSSL_INCLUDE_PATH="$(PREFIX)/include" \
	  OPENSSL_LIB_PATH="$(PREFIX)/lib" \
	  CXXFLAGS="$(CXXFLAGS)" \
	  LDFLAGS="-L$(PREFIX)/lib $(LDFLAGS)"

test check: depends
	$(MAKE) -C src -f $(DAEMON_MAKEFILE) -j$(JOBS) test_trinity \
	  USE_UPNP=- \
	  PREFIX="$(PREFIX)" \
	  BOOST_INCLUDE_PATH="$(PREFIX)/include" \
	  BOOST_LIB_PATH="$(PREFIX)/lib" \
	  BDB_INCLUDE_PATH="$(PREFIX)/include" \
	  BDB_LIB_PATH="$(PREFIX)/lib" \
	  OPENSSL_INCLUDE_PATH="$(PREFIX)/include" \
	  OPENSSL_LIB_PATH="$(PREFIX)/lib" \
	  CXXFLAGS="$(CXXFLAGS)" \
	  LDFLAGS="-L$(PREFIX)/lib $(LDFLAGS)"
	cd src && ./test_trinity

clean:
	$(MAKE) -C src -f makefile.unix clean
	$(MAKE) -C src -f makefile.osx clean
