Format: 3.0 (quilt)
Source: postgresql-18
Binary: libpq-dev, libpq5, libpq-oauth, libecpg6, libecpg-dev, libecpg-compat3, libpgtypes3, postgresql-18, postgresql-client-18, postgresql-server-dev-18, postgresql-doc-18, postgresql-plperl-18, postgresql-plpython3-18, postgresql-pltcl-18, postgresql-18-jit
Architecture: any all
Version: 18.7-1+noipc5
Maintainer: SDTLB <40312509+shandongtlb@users.noreply.github.com>
Uploaders:  Martin Pitt <mpitt@debian.org>, Peter Eisentraut <petere@debian.org>, Christoph Berg <myon@debian.org>,
Homepage: http://www.postgresql.org/
Standards-Version: 4.7.4
Vcs-Browser: https://salsa.debian.org/postgresql/postgresql
Vcs-Git: https://salsa.debian.org/postgresql/postgresql.git -b 18
Testsuite: autopkgtest
Testsuite-Triggers: build-essential, debhelper, fakeroot, hunspell-en-us, iproute2, libicu-dev, locales-all, logrotate, netcat-openbsd, perl, postgresql-common-dev, procps, tzdata, tzdata-legacy
Build-Depends: autoconf, bison, clang [amd64 arm64 mips64el ppc64 ppc64el s390x] <!pkg.postgresql.nollvm>, debhelper-compat (= 13), dh-exec (>= 0.13~), docbook-xml, docbook-xsl (>= 1.77), dpkg-dev (>= 1.16.1~), flex, gdb <!nocheck>, gettext, libcurl4-openssl-dev [linux-any], libicu-dev, libio-pty-perl <!nocheck>, libipc-run-perl <!nocheck>, libkrb5-dev, libldap2-dev, liblz4-dev, libnuma-dev [linux-any], libpam0g-dev | libpam-dev, libperl-dev <!noperl>, libreadline-dev, libselinux1-dev [linux-any], libssl-dev, libsystemd-dev [linux-any], liburing-dev [linux-any], libxml2-dev, libxml2-utils, libxslt1-dev, libzstd-dev (>= 1.4.0) <!pkg.postgresql.nozstd>, llvm-dev [amd64 arm64 mips64el ppc64 ppc64el s390x] <!pkg.postgresql.nollvm>, lz4 | liblz4-tool, mawk, openssl, perl (>= 5.8), pkgconf, postgresql-common-dev, python3-dev <!nopython>, systemtap-sdt-dev [linux-any], tcl-dev <!pkg.postgresql.notcl>, tzdata <!nocheck>, tzdata-legacy <!nocheck> | tzdata (<< 2023c-8) <!nocheck>, uuid-dev, xsltproc, zlib1g-dev | libz-dev, zstd (>= 1.4.0) <!pkg.postgresql.nozstd>
Package-List:
 libecpg-compat3 deb libs optional arch=any profile=!pkg.postgresql.nolibpkgs
 libecpg-dev deb libdevel optional arch=any profile=!pkg.postgresql.nolibpkgs
 libecpg6 deb libs optional arch=any profile=!pkg.postgresql.nolibpkgs
 libpgtypes3 deb libs optional arch=any profile=!pkg.postgresql.nolibpkgs
 libpq-dev deb libdevel optional arch=any profile=!pkg.postgresql.nolibpkgs
 libpq-oauth deb libs optional arch=linux-any profile=!pkg.postgresql.nolibpkgs
 libpq5 deb libs optional arch=any profile=!pkg.postgresql.nolibpkgs
 postgresql-18 deb database optional arch=any
 postgresql-18-jit deb database optional arch=amd64,arm64,mips64el,ppc64,ppc64el,s390x profile=!pkg.postgresql.nollvm
 postgresql-client-18 deb database optional arch=any
 postgresql-doc-18 deb doc optional arch=all profile=!nodoc
 postgresql-plperl-18 deb database optional arch=any profile=!noperl
 postgresql-plpython3-18 deb database optional arch=any profile=!nopython
 postgresql-pltcl-18 deb database optional arch=any profile=!pkg.postgresql.notcl
 postgresql-server-dev-18 deb libdevel optional arch=any
Checksums-Sha1:
 bdc6e7f70355c599cee32c9ed6aebfad939d9a35 23155657 postgresql-18_18.7.orig.tar.bz2
 d8cbf19d31435f380552b01e91fa2d0386740051 43152 postgresql-18_18.7-1+noipc5.debian.tar.xz
Checksums-Sha256:
 441dfae4280cae3e0425e5f876f80559fb0731c140f1aae22b3e5a54d0411bfd 23155657 postgresql-18_18.7.orig.tar.bz2
 2ea21cca59cb8e9844008ec68ecd7035cd6567cd0e4adb009da913f2e7e3f8ce 43152 postgresql-18_18.7-1+noipc5.debian.tar.xz
Files:
 641e4167c939f31af0049edcff4239d6 23155657 postgresql-18_18.7.orig.tar.bz2
 46e5be8453b71bc5d8186670c6c023e6 43152 postgresql-18_18.7-1+noipc5.debian.tar.xz
Original-Maintainer: Debian PostgreSQL Maintainers <team+postgresql@tracker.debian.org>
