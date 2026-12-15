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

_BUILD_SCRIPT = Label("//score/os/ebclfsa_aarch64:build_image.sh")
_TOOLKIT_BUILD = Label("@eb_corbos_toolkit//:BUILD.bazel")
_TOOLKIT_SOURCES = Label("@eb_corbos_toolkit//:sources")
_META_SCORE_TREE_NAME = "_meta_score_tree"
_META_SCORE_TREE = ":" + _META_SCORE_TREE_NAME
_RELEASE_META_SCORE_TREE_NAME = "_release_meta_score_tree"
_RELEASE_META_SCORE_TREE = ":" + _RELEASE_META_SCORE_TREE_NAME

_IMAGE_ARTIFACT = "score-image-trixie-ebclfsa-ebcl-qemuarm64.wic"
_KERNEL_ARTIFACT = "score-image-trixie-ebclfsa-ebcl-qemuarm64-vmlinux"
_SSH_TARGET_KEY_ARTIFACT = "score-image-trixie-ebclfsa-ebcl-qemuarm64-ssh-target-key"

def _meta_score_tree_impl(ctx):
    files = sorted(ctx.files.srcs, key = lambda file: file.short_path)
    if not files:
        fail("meta_score must include files from a meta-score/ directory")

    relative_paths = []
    seen_paths = {}
    for file in files:
        path_components = file.short_path.split("/")
        if "meta-score" not in path_components:
            fail("meta_score file must be under a meta-score/ directory: %s" % file.short_path)
        marker_index = path_components.index("meta-score")
        relative_path = "/".join(path_components[marker_index + 1:])
        if not relative_path or relative_path in seen_paths:
            fail("duplicate or invalid meta_score file path: %s" % relative_path)
        seen_paths[relative_path] = True
        relative_paths.append(relative_path)

    tree = ctx.actions.declare_directory(ctx.label.name)
    args = ctx.actions.args()
    args.add(tree.path)
    for file, relative_path in zip(files, relative_paths):
        args.add(file.path)
        args.add(relative_path)

    ctx.actions.run_shell(
        inputs = files,
        outputs = [tree],
        arguments = [args],
        command = """
            set -eu
            destination="$1"
            shift
            while [ "$#" -gt 0 ]; do
                source="$1"
                relative_path="$2"
                shift 2
                mkdir -p "$destination/$(dirname "$relative_path")"
                cp -- "$source" "$destination/$relative_path"
            done
        """,
        mnemonic = "StageMetaScore",
        progress_message = "Staging meta-score files for %{label}",
    )
    return [DefaultInfo(files = depset([tree]))]

_meta_score_tree = rule(
    implementation = _meta_score_tree_impl,
    attrs = {
        "srcs": attr.label_list(
            allow_files = True,
            mandatory = True,
            doc = "Files below a directory named meta-score",
        ),
    },
    doc = "Stages meta-score files into a directory tree.",
)

