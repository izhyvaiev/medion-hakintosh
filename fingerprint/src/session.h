// SPDX-License-Identifier: MIT
#pragma once
#include <stdbool.h>
#include <sys/types.h>
typedef enum { SE_OTHER = 0, SE_DESKTOP, SE_LOCKED } se_state;
// State of the screen session of this user. asid 0 = any, otherwise the caller must belong to exactly this session.
// secure_pid > 0: this process must own the password field at the moment.
se_state se_console(uid_t uid, int asid, pid_t secure_pid);
int se_my_asid(void);
