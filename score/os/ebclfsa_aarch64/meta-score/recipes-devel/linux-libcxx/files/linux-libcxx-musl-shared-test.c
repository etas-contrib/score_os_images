/********************************************************************************
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 *
 * See the NOTICE file(s) distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This program and the accompanying materials are made available under the
 * terms of the Apache License Version 2.0 which is available at
 * https://www.apache.org/licenses/LICENSE-2.0
 *
 * SPDX-License-Identifier: Apache-2.0
 ********************************************************************************/

#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void) {
    static const char result[] = "shared musl runtime\n";
    char *allocation = malloc(64);
    if (allocation == NULL) {
        return 1;
    }
    memset(allocation, 0, 64);
    free(allocation);

    return write(STDOUT_FILENO, result, sizeof(result) - 1) ==
                   (ssize_t)(sizeof(result) - 1)
               ? 0
               : 1;
}
