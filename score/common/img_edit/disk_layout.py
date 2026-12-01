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

"""Disk layout offsets and signatures shared by the editor and its tests."""

SECTOR = 512
CHUNK = 1024 * 1024

MBR_PARTITION_TABLE_OFFSET = 446
MBR_PARTITION_ENTRY_SIZE = 16
MBR_PARTITION_TYPE_OFFSET = 4
MBR_PARTITION_START_OFFSET = 454
MBR_PARTITION_EXTENTS_OFFSET = 8
MBR_PARTITION_ENTRY_COUNT = 4
MBR_SIGNATURE_OFFSET = 510
MBR_SIGNATURE = b"\x55\xaa"
MBR_LINUX_PARTITION_TYPE = 0x83
MBR_EXTENDED_PARTITION_TYPES = (0x05, 0x0F, 0x85)
GPT_PARTITION_TYPE = 0xEE

GPT_HEADER_OFFSET = SECTOR
GPT_HEADER_SIGNATURE = b"EFI PART"
GPT_HEADER_ENTRY_FIELDS_OFFSET = 72
GPT_ENTRY_OFFSET = 1024
GPT_ENTRY_SIZE = 128
GPT_ENTRY_GUID_SIZE = 16
GPT_ENTRY_EXTENTS_OFFSET = 32

GPT_MIN_ENTRY_SIZE = 128
GPT_MAX_ENTRY_SIZE = 4096
GPT_MAX_ENTRY_COUNT = 16384

EXT_SUPERBLOCK_OFFSET = 1024
EXT_MAGIC_OFFSET = 56
EXT_MAGIC = b"\x53\xef"
EXT_SUPERBLOCK_MIN_SIZE = 1024 + 58

PARTITION_START_LBA = 2048
PARTITION_SECTOR_COUNT = 32768
PARTITION_OFFSET = PARTITION_START_LBA * SECTOR
FILESYSTEM_SIZE = 16 * 1024 * 1024
