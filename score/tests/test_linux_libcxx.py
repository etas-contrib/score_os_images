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


def test_linux_libcxx_threads_rtti_and_exceptions(target):
    exit_code, output = target.execute("/usr/bin/linux-libcxx-test")
    assert exit_code == 0, output
    assert output.strip() == b"exception handled in thread"


def test_linux_libcxx_shared_runtime_executes(target):
    exit_code, output = target.execute(
        "for path in /usr/bin/linux-libcxx-test-shared "
        "/usr/bin/linux-libcxx-musl-shared-test "
        "/opt/lisa-libc/lib/aarch64-linux-gnu/ld-musl-aarch64.so.1; do "
        'if [ ! -x "$path" ]; then stat -c \'%A %a %n\' "$path"; exit 1; fi; '
        "done"
    )
    assert exit_code == 0, output

    exit_code, output = target.execute("/usr/bin/linux-libcxx-musl-shared-test")
    assert exit_code == 0, output
    assert output.strip() == b"shared musl runtime"

    exit_code, output = target.execute("/usr/bin/linux-libcxx-test-shared")
    assert exit_code == 0, output
    assert output.strip() == b"shared libc++ runtime"


def test_static_and_shared_musl_and_linux_libcxx_are_installed(target):
    exit_code, output = target.execute(
        "test -f /opt/lisa-libc/lib/aarch64-linux-gnu/libc.a"
        " && test -e /opt/lisa-libc/lib/aarch64-linux-gnu/libc.so"
        " && test -f /opt/linux-libcxx/lib/libc++.a"
        " && test -e /opt/linux-libcxx/lib/libc++.so"
    )
    assert exit_code == 0, output
