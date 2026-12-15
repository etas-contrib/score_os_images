<!--
SPDX-FileCopyrightText: 2025 Contributors to the Eclipse Foundation
SPDX-License-Identifier: Apache-2.0
-->

# OS Images

OS Images for testing and deliveries

## Images

- [AutoSD Images](./AUTOSD_IMAGES>md):
- [U-Boot Images](./UBOOT_IMAGES.md): Instructions on how to use/flash u-boot and aarch64 images into a board
- [QEMU images](./QEMU_IMAGES.md): Ubuntu x86_64 and EBcLfSA aarch64 images for integration testing.
- [EBcLfSA release images and SDKs](./score/os/ebclfsa_aarch64/README.md#release-images-and-sdks):
  QEMU aarch64 and Raspberry Pi 4B assets built automatically for published releases.

## Examples

See the [examples folder](./examples) for practical examples about how use this repository with a Bazel module.

For adding tar archives to WIC images, see [WIC image editing](./score/common/img_edit/README.md).

## License

[Apache-2](./LICENSE)
