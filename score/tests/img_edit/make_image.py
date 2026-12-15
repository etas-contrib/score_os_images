#!/usr/bin/env python3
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

import os
import struct
import subprocess
import sys
import tempfile

from score.common.img_edit.disk_layout import (
    CHUNK,
    FILESYSTEM_SIZE,
    MBR_LINUX_PARTITION_TYPE,
    MBR_PARTITION_START_OFFSET,
    MBR_PARTITION_TABLE_OFFSET,
    MBR_PARTITION_TYPE_OFFSET,
    MBR_SIGNATURE,
    MBR_SIGNATURE_OFFSET,
    PARTITION_SECTOR_COUNT,
    PARTITION_START_LBA,
    SECTOR,
)


def main(output, debugfs, mke2fs):
    with tempfile.TemporaryDirectory() as work:
        partition = os.path.join(work, "partition")
        with open(partition, "wb") as file:
            file.truncate(FILESYSTEM_SIZE)
        subprocess.run([mke2fs, "-q", "-F", partition], check=True)
        shadow = os.path.join(work, "shadow")
        with open(shadow, "wb") as file:
            file.write(b"root::1:2\n")
        subprocess.run(
            [debugfs, "-w", "-R", "mkdir /etc", partition],
            check=True,
            capture_output=True,
        )
        subprocess.run(
            [debugfs, "-w", "-R", f"write {shadow} /etc/shadow", partition],
            check=True,
            capture_output=True,
        )
        for command in ("mkdir /real", "symlink /alias /real"):
            subprocess.run(
                [debugfs, "-w", "-R", command, partition],
                check=True,
                capture_output=True,
            )
        mbr = bytearray(SECTOR)
        mbr[MBR_PARTITION_TABLE_OFFSET + MBR_PARTITION_TYPE_OFFSET] = (
            MBR_LINUX_PARTITION_TYPE
        )
        struct.pack_into(
            "<II",
            mbr,
            MBR_PARTITION_START_OFFSET,
            PARTITION_START_LBA,
            PARTITION_SECTOR_COUNT,
        )
        mbr[MBR_SIGNATURE_OFFSET : MBR_SIGNATURE_OFFSET + 2] = MBR_SIGNATURE
        with open(output, "wb") as disk, open(partition, "rb") as fs:
            disk.write(mbr)
            disk.seek(PARTITION_START_LBA * SECTOR)
            while data := fs.read(CHUNK):
                disk.write(data)
            disk.write(b"unchanged-trailer")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3])
