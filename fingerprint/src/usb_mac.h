// SPDX-License-Identifier: MIT
#pragma once
#include "rtfp.h"
#include <stdatomic.h>
typedef struct { void *usb; uint8_t rx, tx; atomic_bool *stop; int error; } usb_reader;
// where = 0: find the built-in reader and report its address. Otherwise only this address is accepted
fp_rc usb_open(usb_reader *u, fp_io *io, uint32_t *where, atomic_bool *stop);
void usb_close(usb_reader *u);
