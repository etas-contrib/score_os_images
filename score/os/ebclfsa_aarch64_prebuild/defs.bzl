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

"""Public macros for using EBcLfSA release archives as QEMU images."""

load("//score/common/qemu:qemu_config.bzl", "qemu_config")

_BUILD_SCRIPT = Label("//score/os/ebclfsa_aarch64_prebuild:build_image.sh")

def _img_ebclfsa_extract_impl(ctx):
    out_dir = ctx.actions.declare_directory(ctx.label.name)

    args = ctx.actions.args()
    args.add(ctx.file.archive)
    args.add(out_dir.path)
    if ctx.attr.without_key:
        args.add("--without-key")

    ctx.actions.run(
        executable = ctx.executable._tool,
        arguments = [args],
        inputs = [ctx.file.archive],
        outputs = [out_dir],
        mnemonic = "ImageExtract",
        progress_message = "Extracting EBcLfSA archive %{output}",
    )

    wic = ctx.actions.declare_file(ctx.label.name + ".wic")
    ctx.actions.run_shell(
        inputs = [out_dir],
        outputs = [wic],
        command = 'cp "$1/vanilla.wic" "$2"',
        arguments = [out_dir.path, wic.path],
        mnemonic = "ExtractWIC",
    )

    kernel = ctx.actions.declare_file(ctx.label.name + "-vmlinux")
    ctx.actions.run_shell(
        inputs = [out_dir],
        outputs = [kernel],
        command = 'cp "$1/vanilla-vmlinux" "$2"',
        arguments = [out_dir.path, kernel.path],
        mnemonic = "ExtractKernel",
    )

    qemu_config_template = ctx.actions.declare_file(
        ctx.label.name + "-qemu_config.template.json",
    )
    ctx.actions.run_shell(
        inputs = [out_dir],
        outputs = [qemu_config_template],
        command = """
            if [ ! -f "$1/qemu_config.template.json" ]; then
                echo "EBcLfSA archive does not contain qemu_config.template.json" >&2
                exit 1
            fi
            cp "$1/qemu_config.template.json" "$2"
        """,
        arguments = [out_dir.path, qemu_config_template.path],
        mnemonic = "ExtractQemuConfigTemplate",
    )

    all_files = [wic, kernel]
    output_groups = {
        "wic": depset([wic]),
        "kernel": depset([kernel]),
        "qemu_config_template": depset([qemu_config_template]),
    }

    if not ctx.attr.without_key:
        key = ctx.actions.declare_file(ctx.label.name + "-ssh-key")
        ctx.actions.run_shell(
            inputs = [out_dir],
            outputs = [key],
            command = 'cp "$1/ssh_target_key" "$2"',
            arguments = [out_dir.path, key.path],
            mnemonic = "ExtractKey",
        )
        all_files.append(key)
        output_groups["key"] = depset([key])

    return [
        DefaultInfo(files = depset(all_files)),
        OutputGroupInfo(**output_groups),
    ]

_img_ebclfsa_extract_rule = rule(
    implementation = _img_ebclfsa_extract_impl,
    attrs = {
        "archive": attr.label(
            mandatory = True,
            allow_single_file = True,
            doc = "EBcLfSA release archive containing .wic, -vmlinux, and optionally a QEMU template and -ssh-target-key",
        ),
        "without_key": attr.bool(
            default = False,
            doc = "Set to True when using an explicit SSH key override",
        ),
        "_tool": attr.label(
            default = Label("//score/os/ebclfsa_aarch64_prebuild:extract"),
            executable = True,
            cfg = "exec",
        ),
    },
    doc = "Extracts a WIC image, kernel, and optional QEMU template and SSH key from an EBcLfSA release archive.",
)

