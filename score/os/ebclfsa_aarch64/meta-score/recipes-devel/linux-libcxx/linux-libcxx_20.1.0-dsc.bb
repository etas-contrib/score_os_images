# *******************************************************************************
# Copyright (c) 2026 Contributors to the Eclipse Foundation
#
# See the NOTICE file(s) distributed with this work for additional
# information regarding copyright ownership.
#
# This program and the accompanying materials are made available under the
# terms of the Apache License Version 2.0 which is available at
# https://www.apache.org/licenses/LICENSE-2.0
#
# SPDX-License-Identifier: Apache-2.0
# *******************************************************************************

inherit dpkg_rebuild
require recipes-devel/lisa-libcxx/lisa-libcxx_20.1.0+ATfE.src.inc

DEBIAN_SOURCE = "lisa-libcxx"
PROVIDES = "linux-libcxx linux-libcxx-test"
DEPENDS = "clang-20 cmake debhelper libclang-20-dev linux-libc-dev-arm64-cross llvm-20 llvm-20-dev lisa-libc-dev lisa-libc-shared"

SRC_URI += "file://control file://rules file://linux-libcxx-test.cpp file://linux-libcxx-shared-test.cpp file://linux-libcxx-musl-shared-test.c"
S = "${WORKDIR}/lisa-libcxx-20.1.0+git"

do_prepare_build:append() {
    install -m 0644 "${WORKDIR}/control" "${S}/debian/control"
    install -m 0755 "${WORKDIR}/rules" "${S}/debian/rules"
    install -m 0644 "${WORKDIR}/linux-libcxx-test.cpp" "${S}/linux-libcxx-test.cpp"
    install -m 0644 "${WORKDIR}/linux-libcxx-shared-test.cpp" "${S}/linux-libcxx-shared-test.cpp"
    install -m 0644 "${WORKDIR}/linux-libcxx-musl-shared-test.c" "${S}/linux-libcxx-musl-shared-test.c"
}
