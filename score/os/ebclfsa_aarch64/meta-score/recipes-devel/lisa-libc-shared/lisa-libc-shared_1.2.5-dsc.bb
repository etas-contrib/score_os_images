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
require recipes-devel/lisa-libc/lisa-libc_1.2.5.src.inc

DEBIAN_SOURCE = "lisa-libc"
PROVIDES = "lisa-libc-shared"
DEPENDS = "clang-20 debhelper-compat"

SRC_URI += "file://control file://rules"
S = "${WORKDIR}/lisa-libc-1.2.5+git"

do_prepare_build:append() {
    install -m 0644 "${WORKDIR}/control" "${S}/debian/control"
    install -m 0755 "${WORKDIR}/rules" "${S}/debian/rules"
}
