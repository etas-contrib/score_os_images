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

load("@rules_pkg//pkg:deb.bzl", "pkg_deb")
load("@rules_pkg//pkg:tar.bzl", "pkg_tar")
load("@rules_shell//shell:sh_test.bzl", "sh_test")
load("//score/common/qemu:qemu_config.bzl", "qemu_config")
load(":defs.bzl", "ebclfsa_aarch64", "ebclfsa_aarch64_release")

# Debian packages installed in addition to the score-image recipe's packages.
IMAGE_PACKAGES = [
    ":network_config_deb",
    ":sshd_config_deb",
    ":ssh_host_keys_deb",
]

SSH_HOST_KEY_ALGORITHMS = [
    "rsa",
    "ecdsa",
    "ed25519",
]

META_SCORE_FILES = glob(["meta-score/**"])

exports_files(
    [
        "build_image.sh",
        "defs.bzl",
        "kas.yml",
        "meta-score/conf/layer.conf",
        "meta-score/recipes-images/score-image/score-image_1.0.bb",
        "qemu_config.template.json",
    ],
    visibility = ["//visibility:public"],
)

# Shared by both EBcLfSA image packages.
pkg_tar(
    name = "network_config_tar",
    srcs = ["config-overlay/etc/config/network"],
    mode = "0644",
    package_dir = "/etc/config",
    visibility = ["//visibility:public"],
)

# Selected in kas.yml through EBCLFSA_FASTDEV_NETWORK_CONFIG, so it replaces the
# toolkit's ebclfsa-fastdev-network package instead of conflicting with it.
pkg_deb(
    name = "network_config_deb",
    architecture = "all",
    conffiles = ["/etc/config/network"],
    conflicts = ["ebclfsa-fastdev-network"],
    data = ":network_config_tar",
    description = "Eclipse S-CORE network configuration for EB corbos Linux for Safety Applications",
    homepage = "https://github.com/eclipse-score/os_images",
    maintainer = "Eclipse S-CORE contributors <score-dev@eclipse.org>",
    package = "score-network-config",
    replaces = ["ebclfsa-fastdev-network"],
    version = "1.0",
    visibility = ["//visibility:public"],
)

pkg_tar(
    name = "sshd_config_tar",
    srcs = ["sshd-config/00-score-itf.conf"],
    mode = "0644",
    package_dir = "/etc/ssh/sshd_config.d",
)

# Permit passwordless and development-key root access for integration testing.
pkg_deb(
    name = "sshd_config_deb",
    architecture = "all",
    conffiles = ["/etc/ssh/sshd_config.d/00-score-itf.conf"],
    data = ":sshd_config_tar",
    depends = ["openssh-server"],
    description = "Eclipse S-CORE root SSH login for integration testing",
    homepage = "https://github.com/eclipse-score/os_images",
    maintainer = "Eclipse S-CORE contributors <score-dev@eclipse.org>",
    package = "score-itf-sshd-config",
    version = "1.0",
    visibility = ["//visibility:public"],
)

# The toolkit's first-boot key generator skips keys whose public files exist.
genrule(
    name = "ssh_host_keys",
    outs = [
        "ssh-host-keys/ssh_host_%s_key%s" % (algorithm, suffix)
        for algorithm in SSH_HOST_KEY_ALGORITHMS
        for suffix in [
            "",
            ".pub",
        ]
    ],
    cmd = "mkdir -p $(RULEDIR)/ssh-host-keys && " +
          " && ".join([
              "ssh-keygen -q -t %s -N '' -C '' -f $(RULEDIR)/ssh-host-keys/ssh_host_%s_key" % (algorithm, algorithm)
              for algorithm in SSH_HOST_KEY_ALGORITHMS
          ]),
    local = True,
    tags = ["no-remote-cache"],
)

filegroup(
    name = "ssh_host_public_keys",
    srcs = [
        "ssh-host-keys/ssh_host_%s_key.pub" % algorithm
        for algorithm in SSH_HOST_KEY_ALGORITHMS
    ],
    visibility = ["//visibility:public"],
)

pkg_tar(
    name = "ssh_host_private_keys_tar",
    srcs = [
        "ssh-host-keys/ssh_host_%s_key" % algorithm
        for algorithm in SSH_HOST_KEY_ALGORITHMS
    ],
    mode = "0600",
    package_dir = "/etc/ssh",
    strip_prefix = "ssh-host-keys",
    tags = ["no-remote-cache"],
)

pkg_tar(
    name = "ssh_host_public_keys_tar",
    srcs = [
        "ssh-host-keys/ssh_host_%s_key.pub" % algorithm
        for algorithm in SSH_HOST_KEY_ALGORITHMS
    ],
    mode = "0644",
    package_dir = "/etc/ssh",
    strip_prefix = "ssh-host-keys",
    tags = ["no-remote-cache"],
)

pkg_tar(
    name = "ssh_host_keys_tar",
    tags = ["no-remote-cache"],
    deps = [
        ":ssh_host_private_keys_tar",
        ":ssh_host_public_keys_tar",
    ],
)

pkg_deb(
    name = "ssh_host_keys_deb",
    architecture = "all",
    data = ":ssh_host_keys_tar",
    depends = ["ebclfsa-openssh-server-keys-crinit"],
    description = "Development SSH server host keys for integration testing",
    homepage = "https://github.com/eclipse-score/os_images",
    maintainer = "Eclipse S-CORE contributors <score-dev@eclipse.org>",
    package = "score-itf-ssh-host-keys",
    replaces = ["ebclfsa-openssh-server-keys-crinit"],
    tags = ["no-remote-cache"],
    version = "1.0",
    visibility = ["//visibility:public"],
)

ebclfsa_aarch64(
    kas_yml = "kas.yml",
    meta_score = META_SCORE_FILES,
    packages = IMAGE_PACKAGES,
    test_packages = ["linux-libcxx-test"],
)

ebclfsa_aarch64_release(
    kas_yml = "kas.yml",
    meta_score = META_SCORE_FILES,
    packages = IMAGE_PACKAGES,
    qemu_config_template = "qemu_config.template.json",
    release_machines = [
        "ebcl-qemuarm64",
        "rpi4b",
    ],
)

genrule(
    name = "test_archive",
    srcs = [
        ":image",
        ":kernel",
        ":ssh_target_key",
        "qemu_config.template.json",
    ],
    outs = ["score-image-trixie-ebclfsa-ebcl-qemuarm64-test.tar.gz"],
    cmd = """
        tar --dereference -czf "$@" \\
            --transform='s|.*/||' \\
            "$(location :image)" \\
            "$(location :kernel)" \\
            "$(location :ssh_target_key)" \\
            "$(location qemu_config.template.json)"
    """,
    tags = ["manual"],
    visibility = ["//score/tests:__subpackages__"],
)

qemu_config(
    name = "qemu_config",
    out = "qemu_config.json",
    template = "qemu_config.template.json",
    visibility = ["//visibility:public"],
)

sh_test(
    name = "build_image_test",
    srcs = ["build_image_test.sh"],
    data = [
        ":build_image.sh",
        ":qemu_config.template.json",
    ],
    visibility = ["//visibility:private"],
)