def ebclfsa_aarch64(
        kas_yml,
        meta_score,
        packages = [],
        visibility = None,
        tags = [],
        test_packages = []):
    """Defines the EBcLfSA AArch64 image targets.

    The KAS configuration and meta-score files can come from any Bazel package.
    meta_score must list files (or filegroups) under a directory named
    meta-score; their paths below that directory are preserved when staging.

    Args:
        kas_yml: Label of the KAS configuration to use for the image build.
        meta_score: Labels of files or filegroups containing the meta-score layer.
        packages: Labels of Debian packages to install in the image.
        test_packages: Yocto packages to install in the image for testing.
        visibility: Visibility applied to the public image targets.
        tags: Additional tags applied to the generated targets.
    """
    public_visibility = visibility if visibility != None else ["//visibility:public"]

    _meta_score_tree(
        name = _META_SCORE_TREE_NAME,
        srcs = meta_score,
    )

    native.genrule(
        name = "build-image",
        srcs = [
            kas_yml,
            _TOOLKIT_BUILD,
            _TOOLKIT_SOURCES,
            _META_SCORE_TREE,
        ] + packages,
        outs = [
            _IMAGE_ARTIFACT,
            _KERNEL_ARTIFACT,
            _SSH_TARGET_KEY_ARTIFACT,
        ],
        cmd = "bash $(location %s) " % _BUILD_SCRIPT +
              " ".join(["--test-package \"%s\"" % package for package in test_packages]) +
              (" " if test_packages else "") +
              "$$(dirname $(location %s)) " % _TOOLKIT_BUILD +
              "$(location %s) " % kas_yml +
              "$(RULEDIR) " +
              "\"$(location %s)\" " % _META_SCORE_TREE +
              " ".join(["\"$(location %s)\"" % package for package in packages]),
        local = True,
        tags = ["manual"] + tags,
        tools = [_BUILD_SCRIPT],
        visibility = ["//visibility:private"],
    )

    native.filegroup(
        name = "image",
        srcs = [":" + _IMAGE_ARTIFACT],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

    native.filegroup(
        name = "kernel",
        srcs = [":" + _KERNEL_ARTIFACT],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

    native.filegroup(
        name = "ssh_target_key",
        srcs = [":" + _SSH_TARGET_KEY_ARTIFACT],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

def ebclfsa_aarch64_release(kas_yml, meta_score, packages = [], release_machines = [], qemu_config_template = None, visibility = None, tags = []):
    """Defines optional EBcLfSA AArch64 release archive and SDK targets.

    The KAS configuration and meta-score files can come from any Bazel package.
    No release targets are generated when release_machines is empty.

    Args:
        kas_yml: Label of the KAS configuration to use for the release builds.
        meta_score: Labels of files or filegroups containing the meta-score layer.
        packages: Labels of Debian packages to install in the images.
        release_machines: Optional targets to create: "ebcl-qemuarm64" and/or "rpi4b".
        qemu_config_template: Template required for the "ebcl-qemuarm64" release and included in its archive.
        visibility: Visibility applied to the generated release targets.
        tags: Additional tags applied to the generated targets.
    """
    if not release_machines:
        return

    public_visibility = visibility if visibility != None else ["//visibility:public"]
    supported_machines = ["ebcl-qemuarm64", "rpi4b"]
    seen_machines = {}
    for machine in release_machines:
        if machine not in supported_machines:
            fail("unsupported EBcLfSA release machine: %s" % machine)
        if machine in seen_machines:
            fail("duplicate EBcLfSA release machine: %s" % machine)
        seen_machines[machine] = True
    if "ebcl-qemuarm64" in release_machines and qemu_config_template == None:
        fail("qemu_config_template is required for the ebcl-qemuarm64 release")

    _meta_score_tree(
        name = _RELEASE_META_SCORE_TREE_NAME,
        srcs = meta_score,
    )

    for machine in release_machines:
        qemu_config_inputs = []
        qemu_config_argument = ""
        if machine == "ebcl-qemuarm64" and qemu_config_template != None:
            qemu_config_inputs = [qemu_config_template]
            qemu_config_argument = "--qemu-config-template \"$(location %s)\" " % qemu_config_template

        native.genrule(
            name = "release-" + machine,
            srcs = [
                kas_yml,
                _TOOLKIT_BUILD,
                _TOOLKIT_SOURCES,
                _RELEASE_META_SCORE_TREE,
            ] + packages + qemu_config_inputs,
            outs = [
                "release/%s/score-image-trixie-ebclfsa-%s.tar.gz" % (machine, machine),
                "release/%s/score-image-sdk-trixie-ebclfsa-%s.tar.gz" % (machine, machine),
                "release/%s/score-image-sdk-trixie-ebclfsa-%s.spdx.json" % (machine, machine),
                "release/%s/score-image-trixie-ebclfsa-%s.sha256" % (machine, machine),
            ],
            cmd = "mkdir -p $(RULEDIR)/release/" + machine + " && " +
                  "bash $(location %s) " % _BUILD_SCRIPT +
                  qemu_config_argument +
                  "--release %s " % machine +
                  "$$(dirname $(location %s)) " % _TOOLKIT_BUILD +
                  "$(location %s) " % kas_yml +
                  "$(RULEDIR)/release/" + machine + " " +
                  "\"$(location %s)\" " % _RELEASE_META_SCORE_TREE +
                  " ".join(["\"$(location %s)\"" % package for package in packages]),
            local = True,
            tags = ["manual"] + tags,
            tools = [_BUILD_SCRIPT],
            visibility = public_visibility,
        )
