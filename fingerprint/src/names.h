// SPDX-License-Identifier: MIT
#pragma once
#define FP_SERVICE "org.medionhack.fpd"
#define FP_AGENT "org.medionhack.fpunlock"
#define FP_APP "/Library/MedionFingerprint/MedionUnlock.app/Contents/MacOS/MedionUnlock"
#define FP_TOOL "/Library/MedionFingerprint/medion-fp"
// Requests of the unlock helper: "op" = unlock | seal | unlocked | report. Answer: "result" (fp_rc or one of these)
enum { R_OFF = 100, R_PAUSED, R_NOTLOCKED, R_BADBOX, R_BADPASSWORD };
