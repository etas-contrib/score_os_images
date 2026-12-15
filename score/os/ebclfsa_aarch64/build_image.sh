#!/bin/bash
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

set -euo pipefail

machine=ebcl-qemuarm64
release=false
qemu_config_template=""
test_package_names=()

usage() {
    echo "Usage: $0 [--test-package NAME] [--qemu-config-template FILE] [--release MACHINE] TOOLKIT_SOURCE_DIR KAS_CONFIG OUTPUT_DIR META_SCORE_DIR [PACKAGE_DEB ...]" >&2
    return 1
}

while [[ ${1:-} == --* ]]; do
    case "$1" in
        --test-package)
            if [[ $# -lt 2 ]]; then
                usage
            fi
            test_package_names+=("$2")
            shift 2
            ;;
        --qemu-config-template)
            if [[ $# -lt 2 || -n "$qemu_config_template" ]]; then
                usage
            fi
            qemu_config_template=$2
            shift 2
            ;;
        --release)
            if [[ "$release" == true || $# -lt 2 ]]; then
                usage
            fi
            machine=$2
            case "$machine" in
                ebcl-qemuarm64|rpi4b) ;;
                *)
                    echo "Error: unsupported release machine: $machine" >&2
                    exit 1
                    ;;
            esac
            release=true
            shift 2
            ;;
        *)
            echo "Error: unknown option: $1" >&2
            exit 1
            ;;
    esac
done

if [[ $# -lt 4 ]]; then
    usage
fi
if [[ "$release" == true && ${#test_package_names[@]} -gt 0 ]]; then
    echo "Error: test packages cannot be installed in a release build" >&2
    exit 1
fi
for name in "${test_package_names[@]}"; do
    if [[ ! "$name" =~ ^[a-z0-9][a-z0-9+.-]+$ ]]; then
        echo "Error: invalid test package name: $name" >&2
        exit 1
    fi
done

for tool in docker realpath dpkg-deb; do
    if ! command -v "$tool" >/dev/null; then
        echo "Error: required image build tool is missing: $tool" >&2
        exit 1
    fi
done
docker info >/dev/null

toolkit=$(realpath "$1")
config=$(realpath "$2")
output=$(realpath "$3")
meta_score_dir=$(realpath "$4")
if [[ -n "$qemu_config_template" ]]; then
    if [[ ! -f "$qemu_config_template" ]]; then
        echo "Error: QEMU configuration template is missing: $qemu_config_template" >&2
        exit 1
    fi
    qemu_config_template=$(realpath "$qemu_config_template")
fi
if [[ "$release" == true && "$machine" == ebcl-qemuarm64 && -z "$qemu_config_template" ]]; then
    echo "Error: QEMU configuration template is required for the ebcl-qemuarm64 release" >&2
    exit 1
fi
if [[ ! -d "$meta_score_dir" ]]; then
    echo "Error: meta-score directory is missing: $meta_score_dir" >&2
    exit 1
fi
shift 4
# Keep the workspace on the same filesystem visible to the Docker daemon.
work=$(mktemp -d "$output/kas-work.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

cp -R "$toolkit/kas" "$toolkit/layers" "$toolkit/.devcontainer" "$work/"
cp -R "$meta_score_dir" "$work/meta-score"
chmod -R u+rwX "$work/meta-score"
if [[ "$release" == true && "$machine" == ebcl-qemuarm64 ]]; then
    cp "$qemu_config_template" "$work/qemu_config.template.json"
fi
cp "$config" "$work/kas/score.yml"
package_names=()
for deb in "$@"; do
    name=$(dpkg-deb --field "$deb" Package)
    if [[ ! "$name" =~ ^[a-z0-9][a-z0-9+.-]+$ ]]; then
        echo "Error: invalid Debian package name in $deb: $name" >&2
        exit 1
    fi
    recipe="$work/meta-score/recipes-score/$name"
    if [[ -e "$recipe" ]]; then
        echo "Error: duplicate package or existing recipe for: $name" >&2
        exit 1
    fi
    mkdir -p "$recipe/files"
    cp -- "$deb" "$recipe/files/$name.deb"
    cat > "$recipe/${name}_1.0.bb" <<EOF
SUMMARY = "Bazel-built Debian package $name"
LICENSE = "CLOSED"

inherit dpkg-prebuilt

SRC_URI = "file://$name.deb"
COMPATIBLE_MACHINE = "$machine"
EOF
    package_names+=("$name")
done
cat > "$work/kas/score-packages.yml" <<EOF
header:
  version: 18

local_conf_header:
  score_packages: |
    IMAGE_INSTALL:append = " ${package_names[*]} ${test_package_names[*]}"
EOF

cat > "$work/kas/score-target.yml" <<EOF
header:
  version: 18
machine: "$machine"
target:
  - "score-image"
EOF
if [[ "$release" == true ]]; then
    echo '  - "score-image-sdk"' >> "$work/kas/score-target.yml"
fi
if [[ "$machine" == rpi4b ]]; then
    cat > "$work/kas/score-bsp.yml" <<EOF
header:
  version: 18
  includes:
    - "kas/machines/public/rpi4b.yml"
EOF
else
    cat > "$work/kas/score-bsp.yml" <<EOF
header:
  version: 18
EOF
fi

# Match the toolkit's v18 container, pinned independently of its mutable tag.
container=ghcr.io/elektrobit/eb-corbos-toolkit-devcontainer-amd64@sha256:10f487469c03fb2b5be1c804ec0b0c911d3903a9dd9a8fcbb8b8f401d43b158c
# The image is public. Avoid host credential helpers, which may be unavailable
# when this local Bazel action runs inside a dev container.
mkdir "$work/.docker"
DOCKER_CONFIG="$work/.docker" docker run --rm --init --privileged --user root \
    --mount "type=bind,src=$work,dst=/workspace" \
    --workdir /workspace "$container" \
    bash -euo pipefail -c '
        uid=$1
        gid=$2
        if ! getent group "$gid" >/dev/null; then
            groupmod -g "$gid" developer
        fi
        usermod -u "$uid" -g "$gid" developer
        cleanup() {
            status=$?
            # BitBake may remove its socket and lock while chown traverses the
            # workspace. Cleanup must not turn a successful build into a failure.
            chown -R "$uid:$gid" /workspace || :
            exit "$status"
        }
        trap cleanup EXIT
        if [[ ! -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]]; then
            mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
            update-binfmts --import /workspace/.devcontainer/binfmt-config/qemu-aarch64
        fi
        # KAS resolves includes relative to the enclosing Git repository.
        runuser -u developer -- git init --quiet /workspace
        # The release checkout already includes the patched Isar tree; its internal
        # patch sources are not shipped.
        runuser -u developer -- kas build \
            --skip repos_checkout --skip repos_apply_patches \
            kas/references/public.yml:kas/score-bsp.yml:kas/score.yml:kas/score-packages.yml:kas/score-target.yml
    ' bash "$(id -u)" "$(id -g)"

deploy="$work/build/tmp/deploy/images/$machine"
image="score-image-trixie-ebclfsa-$machine"
sdk="score-image-sdk-trixie-ebclfsa-$machine"
artifacts=("$image.wic" "$image-vmlinux" "$image-ssh-target-key")
if [[ "$release" == true ]]; then
    artifacts+=("$image.spdx.json" "$sdk.tar.gz" "$sdk.spdx.json")
fi
for artifact in "${artifacts[@]}"; do
    if [[ ! -f "$deploy/$artifact" ]]; then
        echo "Error: KAS did not produce the expected artifact: $deploy/$artifact" >&2
        exit 1
    fi
    if [[ "$release" == false ]]; then
        cp --sparse=always -L "$deploy/$artifact" "$output/$artifact"
    fi
done

if [[ "$release" == true ]]; then
    # The disk image contains development SSH server host keys.
    archive_members=("$image.wic" "$image-vmlinux" "$image.spdx.json" "$image-ssh-target-key")
    if [[ "$machine" == ebcl-qemuarm64 ]]; then
        archive_members+=(-C "$work" qemu_config.template.json)
    fi
    tar --sparse -czf "$output/$image.tar.gz" -C "$deploy" \
        "${archive_members[@]}"
    cp -L "$deploy/$sdk.tar.gz" "$deploy/$sdk.spdx.json" "$output/"
    (
        cd "$output"
        sha256sum "$image.tar.gz" "$sdk.tar.gz" "$sdk.spdx.json" > "$image.sha256"
    )
fi
