// SPDX-License-Identifier: MIT
// AES-256-CBC, then HMAC-SHA256 over everything. The size is always the same, so it does not tell the length of the password.
#define __STDC_WANT_LIB_EXT1__ 1
#include "store.h"
#include <string.h>
#ifdef __APPLE__
#include <CommonCrypto/CommonCrypto.h>
#include <CommonCrypto/CommonRandom.h>
static void mac(const uint8_t *k, const void *d, size_t n, uint8_t out[32]) { CCHmac(kCCHmacAlgSHA256, k, 32, d, n, out); }
static bool aes(bool enc, const uint8_t *k, const uint8_t *iv, const uint8_t *in, uint8_t *out, size_t n) {
    size_t m = 0;
    return CCCrypt(enc ? kCCEncrypt : kCCDecrypt, kCCAlgorithmAES, 0, k, 32, iv, in, n, out, n, &m) == kCCSuccess && m == n;
}
bool random_bytes(void *p, size_t n) { return CCRandomGenerateBytes(p, n) == kCCSuccess; }
void wipe(void *p, size_t n) { memset_s(p, n, 0, n); }
#else   // host tests
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
static void mac(const uint8_t *k, const void *d, size_t n, uint8_t out[32]) { HMAC(EVP_sha256(), k, 32, d, n, out, NULL); }
static bool aes(bool enc, const uint8_t *k, const uint8_t *iv, const uint8_t *in, uint8_t *out, size_t n) {
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    int a = 0, b = 0;
    bool ok = c && EVP_CipherInit_ex(c, EVP_aes_256_cbc(), NULL, k, iv, enc) && EVP_CIPHER_CTX_set_padding(c, 0) &&
              EVP_CipherUpdate(c, out, &a, in, (int)n) && EVP_CipherFinal_ex(c, out + a, &b) && (size_t)(a + b) == n;
    EVP_CIPHER_CTX_free(c);
    return ok;
}
bool random_bytes(void *p, size_t n) { return RAND_bytes(p, (int)n) == 1; }
void wipe(void *p, size_t n) { explicit_bzero(p, n); }
#endif

enum { HEAD = 8, IV = 16, BODY = 272 };
static void head(uint8_t *b, uid_t uid) { memcpy(b, "MFP1", 4); for (int i = 0; i < 4; i++) b[4 + i] = (uint8_t)(uid >> 8 * i); }

bool seal_close(const uint8_t key[SEAL_KEY], uid_t uid, const uint8_t *pw, size_t n, uint8_t box[SEAL_BOX]) {
    uint8_t plain[BODY] = { 0 }, ke[32], km[32];
    if (!n || n > SEAL_PW) return false;
    plain[0] = (uint8_t)n;
    memcpy(plain + 1, pw, n);
    head(box, uid);
    mac(key, "encrypt", 7, ke); mac(key, "check", 5, km);
    bool ok = random_bytes(box + HEAD, IV) && aes(true, ke, box + HEAD, plain, box + HEAD + IV, BODY);
    if (ok) mac(km, box, HEAD + IV + BODY, box + HEAD + IV + BODY);
    wipe(plain, sizeof plain); wipe(ke, 32); wipe(km, 32);
    return ok;
}
bool seal_open(const uint8_t key[SEAL_KEY], uid_t uid, const uint8_t *box, size_t n, uint8_t pw[SEAL_PW + 1], size_t *len) {
    uint8_t plain[BODY], ke[32], km[32], m[32], h[HEAD], diff = 0;
    *len = 0;
    if (!box || n != SEAL_BOX) return false;
    head(h, uid);
    mac(key, "encrypt", 7, ke); mac(key, "check", 5, km);
    mac(km, box, HEAD + IV + BODY, m);
    for (int i = 0; i < 32; i++) diff |= m[i] ^ box[HEAD + IV + BODY + i];
    for (int i = 0; i < HEAD; i++) diff |= h[i] ^ box[i];
    bool ok = !diff && aes(false, ke, box + HEAD, box + HEAD + IV, plain, BODY) && plain[0];
    if (ok) { *len = plain[0]; memcpy(pw, plain + 1, *len); pw[*len] = 0; }
    wipe(plain, sizeof plain); wipe(ke, 32); wipe(km, 32);
    return ok;
}
