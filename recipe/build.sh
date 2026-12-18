#!/bin/bash

set -ex

export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig:$PKG_CONFIG_PATH

# PHP's configure uses aarch64, but conda sets arm64 on macOS
if [[ "${target_platform}" == "osx-arm64" ]]; then
    export PHP_BUILD_HOST="aarch64-apple-darwin20.0.0"
fi

# remove tests failing in non-interactive shell or CI environments
rm ext/standard/tests/file/lstat_stat_variation10.phpt
rm ext/standard/tests/network/bug73594.phpt
rm ext/sockets/tests/mcast_ipv6_send.phpt
rm ext/sockets/tests/socket_sendto_zerocopy.phpt
# `make test` passes `-n -c tmp-php.ini` via TEST_PHP_EXTRA_ARGS, so the
# "no ini file" sub-invocation in this test still loads tmp-php.ini. Known
# upstream test issue: https://github.com/php/php-src/issues/25237
rm ext/standard/tests/ini_info/php_ini_loaded_file.phpt
# New OPcache stress test (GH-24319, PHP 8.6.1 / 8.5.14): 8 forked readers race
# over 20000 files under a 60s watchdog. It fails on the slow osx-64 CI runners
# and passes on linux and osx-arm64, so only skip it there.
if [[ "${target_platform}" == "osx-64" ]]; then
    rm ext/opcache/tests/gh24319_001.phpt
fi

# skip flaky test at TravisCI
# https://github.com/php/php-src/blob/b9f4fb8aefaeb3802d6f79f6aad7029b63e488a2/ext/standard/tests/file/disk_free_space_basic.phpt#L5
if [[ "$CI" == "travis" ]]; then
    export TRAVIS="true"
fi

./configure --prefix=$PREFIX \
            ${PHP_BUILD_HOST:+--build=$PHP_BUILD_HOST --host=$PHP_BUILD_HOST} \
            --with-iconv=$PREFIX \
            --with-openssl=$PREFIX \
            --with-external-pcre \
            --with-bz2=$PREFIX \
            --with-curl=$PREFIX \
            --with-gmp=$PREFIX \
            --with-sodium=$PREFIX \
            --with-zip \
            --with-zlib \
            --with-readline=$PREFIX \
            --with-xsl=$PREFIX \
            --with-pgsql=$PREFIX \
            --with-pdo-pgsql=$PREFIX \
            --enable-intl \
            --enable-bcmath \
            --enable-calendar \
            --enable-exif \
            --enable-ftp \
            --enable-mbstring \
            --enable-pcntl \
            --enable-shmop \
            --enable-soap \
            --enable-sockets \
            --enable-sysvmsg \
            --enable-sysvsem \
            --enable-sysvshm

make -j${CPU_COUNT}

# Skip tests when cross-compiling (can't run target binaries on build machine)
if [[ "$CONDA_BUILD_CROSS_COMPILATION" != "1" ]]; then
    export NO_INTERACTION=1
    if [[ "${target_platform}" == "linux-"* ]]; then
        script -ec "make test"
    else
        export SKIP_IO_CAPTURE_TESTS=1
        make test
    fi
fi

make install

# Verify we built for the correct architecture on osx-arm64
if [[ "${target_platform}" == "osx-arm64" ]]; then
    ARCH=$(lipo -archs $PREFIX/bin/php)
    echo "php binary architecture: $ARCH"
    test "$ARCH" = "arm64"
fi
