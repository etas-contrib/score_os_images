<!--
SPDX-FileCopyrightText: 2026 Contributors to the Eclipse Foundation
SPDX-License-Identifier: Apache-2.0
-->

# AutoSD Images

Bazel targets for the [Eclipse AutoSD](https://download.eclipse.org/autosd/)
bootc images. The prebuilt AutoSD disk images and bootc OCI base images are
pinned in `MODULE.bazel`; the OCI images are extended with the ITF bootc layer
(`//score/os/autosd/image:itf_bootc_layer`: ITF RPMs + multicast route service).

Targets are located in `score/os/autosd/...`. Disk images are only available
for the bootc variant defined by the base image; they are not rebuilt from the
customized OCI image.

## Top-level targets

Defined in `score/os/autosd/BUILD.bazel`. All of them are aliases selecting
the variant and the CPU architecture of the target platform.

| Target | Actual | Description |
| --- | --- | --- |
| `//score/os/autosd:image_disk_qemu` | `//score/os/autosd/image/qemu:bootc_disk` | Prebuilt AutoSD QEMU disk image (qcow2) |
| `//score/os/autosd:image_oci_qemu` | `//score/os/autosd/image/qemu:bootc_oci` | AutoSD QEMU bootc OCI image with the ITF layer |
| `//score/os/autosd:archive_oci_qemu` | `//score/os/autosd/image/qemu:bootc_oci_archive` | `image_oci_qemu` packed as a single `.oci` archive |
| `//score/os/autosd:qemu_config` | `//score/os/autosd/itf:qemu_config_{x86_64,aarch64}` | ITF `qemu_config.json` for the QEMU image (x86_64 includes UEFI firmware paths) |
| `//score/os/autosd:image_disk_ebbr` | `//score/os/autosd/image/ebbr:bootc_disk` | Prebuilt AutoSD EBBR disk image (raw, aarch64 only) |
| `//score/os/autosd:image_oci_ebbr` | `//score/os/autosd/image/ebbr:bootc_oci` | AutoSD EBBR bootc OCI image with the ITF layer (aarch64 only) |
| `//score/os/autosd:archive_oci_ebbr` | `//score/os/autosd/image/ebbr:bootc_oci_archive` | `image_oci_ebbr` packed as a single `.oci` archive (aarch64 only) |

## QEMU

Defined in `score/os/autosd/image/qemu/BUILD.bazel`. Available for x86_64 and
aarch64; the aliases fall back to x86_64 for other CPUs.

| Target | Description |
| --- | --- |
| `:bootc_oci_amd64` | `oci_image` based on `ghcr.io/eclipse-autosd/eclipse-autosd-bootc-qemu` (linux/amd64) + ITF bootc layer |
| `:bootc_oci_arm64` | `oci_image` based on `ghcr.io/eclipse-autosd/eclipse-autosd-bootc-qemu` (linux/arm64) + ITF bootc layer |
| `:bootc_oci` | Alias selecting `bootc_oci_arm64` / `bootc_oci_amd64` by CPU |
| `:bootc_disk_x86_64` | Extracted `eclipse-autosd-bootc-qemu-x86_64.qcow2` disk image |
| `:bootc_disk_aarch64` | Extracted `eclipse-autosd-bootc-qemu-aarch64.qcow2` disk image |
| `:bootc_disk` | Alias selecting `bootc_disk_aarch64` / `bootc_disk_x86_64` by CPU |
| `:bootc_oci_archive` | `bootc_oci` packed as a single `bootc_oci_archive.oci` (oci-archive) file |

## EBBR

Defined in `score/os/autosd/image/ebbr/BUILD.bazel`. Generic
[EBBR](https://github.com/ARM-software/ebbr) (UEFI + device tree) image for
aarch64 boards; boot it through a board specific boot disk, see
[UBOOT_IMAGES.md](UBOOT_IMAGES.md). Only aarch64 is supported; the aliases
resolve to `None` on other CPUs.

| Target | Description |
| --- | --- |
| `:bootc_oci_arm64` | `oci_image` based on `ghcr.io/eclipse-autosd/eclipse-autosd-bootc-ebbr` (linux/arm64) + ITF bootc layer |
| `:bootc_oci` | Alias to `bootc_oci_arm64` on aarch64 |
| `:bootc_disk_aarch64` | Extracted `eclipse-autosd-bootc-ebbr-aarch64.img` raw disk image |
| `:bootc_disk` | Alias to `bootc_disk_aarch64` on aarch64 |
| `:bootc_oci_archive` | `bootc_oci` packed as a single `bootc_oci_archive.oci` (oci-archive) file |
