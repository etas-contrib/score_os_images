<!--
SPDX-FileCopyrightText: 2026 Contributors to the Eclipse Foundation
SPDX-License-Identifier: Apache-2.0
-->

# QEMU Images

Bazel definitions for the QEMU images used by the
[S-CORE ITF](https://github.com/eclipse-score/itf) integration test framework.
The definitions were ported from the ITF repository so that other repositories
can depend on them directly.

## Images

OS targets are located in `score/os/$os_name`.

| OS name | Base | Architecture |
| --- | --- | --- |
| `ubuntu_x86_64` | Ubuntu 24.04 minimal cloud image | x86_64 |
| `ebclfsa_aarch64` | EB corbos Linux for Safety Applications built from the toolkit's packages | aarch64 |
| `ebclfsa_aarch64_prebuild` | Makro for downloading and customizing the prebuilt EBcLfSA image | aarch64 |
| `autosd` | AutoSD Bootc pre-built images  | aarch64, x86_64 |

Most images expose `:image`, `:ssh_target_key` and `:qemu_config`.
Both EBcLfSA variants additionally expose `:kernel`.

| Target | Content |
| --- | --- |
| `:image` | The customized disk image |
| `:ssh_target_key` | The development SSH private key for the image |
| `:kernel` | The kernel for the EBcLfSA images |
| `:qemu_config` | `qemu_config.json` describing how to run the image |


The EBcLfSA scratch-built and Ubuntu QEMU configurations use ITF's default
passwordless root login:

```starlark
args = [
    "--qemu-config=$(location //score/os/<os_name>:qemu_config)",
    "--qemu-kernel=$(location //score/os/<os_name>:kernel)",
    "--qemu-rootfs=$(location //score/os/<os_name>:image)",
]
data = [
    "//score/os/<os_name>:image",
    "//score/os/<os_name>:kernel",
    "//score/os/<os_name>:qemu_config",
]
```

### ebclfsa_aarch64_prebuild

`ebclfsa_aarch64_prebuild()` additionally exposes `:vanilla-image`, the
unmodified base disk image.

### autosd

* Additional `image_bootc` target for Bootc OCI Images (for container testing and QEMU image customization)
* SSH uses `root` / `password` for authentication (default for development images)
* AutoSD needs UEFI in other to boot

## Networking

The primary network interface keeps the static `169.254.158.190/16` address
used by the ITF QEMU configuration and also requests an IPv4 address via DHCP.
When a DHCP server supplies a default gateway, it takes precedence over the
static `169.254.21.88` gateway. Without DHCP, the static configuration remains
available for the ITF tap network.

## Additional disk on /opt

Images mount an additional and optional disk automatically on `/opt`. The ITF QEMU
plugin attaches such a disk when it is passed via `--qemu-disk`.

`//score/tests:qemu_disk_image` builds an example ext4 disk with
[rules_imagefs](https://github.com/eclipse-score/rules_imagefs):

```starlark
py_itf_test(
    name = "my_test",
    args = [
        "--qemu-config=$(location //score/os/<os_name>:qemu_config)",
        "--qemu-disk=$(location //score/tests:qemu_disk_image)",
        "--qemu-rootfs=$(location //score/os/<os_name>:image)",
    ],
    ...
)
```

## Root SSH login

The `ebclfsa_aarch64` and `ubuntu_x86_64` images permit root SSH login
with an empty password or a development key. Prebuilt EBcLfSA images retain
the authentication configuration of their release archive. These images are
for isolated testing only and must never be used in production.

To log in without a password:

```console
$ ssh root@169.254.158.190
```

Login into a running image using the development SSH key:

```console
$ ssh -i  $(bazel cquery --output=files //score/os/<os_name>:ssh_target_key) \
  root@169.254.158.190
```

## EBcLfSA release archive contract

The archive must be a flat tar.gz release archive with exactly one `.wic` file,
one matching `*-vmlinux` file, and one matching `*-ssh-target-key` file. For an
image named `score-image.wic`, the other required names are
`score-image-vmlinux` and `score-image-ssh-target-key`. Additional metadata
files are allowed at the archive root; nested paths, unsafe paths, links, and
ambiguous or mismatched image/kernel/key files are rejected.
The key may be omitted when the macro is given an explicit `ssh_target_key`.

## Usage from another Bazel module

Add `score_os_images` to the consumer's `MODULE.bazel`, selecting a published version
that contains the image targets and macro described below. The ITF test examples
also require a direct dependency on `score_itf`:

```starlark
# MODULE.bazel
bazel_dep(name = "score_os_images", version = "<score_os_images_version>")
bazel_dep(name = "score_itf", version = "<score_itf_version>")
```

### EBcLfSA aarch64

Pin the release archive independently in the consumer's `MODULE.bazel`. This
keeps the large base image version choice independent of the `score_os_images`
module version and makes the download reproducible. For example, using the
QEMU release archive pinned by this repository:

```starlark
# MODULE.bazel
http_file = use_repo_rule("@bazel_tools//tools/build_defs/repo:http.bzl", "http_file")

http_file(
    name = "ebclfsa_release_archive",
    downloaded_file_path = "score-image-trixie-ebclfsa-ebcl-qemuarm64.tar.gz",
    sha256 = "<hash>",
    urls = ["https://github.com/eclipse-score/os_images/releases/download/<score_os_images_version>/score-image-trixie-ebclfsa-ebcl-qemuarm64.tar.gz"],
)
```

Instantiate the macro in a consumer package, for example `qemu/BUILD.bazel`:

```starlark
load("@score_os_images//score/os/ebclfsa_aarch64_prebuild:defs.bzl", "ebclfsa_aarch64_prebuild")

ebclfsa_aarch64_prebuild(
    base_image = "@ebclfsa_release_archive//file",
)
```

This defines `//qemu:image`, `//qemu:vanilla-image`, `//qemu:kernel`,
`//qemu:qemu_config`, and `//qemu:ssh_target_key`. The archive's
`qemu_config.template.json` is used to generate `:qemu_config`. Without extra packages,
`image` is the unmodified `vanilla-image`. To customize it, pass `packages` as
a list of labels for compatible Debian packages, in dependency order (least
dependent first). Customization boots the image with QEMU and installs the
packages. If the archive has no bundled key, pass `ssh_target_key` as a label
for the private key already authorized by the image.

An ITF test in another package can use the generated targets as follows;
`test_example.py` is the consumer's test:

```starlark
# tests/BUILD.bazel
load("@score_itf//:defs.bzl", "py_itf_test")

py_itf_test(
    name = "ebclfsa_test",
    srcs = ["test_example.py"],
    args = [
        "--qemu-config=$(location //qemu:qemu_config)",
        "--qemu-kernel=$(location //qemu:kernel)",
        "--qemu-rootfs=$(location //qemu:image)",
    ],
    data = [
        "//qemu:image",
        "//qemu:kernel",
        "//qemu:qemu_config",
        "//qemu:ssh_target_key",
    ],
    plugins = ["@score_itf//score/itf/plugins:qemu_plugin"],
)
```

Alternatively, use `@score_os_images//score/os/ebclfsa_aarch64:image`,
`@score_os_images//score/os/ebclfsa_aarch64:kernel` and
`@score_os_images//score/os/ebclfsa_aarch64:qemu_config` to build the EBcLfSA image
from scratch; see the [build requirements](./score/os/ebclfsa_aarch64/README.md#requirements).

### Ubuntu x86_64

The Ubuntu targets can be referenced directly; `score_os_images` pins the underlying
cloud image in its own module. No archive declaration or image macro is needed
in the consumer:

```starlark
# tests/BUILD.bazel
load("@score_itf//:defs.bzl", "py_itf_test")

py_itf_test(
    name = "ubuntu_test",
    srcs = ["test_example.py"],
    args = [
        "--qemu-config=$(location @score_os_images//score/os/ubuntu_x86_64:qemu_config)",
        "--qemu-rootfs=$(location @score_os_images//score/os/ubuntu_x86_64:image)",
    ],
    data = [
        "@score_os_images//score/os/ubuntu_x86_64:image",
        "@score_os_images//score/os/ubuntu_x86_64:qemu_config",
    ],
    plugins = ["@score_itf//score/itf/plugins:qemu_plugin"],
)
```

Unlike EBcLfSA, Ubuntu does not expose a separate kernel target. Both examples
include the private key in `data` because the QEMU configuration references its
runfiles path. Building or running the images requires the corresponding QEMU
emulator and host tools; see [Building locally](#building-locally). Run either
example with the ITF QEMU wrapper:

```console
$ bazel test --run_under=@score_itf//scripts:run_under_qemu //tests:ebclfsa_test
$ bazel test --run_under=@score_itf//scripts:run_under_qemu //tests:ubuntu_test
```

## Building locally

```console
$ sudo apt-get install -y cloud-image-utils qemu-system-arm \
      qemu-system-x86 qemu-utils openssh-client
$ bazel build //score/os/<os_name>:image
```

Building the images requires KVM or falls back to slow TCG emulation.

## Testing

Run the image boot, DHCP, and bidirectional ping tests with:

```console
$ bazel test --config=qemu-integration //score/tests/...
```

## Security note

The EBcLfSA and Ubuntu images allow passwordless root login and use
build-generated development SSH keys. They are meant for integration testing
only and must never be used in production.
