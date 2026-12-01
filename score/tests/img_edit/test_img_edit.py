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

import io
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import unittest

from score.common.img_edit.disk_layout import (
    CHUNK,
    EXT_MAGIC_OFFSET,
    EXT_SUPERBLOCK_OFFSET,
    FILESYSTEM_SIZE,
    GPT_ENTRY_EXTENTS_OFFSET,
    GPT_ENTRY_GUID_SIZE,
    GPT_ENTRY_OFFSET,
    GPT_ENTRY_SIZE,
    GPT_HEADER_ENTRY_FIELDS_OFFSET,
    GPT_HEADER_OFFSET,
    GPT_HEADER_SIGNATURE,
    GPT_PARTITION_TYPE,
    MBR_PARTITION_TABLE_OFFSET,
    MBR_PARTITION_TYPE_OFFSET,
    PARTITION_SECTOR_COUNT,
    PARTITION_START_LBA,
    SECTOR,
)

BASE, EDITED, UNCHANGED, EDITOR, DEBUGFS = [Path(p).absolute() for p in sys.argv[1:]]
sys.argv = sys.argv[:1]
OFFSET = PARTITION_START_LBA * SECTOR
LENGTH = FILESYSTEM_SIZE


class ImageEditTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=os.environ.get("TEST_TMPDIR"))
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def debugfs(self, image, command):
        partition = self.root / "partition"
        with image.open("rb") as disk, partition.open("wb") as out:
            disk.seek(OFFSET)
            out.write(disk.read(LENGTH))
        return subprocess.run(
            [str(DEBUGFS), "-R", command, str(partition)],
            capture_output=True,
            check=True,
        )

    def set_xattr(self, image, path):
        partition = self.root / "partition"
        with image.open("rb") as disk, partition.open("wb") as out:
            disk.seek(OFFSET)
            out.write(disk.read(LENGTH))
        subprocess.run(
            [
                str(DEBUGFS),
                "-w",
                "-R",
                f"ea_set {path} user.test value",
                str(partition),
            ],
            capture_output=True,
            check=True,
        )
        with image.open("r+b") as disk, partition.open("rb") as fs:
            disk.seek(OFFSET)
            shutil.copyfileobj(fs, disk)

    def test_bazel_rule_copies_and_layers_pkg_tar_outputs(self):
        base = BASE.read_bytes()
        edited = EDITED.read_bytes()
        self.assertEqual(UNCHANGED.read_bytes(), base)
        self.assertEqual(edited[:OFFSET], base[:OFFSET])
        self.assertEqual(edited[OFFSET + LENGTH :], base[OFFSET + LENGTH :])
        self.assertEqual(
            self.debugfs(EDITED, "cat /opt/app/config").stdout, b"second content\n"
        )
        self.assertEqual(self.debugfs(EDITED, "cat /etc/shadow").stdout, b"root::1:2\n")
        self.assertNotIn(
            b"second content", self.debugfs(BASE, "cat /opt/app/config").stdout
        )

    def test_symlink_metadata_spaces_and_invalid_archive(self):
        archive = self.root / "payload.tar"
        with tarfile.open(archive, "w") as tar:
            file = tarfile.TarInfo("space dir/value")
            file.mode, file.uid, file.gid = 0o640, 12, 34
            file.size = 7
            tar.addfile(file, io.BytesIO(b"payload"))
            link = tarfile.TarInfo("space dir/link")
            link.type = tarfile.SYMTYPE
            link.linkname = "value"
            tar.addfile(link)
            long_link = tarfile.TarInfo("space dir/long link")
            long_link.type = tarfile.SYMTYPE
            long_link.linkname = "a" * 100
            tar.addfile(long_link)
            existing_alias = tarfile.TarInfo("alias/from-existing")
            existing_alias.size = 3
            tar.addfile(existing_alias, io.BytesIO(b"old"))
            new_link = tarfile.TarInfo("newlink")
            new_link.type = tarfile.SYMTYPE
            new_link.linkname = "real"
            tar.addfile(new_link)
            new_alias = tarfile.TarInfo("newlink/from-new")
            new_alias.size = 3
            tar.addfile(new_alias, io.BytesIO(b"new"))
        output = self.root / "output.wic"
        result = subprocess.run(
            [
                str(EDITOR),
                str(BASE),
                str(output),
                str(DEBUGFS),
                str(archive),
            ],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        stat = self.debugfs(output, 'stat "/space dir/value"').stdout
        self.assertIn(b"Mode:  0640", stat)
        self.assertRegex(stat, rb"User:\s+12\s+Group:\s+34")
        self.assertEqual(
            self.debugfs(output, 'cat "/space dir/value"').stdout, b"payload"
        )
        self.assertIn(
            b'Fast link dest: "value"',
            self.debugfs(output, 'stat "/space dir/link"').stdout,
        )
        self.assertIn(
            b"Size: 100", self.debugfs(output, 'stat "/space dir/long link"').stdout
        )
        self.assertEqual(self.debugfs(output, "cat /real/from-existing").stdout, b"old")
        self.assertEqual(self.debugfs(output, "cat /real/from-new").stdout, b"new")
        self.assertIn(
            b'Fast link dest: "/real"', self.debugfs(output, "stat /alias").stdout
        )

        with tarfile.open(archive, "w") as tar:
            entry = tarfile.TarInfo("../outside")
            tar.addfile(entry, io.BytesIO())
        result = subprocess.run(
            [
                str(EDITOR),
                str(BASE),
                str(output),
                str(DEBUGFS),
                str(archive),
            ],
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unsafe archive path", result.stderr)

    def test_xattrs_on_archive_entries_are_rejected(self):
        archive = self.root / "xattr.tar"
        with tarfile.open(archive, "w", format=tarfile.PAX_FORMAT) as tar:
            entry = tarfile.TarInfo("xattr-file")
            entry.size = 3
            entry.pax_headers = {"SCHILY.xattr.security.capability": "capability"}
            tar.addfile(entry, io.BytesIO(b"new"))
        result = subprocess.run(
            [
                str(EDITOR),
                str(BASE),
                str(self.root / "xattr-output.wic"),
                str(DEBUGFS),
                str(archive),
            ],
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("archive entry has extended attributes", result.stderr)

    def test_xattr_directories_are_kept_but_files_and_symlinks_cannot_be_replaced(
        self,
    ):
        image = self.root / "xattr-base.wic"
        shutil.copyfile(BASE, image)
        self.set_xattr(image, "/etc")
        archive = self.root / "directory-child.tar"
        with tarfile.open(archive, "w") as tar:
            entry = tarfile.TarInfo("etc/child")
            entry.size = 3
            tar.addfile(entry, io.BytesIO(b"new"))
        output = self.root / "directory-child-output.wic"
        result = subprocess.run(
            [str(EDITOR), str(image), str(output), str(DEBUGFS), str(archive)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(b"user.test", self.debugfs(output, "ea_list /etc").stdout)
        self.assertEqual(self.debugfs(output, "cat /etc/child").stdout, b"new")

        self.set_xattr(image, "/etc/shadow")
        self.set_xattr(image, "/alias")
        for path, entry_type in (("etc/shadow", "file"), ("alias", "symlink")):
            with self.subTest(path=path):
                replacement = self.root / f"{entry_type}-replacement.tar"
                with tarfile.open(replacement, "w") as tar:
                    entry = tarfile.TarInfo(path)
                    if entry_type == "file":
                        entry.size = 3
                        tar.addfile(entry, io.BytesIO(b"new"))
                    else:
                        entry.type = tarfile.SYMTYPE
                        entry.linkname = "real"
                        tar.addfile(entry)
                result = subprocess.run(
                    [
                        str(EDITOR),
                        str(image),
                        str(self.root / f"{entry_type}-replacement-output.wic"),
                        str(DEBUGFS),
                        str(replacement),
                    ],
                    capture_output=True,
                    text=True,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(
                    "cannot replace entry with extended attributes", result.stderr
                )

    def test_gpt_partition_and_missing_filesystem(self):
        image = self.root / "gpt.wic"
        data = bytearray(BASE.read_bytes())
        GPT_ENTRY_END_OFFSET = GPT_ENTRY_OFFSET + GPT_ENTRY_SIZE
        data[MBR_PARTITION_TABLE_OFFSET + MBR_PARTITION_TYPE_OFFSET] = (
            GPT_PARTITION_TYPE
        )
        header = bytearray(SECTOR)
        header[: len(GPT_HEADER_SIGNATURE)] = GPT_HEADER_SIGNATURE
        struct.pack_into(
            "<QII",
            header,
            GPT_HEADER_ENTRY_FIELDS_OFFSET,
            2,
            2,
            GPT_ENTRY_SIZE,
        )
        data[GPT_HEADER_OFFSET:GPT_ENTRY_OFFSET] = header
        entry = bytearray(GPT_ENTRY_SIZE)
        entry[:GPT_ENTRY_GUID_SIZE] = bytes([1]) * GPT_ENTRY_GUID_SIZE
        struct.pack_into(
            "<QQ",
            entry,
            GPT_ENTRY_EXTENTS_OFFSET,
            PARTITION_START_LBA,
            PARTITION_START_LBA + PARTITION_SECTOR_COUNT - 1,
        )
        data[GPT_ENTRY_OFFSET:GPT_ENTRY_END_OFFSET] = entry
        struct.pack_into("<QQ", entry, GPT_ENTRY_EXTENTS_OFFSET, 34, 34)
        data[GPT_ENTRY_END_OFFSET : GPT_ENTRY_END_OFFSET + GPT_ENTRY_SIZE] = entry
        image.write_bytes(data)
        archive = self.root / "empty.tar"
        with tarfile.open(archive, "w") as tar:
            entry = tarfile.TarInfo("gpt-file")
            entry.size = 3
            tar.addfile(entry, io.BytesIO(b"gpt"))
        output = self.root / "result.wic"
        command = [
            str(EDITOR),
            str(image),
            str(output),
            str(DEBUGFS),
            str(archive),
        ]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(image.read_bytes()[:OFFSET], output.read_bytes()[:OFFSET])
        self.assertEqual(self.debugfs(output, "cat /gpt-file").stdout, b"gpt")
        data[
            OFFSET + EXT_SUPERBLOCK_OFFSET + EXT_MAGIC_OFFSET : OFFSET
            + EXT_SUPERBLOCK_OFFSET
            + EXT_MAGIC_OFFSET
            + 2
        ] = b"\0\0"
        image.write_bytes(data)
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no ext4 partition", result.stderr)

    def test_insufficient_space_fails_without_changing_base(self):
        archive = self.root / "large.tar"
        with tarfile.open(archive, "w") as tar:
            data = b"x" * (LENGTH + CHUNK)
            entry = tarfile.TarInfo("too-large")
            entry.size = len(data)
            tar.addfile(entry, io.BytesIO(data))
        before = BASE.read_bytes()
        result = subprocess.run(
            [
                str(EDITOR),
                str(BASE),
                str(self.root / "out.wic"),
                str(DEBUGFS),
                str(archive),
            ],
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("img_edit:", result.stderr)
        self.assertEqual(BASE.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
