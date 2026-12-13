#include <assert.h>
#include <math.h>
#include <stdio.h>
#include "nal_drop.h"
#include "rate_queue.h"

static void check_nals(void)
{
    uint8_t config[23] = {1};
    config[4] = 0xff;
    assert(nal_length_size(false, config, 7) == 4);
    assert(!nal_length_size(false, config, 6));
    config[4] = 0xfe;
    assert(!nal_length_size(false, config, 7));
    assert(!nal_length_size(true, config, sizeof(config)));
    config[21] = 0x0f;
    assert(nal_length_size(true, config, sizeof(config)) == 4);
    config[21] = 0x17; // higher temporal sub-layer might reference TRAIL_N
    assert(!nal_length_size(true, config, sizeof(config)));

    uint8_t hevc[] = {0, 0, 0, 3, 0, 1, 0x80, 0, 0, 0, 3, 0, 1, 1};
    assert(disposable_nals(true, 4, hevc, sizeof(hevc)));
    for (size_t n = 0; n < sizeof(hevc); n++) {
        if (n != 7) // exactly one complete NAL
            assert(!disposable_nals(true, 4, hevc, n));
    }
    for (int h = 1; h < 256; h++) {
        hevc[11] = h; // reference, IRAP, metadata, invalid or different layer
        assert(!disposable_nals(true, 4, hevc, sizeof(hevc)));
    }
    hevc[11] = 0;
    hevc[12] = 2;
    assert(!disposable_nals(true, 4, hevc, sizeof(hevc)));
    hevc[12] = 1;
    hevc[13] = 0x80; // second picture in the packet
    assert(!disposable_nals(true, 4, hevc, sizeof(hevc)));
    hevc[0] = 0xff;
    assert(!disposable_nals(true, 4, hevc, sizeof(hevc)));

    uint8_t avc[] = {0, 2, 9, 0x10, 0, 2, 1, 0x80, 0, 2, 1, 0x40};
    assert(!disposable_nals(false, 2, avc, 4)); // delimiter only
    assert(disposable_nals(false, 2, avc, sizeof(avc)));
    for (int h = 0; h < 256; h++) {
        avc[10] = h;
        assert(disposable_nals(false, 2, avc, sizeof(avc)) == (h == 1));
    }
    uint8_t annex_b[] = {0, 0, 0, 1, 1, 0x80};
    assert(!disposable_nals(false, 4, annex_b, sizeof(annex_b)));
    assert(!disposable_nals(false, 0, annex_b, sizeof(annex_b)));
}

static void check_clock(void)
{
    struct rate_queue q = {0};
    rate_append(&q, 1, 0.120);
    rate_append(&q, 3, 0.020);
    rate_append(&q, 3, 0.020);
    assert(q.count == 2);
    // 40 ms new 3x PCM + 80 ms old 1x PCM, not 120 ms * 3.
    assert(fabs(rate_convert(&q, 0.120, true) - 0.200) < 1e-9);
    assert(fabs(rate_convert(&q, 0.200, false) - 0.120) < 1e-9);
    rate_append(&q, 1, 0.030); // release before the first boundary drained
    assert(fabs(rate_convert(&q, 0.100, true) - 0.180) < 1e-9);
    for (int i = 0; i < 50; i++) {
        rate_append(&q, i % 2 ? 1 : 3, 0.010);
        for (int j = -5; j <= 200; j++) {
            double wall = j * 0.001;
            double media = rate_convert(&q, wall, true);
            assert(fabs(rate_convert(&q, media, false) - wall) < 1e-9);
        }
    }
    assert(q.count == 8);
}

int main(void)
{
    check_nals();
    check_clock();
    puts("AVC/HEVC and mixed-rate PCM checks passed");
}