def img_ebclfsa_extract(name, archive, without_key = False, prefix = None, tags = []):
    """Extract WIC image, kernel, and optional QEMU template and SSH key from an EBcLfSA release archive.

    Creates the extraction rule and filegroup wrappers for individual outputs.
    The QEMU template is only extracted as a named output when explicitly requested.

    Args:
        name: Name of the extraction rule.
        archive: EBcLfSA release archive containing .wic, -vmlinux, and optionally a QEMU template and -ssh-target-key.
        without_key: Set to True when using an explicit SSH key override.
        prefix: Optional prefix for output target names. If provided, creates targets like
                `prefix.wic`, `prefix-vmlinux`, `prefix-ssh-key`, and
                `prefix-qemu-config-template`. If None, uses `name`.
        tags: Tags applied to the generated targets.
    """
    _img_ebclfsa_extract_rule(
        name = name,
        archive = archive,
        without_key = without_key,
        tags = ["manual"] + tags,
    )

    if prefix == None:
        prefix = name

    native.filegroup(
        name = prefix + ".wic",
        srcs = [name],
        output_group = "wic",
        tags = ["manual"] + tags,
    )

    native.filegroup(
        name = prefix + "-vmlinux",
        srcs = [name],
        output_group = "kernel",
        tags = ["manual"] + tags,
    )

    native.filegroup(
        name = prefix + "-qemu-config-template",
        srcs = [name],
        output_group = "qemu_config_template",
        tags = ["manual"] + tags,
    )

    if not without_key:
        native.filegroup(
            name = prefix + "-ssh-key",
            srcs = [name],
            output_group = "key",
            tags = ["manual"] + tags,
        )

def ebclfsa_aarch64_prebuild(base_image, packages = [], ssh_target_key = None, visibility = None, tags = []):
    """Defines the standard QEMU image targets for an EBcLfSA release archive.

    Args:
        base_image: Label of the pinned release archive file.
        packages: Optional labels of Debian packages in dependency order (i.e. more independent packages first) to install into the image.
        ssh_target_key: Optional key label for archives without a bundled key.
        visibility: Visibility applied to the five public image targets.
        tags: Additional tags applied to the generated targets.
    """
    public_visibility = visibility if visibility != None else ["//visibility:public"]

    img_ebclfsa_extract(
        name = "extract_base_image",
        archive = base_image,
        without_key = ssh_target_key != None,
        prefix = "base",
        tags = ["manual"] + tags,
    )

    native.filegroup(
        name = "vanilla-image",
        srcs = [":base.wic"],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

    native.filegroup(
        name = "kernel",
        srcs = [":base-vmlinux"],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

    if ssh_target_key == None:
        key_source = ":base-ssh-key"
    else:
        key_source = ssh_target_key

    native.filegroup(
        name = "ssh_target_key",
        srcs = [key_source],
        tags = ["manual"] + tags,
        visibility = public_visibility,
    )

    if packages:
        package_locations = [
            " $(location %s)" % package
            for package in packages
        ]
        native.genrule(
            name = "build_custom_image",
            srcs = [
                ":vanilla-image",
                ":kernel",
                ":ssh_target_key",
                _BUILD_SCRIPT,
            ] + packages,
            outs = [
                "customized/image.wic",
                "customized/kernel-vmlinux",
            ],
            cmd = "bash $(location %s) $(RULEDIR) $(location :vanilla-image) $(location :kernel) $(RULEDIR)/customized $(location :ssh_target_key)%s" % (
                _BUILD_SCRIPT,
                "".join(package_locations),
            ),
            tags = ["manual"] + tags,
            visibility = ["//visibility:private"],
        )
        image_source = [
            "customized/image.wic",
        ]
    else:
        native.alias(
            name = "image",
            actual = ":vanilla-image",
            tags = ["manual"] + tags,
            visibility = public_visibility,
        )

    if packages:
        native.filegroup(
            name = "image",
            srcs = image_source,
            tags = ["manual"] + tags,
            visibility = public_visibility,
        )

    qemu_config(
        name = "qemu_config",
        out = "qemu_config.json",
        key = ":ssh_target_key",
        tags = ["manual"] + tags,
        template = ":base-qemu-config-template",
        visibility = public_visibility,
    )
