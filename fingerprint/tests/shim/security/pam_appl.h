#pragma once
typedef struct { const char *user, *host; } pam_handle_t;
enum { PAM_SUCCESS = 0, PAM_RHOST = 4, PAM_IGNORE = 25 };
int pam_get_item(const pam_handle_t *, int, const void **);
int pam_get_user(pam_handle_t *, const char **, const char *);
#define POSIX_SPAWN_CLOEXEC_DEFAULT 0
