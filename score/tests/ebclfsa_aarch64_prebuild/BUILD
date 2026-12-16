# *******************************************************************************
# Copyright (c) 2025 Contributors to the Eclipse Foundation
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

load("@rules_pkg//pkg:tar.bzl", "pkg_tar")
load("@rules_python//python:defs.bzl", "py_test")
load("@score_itf//:defs.bzl", "py_itf_test")
load("@score_os_images//score/common/img_edit:defs.bzl", "img_edit")
load("@score_os_images//score/os/ebclfsa_aarch64_prebuild:defs.bzl", "ebclfsa_aarch64_prebuild", "img_ebclfsa_extract")

genrule(
    name = "rpi_release_files",
    outs = [
        "rpi_fixture/score-rpi4.wic",
        "rpi_fixture/score-rpi4-vmlinux",
        "rpi_fixture/score-rpi4-ssh-target-key",
    ],
    cmd = """
        printf 'wic bytes' > $(location rpi_fixture/score-rpi4.wic)
        printf 'kernel bytes' > $(location rpi_fixture/score-rpi4-vmlinux)
        printf 'key bytes' > $(location rpi_fixture/score-rpi4-ssh-target-key)
    """,
)

pkg_tar(
    name = "rpi_release_archive",
    srcs = [":rpi_release_files"],
    extension = "tar.gz",
    strip_prefix = "rpi_fixture",
)

genrule(
    name = "qemu_template_file",
    outs = ["rpi_fixture/qemu_config.template.json"],
    cmd = "printf '{\"networks\": []}' > $@",
)

pkg_tar(
    name = "qemu_release_archive",
    srcs = [
        ":qemu_template_file",
        ":rpi_release_files",
    ],
    extension = "tar.gz",
    strip_prefix = "rpi_fixture",
)

img_ebclfsa_extract(
    name = "rpi_release",
    archive = ":rpi_release_archive",
)

img_ebclfsa_extract(
    name = "qemu_release",
    archive = ":qemu_release_archive",
)

py_test(
    name = "release_archive_test",
    srcs = ["test_release_archive.py"],
    args = [
        "$(location //score/os/ebclfsa_aarch64_prebuild:extract.py)",
        "$(location :rpi_release.wic)",
        "$(location :rpi_release-vmlinux)",
        "$(location :rpi_release-ssh-key)",
        "$(location :qemu_release-qemu-config-template)",
    ],
    data = [
        ":qemu_release-qemu-config-template",
        ":rpi_release",
        ":rpi_release.wic",
        ":rpi_release-ssh-key",
        ":rpi_release-vmlinux",
        "//score/os/ebclfsa_aarch64_prebuild:extract.py",
    ],
    main = "test_release_archive.py",
)

ebclfsa_aarch64_prebuild(
    base_image = "//score/os/ebclfsa_aarch64:test_archive",
    tags = ["manual"],
)

py_test(
    name = "release_macro_empty_test",
    srcs = ["test_release_macro_empty.py"],
    args = [
        "$(location :image)",
        "$(location :vanilla-image)",
        "$(location :kernel)",
        "$(location :ssh_target_key)",
        "$(location :qemu_config)",
        "$(location //score/os/ebclfsa_aarch64:test_archive)",
    ],
    data = [
        ":image",
        ":kernel",
        ":qemu_config",
        ":ssh_target_key",
        ":vanilla-image",
        "//score/os/ebclfsa_aarch64:test_archive",
    ],
    main = "test_release_macro_empty.py",
    tags = ["qemu-integration"],
)

py_itf_test(
    name = "release_macro_vanilla_qemu_test",
    srcs = ["test_release_vanilla.py"],
    args = [
        "--qemu-config=$(location :qemu_config)",
        "--qemu-kernel=$(location :kernel)",
        "--qemu-rootfs=$(location :vanilla-image)",
    ],
    data = [
        ":kernel",
        ":qemu_config",
        ":ssh_target_key",
        ":vanilla-image",
    ],
    plugins = ["@score_itf//score/itf/plugins:qemu_plugin"],
    tags = [
        "flaky",
        "qemu-integration",
    ],
    target_compatible_with = ["@platforms//os:linux"],
)

py_itf_test(
    name = "release_macro_packages_qemu_test",
    srcs = ["test_release_packages.py"],
    args = [
        "--qemu-config=$(location //score/tests/ebclfsa_aarch64_prebuild/with_packages:qemu_config)",
        "--qemu-kernel=$(location //score/tests/ebclfsa_aarch64_prebuild/with_packages:kernel)",
        "--qemu-rootfs=$(location //score/tests/ebclfsa_aarch64_prebuild/with_packages:image)",
    ],
    data = [
        "//score/tests/ebclfsa_aarch64_prebuild/with_packages:image",
        "//score/tests/ebclfsa_aarch64_prebuild/with_packages:kernel",
        "//score/tests/ebclfsa_aarch64_prebuild/with_packages:macro_contract_check",
        "//score/tests/ebclfsa_aarch64_prebuild/with_packages:qemu_config",
        "//score/tests/ebclfsa_aarch64_prebuild/with_packages:ssh_target_key",
    ],
    plugins = ["@score_itf//score/itf/plugins:qemu_plugin"],
    tags = [
        "flaky",
        "qemu-integration",
    ],
    target_compatible_with = ["@platforms//os:linux"],
)

pkg_tar(
    name = "edit_payload",
    srcs = ["edit_payload.txt"],
    mode = "0644",
    package_dir = "/usr/share/os-images-img-edit-test",
)

img_edit(
    name = "edited_image",
    srcs = [":edit_payload"],
    image = ":image",
    tags = ["qemu-integration"],
)

py_itf_test(
    name = "edited_image_qemu_test",
    srcs = ["test_edited_image.py"],
    args = [
        "--qemu-config=$(location :qemu_config)",
        "--qemu-kernel=$(location :kernel)",
        "--qemu-rootfs=$(location :edited_image)",
    ],
    data = [
        ":edited_image",
        ":kernel",
        ":qemu_config",
        ":ssh_target_key",
    ],
    plugins = ["@score_itf//score/itf/plugins:qemu_plugin"],
    tags = [
        "flaky",
        "qemu-integration",
    ],
    target_compatible_with = ["@platforms//os:linux"],
)
