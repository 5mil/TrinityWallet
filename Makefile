# TrinityWallet
# The checked-in qmake Makefile used to hardcode another machine's paths.
# This one builds the daemon. The Qt GUI is a separate qmake step (see README).

PREFIX ?= $(CURDIR)/depends/prefix
JOBS ?= $(shell nproc 2>/dev/null || echo 2)

# Optional extra flags: make CXXFLAGS=-g LDFLAGS=-g
CXXFLAGS ?=
LDFLAGS ?=

.PHONY: all depends trinityd clean

all: trinityd

depends:
	PREFIX="$(PREFIX)" bash contrib/build-depends.sh

trinityd: depends
	$(MAKE) -C src -f makefile.unix -j$(JOBS) trinityd \
	  USE_UPNP=- \
	  BOOST_INCLUDE_PATH="$(PREFIX)/include" \
	  BOOST_LIB_PATH="$(PREFIX)/lib" \
	  BDB_INCLUDE_PATH="$(PREFIX)/include" \
	  BDB_LIB_PATH="$(PREFIX)/lib" \
	  OPENSSL_INCLUDE_PATH="$(PREFIX)/include" \
	  OPENSSL_LIB_PATH="$(PREFIX)/lib" \
	  CXXFLAGS="$(CXXFLAGS)" \
	  LDFLAGS="-L$(PREFIX)/lib $(LDFLAGS)"

clean:
	$(MAKE) -C src -f makefile.unix clean
