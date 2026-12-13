#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "av1_drop.h"

int main(void)
{
    // NVENC 4K60, seven order_hint bits. Frame prefixes only; no tile data
    // is needed to exercise the pre-submit decision.
    const uint8_t seq[] = {0x0a, 12, 0, 0, 0, 0x6a, 0xef, 0xbf, 0xe1,
                           0xbc, 2, 0x19, 0x80, 0x40};
    const uint8_t inter[] = {0x32, 4, 0x30, 0, 0, 0};
    const uint8_t hidden[] = {0x32, 4, 0x20, 0, 0, 0x40, 0x32, 4, 0x30, 0, 0, 0};
    const uint8_t existing[] = {0x1a, 1, 0x88};
    const uint8_t metadata[] = {0x2a, 1, 1, 0x32, 4, 0x30, 0, 0, 0};
    const uint8_t overflow[] = {0x32, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 1};
    struct av1_drop s = {0};
#define KEEP(packet) assert(av1_keep(&s, packet, sizeof(packet), true) == sizeof(packet))
    KEEP(inter);
    KEEP(seq);
    assert(s.valid && s.seq.order_hint_n_bits == 7);
    assert(av1_keep(&s, inter, sizeof(inter), false) == sizeof(inter));
    assert(av1_keep(&s, inter, sizeof(inter), true) == 0);
    assert(av1_keep(&s, hidden, sizeof(hidden), true) == 6);
    uint8_t split[] = {0x1a, 4, 0x20, 0, 0, 1, 0x22, 1, 0,
                       0x1a, 4, 0x30, 0, 0, 0, 0x22, 1, 0};
    assert(av1_keep(&s, split, sizeof(split), true) == 9);
    for (size_t n = 0; n < sizeof(split); n++)
        assert(av1_keep(&s, split, n, true) == n);
    split[17] = 0x80;
    KEEP(split);
    split[0] |= 4;
    KEEP(split);
    KEEP(existing);
    KEEP(metadata);
    KEEP(overflow);
    for (size_t n = 0; n < sizeof(hidden); n++)
        assert(av1_keep(&s, hidden, n, true) == n);
    uint8_t ref[sizeof(inter)];
    for (int bit = 17; bit < 25; bit++) {
        memcpy(ref, inter, sizeof(ref));
        ref[2 + bit / 8] |= 0x80 >> (bit % 8);
        KEEP(ref);
    }
    for (int i = 0; i < 256; i++) {
        memcpy(ref, inter, sizeof(ref));
        ref[2] = i;
        if ((i & 0xf8) != 0x30)
            KEEP(ref);
    }
    s.seq.screen_content_tools = s.seq.force_integer_mv = DAV1D_ADAPTIVE;
    const uint8_t adaptive[] = {0x32, 4, 0x32, 0, 0, 0x20};
    KEEP(adaptive); // refresh bit 26, not bit 24
    const uint8_t invalid[] = {0x0a, 0};
    KEEP(invalid);
    assert(!s.valid);
    KEEP(inter);
    puts("AV1 early-drop checks passed");
}
