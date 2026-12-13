#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// MP4/DASH access units are length-prefixed. Never guess the layout from
// payload bytes (a 4-byte length can look exactly like an Annex B start code).
static int nal_length_size(bool hevc, const uint8_t *config, size_t size)
{
    if (!config || size < (hevc ? 23 : 7) || config[0] != 1)
        return 0;
    // TRAIL_N can still be referenced by higher temporal sub-layers. Only
    // accept hvcC declaring a single temporal layer, not 0 (= unknown).
    if (hevc && ((config[21] >> 3) & 7) != 1)
        return 0;
    int width = 1 + (config[hevc ? 21 : 4] & 3);
    return width == 3 ? 0 : width;
}

static bool disposable_nals(bool hevc, int width, const uint8_t *data, size_t size)
{
    if (width != 1 && width != 2 && width != 4)
        return false;
    bool slice = false;
    while (size) {
        if (size < (size_t)width)
            return false;
        uint32_t len = 0;
        for (int i = 0; i < width; i++)
            len = (len << 8) | *data++;
        size -= width;
        if (len > size || len < (hevc ? 3u : 2u))
            return false;
        // Retain parameter sets, SEI, IRAP, all reference slices and any
        // unrecognised NALs. An optional leading access unit delimiter is OK.
        if (hevc) {
            if (data[1] != 1) // layer 0, temporal_id_plus1 == 1
                return false;
            if (data[0] == 0) { // TRAIL_N
                if (!!(data[2] & 0x80) == slice) // first_slice_segment_in_pic_flag
                    return false;
                slice = true;
            } else if (data[0] != (35 << 1) || slice) {
                return false;
            }
        } else if (data[0] == 1) { // non-IDR slice, nal_ref_idc == 0
            slice = true;
        } else if (data[0] != 9 || slice) {
            return false;
        }
        data += len;
        size -= len;
    }
    return slice;
}
