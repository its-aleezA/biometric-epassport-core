// Vitis bare-metal driver for crypto_top (AXI4-Lite). Set CRYPTO_BASE from your address editor.
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include "xil_io.h"
#include "sleep.h"

#define CRYPTO_BASE  0x43C00000u      // <-- from Vivado Address Editor
#define REG_CTRL     0x00
#define REG_STATUS   0x04
#define REG_LASTB    0x08   // valid bytes in final block (0..16)
#define REG_KEY(i)   (0x10 + 4*(i))
#define REG_BLK(i)   (0x20 + 4*(i))
#define REG_RES(i)   (0x30 + 4*(i))

#define CTRL_START 0x1
#define CTRL_PUSH  0x2
#define CTRL_LAST  0x4
#define CTRL_KEYLD 0x8
#define ST_BUSY 0x1
#define ST_DONE 0x2
#define ST_ERR  0x4
#define ST_NEED 0x8
#define ST_KEYR 0x10

static inline void wr(uint32_t o, uint32_t v){ Xil_Out32(CRYPTO_BASE+o, v); }
static inline uint32_t rd(uint32_t o){ return Xil_In32(CRYPTO_BASE+o); }

static int wait_status(uint32_t mask, uint32_t timeout_us){
    while (timeout_us--) { uint32_t s = rd(REG_STATUS); if (s & mask) return 0; usleep(1); }
    return -1;
}
static int load_key(const uint8_t key[16]){
    for (int i=0;i<4;i++)
        wr(REG_KEY(i), (key[4*i]<<24)|(key[4*i+1]<<16)|(key[4*i+2]<<8)|key[4*i+3]);
    wr(REG_CTRL, CTRL_KEYLD);
    return wait_status(ST_KEYR, 1000);
}
// Encrypts SHA-256(msg) as two AES blocks; out = 32 bytes (ct1||ct2), big-endian word order.
static int crypto_run(const uint8_t *msg, uint64_t len, uint8_t out[32]){
    // SHA core counts message length itself; just tell it how many bytes the last block holds.
    uint32_t lastb = (len == 0) ? 0 : (uint32_t)(((len-1) % 16) + 1);
    wr(REG_LASTB, lastb);
    wr(REG_CTRL, CTRL_START);
    uint64_t off = 0;
    do {
        if (wait_status(ST_NEED|ST_ERR, 1000)) return -1;
        if (rd(REG_STATUS) & ST_ERR) return -2;
        uint8_t b[16] = {0};
        uint64_t n = (len-off > 16) ? 16 : (len-off);
        memcpy(b, msg+off, n);
        for (int i=0;i<4;i++) wr(REG_BLK(i), (b[4*i]<<24)|(b[4*i+1]<<16)|(b[4*i+2]<<8)|b[4*i+3]);
        off += n;
        wr(REG_CTRL, CTRL_PUSH | ((off >= len) ? CTRL_LAST : 0));
        // NOTE: CTRL write also latches 'last'; it is sampled together with push.
    } while (off < len);
    if (wait_status(ST_DONE|ST_ERR, 100000)) return -3;
    if (rd(REG_STATUS) & ST_ERR) return -4;
    for (int i=0;i<8;i++){ uint32_t w = rd(REG_RES(i));
        out[4*i]=w>>24; out[4*i+1]=w>>16; out[4*i+2]=w>>8; out[4*i+3]=w; }
    return 0;
}
int main(void){
    const uint8_t key[16] = {0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15}; // demo key only
    const char *msg = "abc"; uint8_t out[32];
    if (load_key(key)) { printf("key load failed\r\n"); return -1; }
    int rc = crypto_run((const uint8_t*)msg, strlen(msg), out);
    printf("rc=%d\r\nct = ", rc);
    for (int i=0;i<32;i++) printf("%02x", out[i]);
    printf("\r\n");   // compare with Python: AES128-ECB(key, sha256(msg)) -- see ref_check.py
    return rc;
}
