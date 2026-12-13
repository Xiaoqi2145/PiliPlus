#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <dav1d/dav1d.h>

// AV1 uncompressed_header(), through refresh_frame_flags. Only accept shown,
// non-resilient inter frames in a single-layer stream. The longest supported
// prefix is 28 bits. Unsupported syntax must never guess a reference mask.
static bool disposable_frame(const Dav1dSequenceHeader *seq, const uint8_t *p,
                             size_t size)
{
    if (size < 4 || (p[0] & 0xf8) != 0x30) // existing=0, INTER, show=1, resilient=0
        return false;
    unsigned bits = 6; // includes disable_cdf_update
    bool screen = seq->screen_content_tools == DAV1D_ON;
    if (seq->screen_content_tools == DAV1D_ADAPTIVE) {
        screen = p[0] & 2;
        bits++;
    }
    if (screen && seq->force_integer_mv == DAV1D_ADAPTIVE)
        bits++;
    bits += 1 + (seq->order_hint ? seq->order_hint_n_bits : 0) + 3;
    uint32_t header = ((uint32_t)p[0] << 24) | (p[1] << 16) | (p[2] << 8) | p[3];
    return ((header >> (24 - bits)) & 0xff) == 0;
}

struct av1_drop {
    bool valid;
    Dav1dSequenceHeader seq;
};

static void set_sequence(struct av1_drop *s, const uint8_t *data, size_t size)
{
    s->valid = size && dav1d_parse_sequence_header(&s->seq, data, size) == 0 &&
        !s->seq.still_picture && !s->seq.reduced_still_picture_header &&
        !s->seq.frame_id_numbers_present && !s->seq.decoder_model_info_present &&
        s->seq.num_operating_points == 1 && !s->seq.operating_points[0].idc;
}

// Low-overhead bitstream format. Reject scalable layers, unbounded OBUs,
// reserved bits, truncated LEB128 lengths and lengths past the packet end.
struct obu {
    unsigned type;
    const uint8_t *payload;
    size_t len;
};

static bool next_obu(const uint8_t *data, size_t size, size_t *pos, struct obu *o)
{
    if (*pos >= size)
        return false;
    uint8_t header = data[(*pos)++];
    if ((header & 0x87) != 2)
        return false;
    uint64_t len = 0;
    for (unsigned shift = 0; shift < 56 && *pos < size; shift += 7) {
        uint8_t b = data[(*pos)++];
        len |= (uint64_t)(b & 127) << shift;
        if (!(b & 128)) {
            if (len > size - *pos)
                return false;
            *o = (struct obu){header >> 3, data + *pos, (size_t)len};
            *pos += len;
            return true;
        }
    }
    return false;
}

// Return the prefix to submit. A temporal unit may contain multiple hidden
// reference frames before its final display frame; never discard those OBUs.
static size_t av1_keep(struct av1_drop *s, const uint8_t *data, size_t size, bool drop)
{
    size_t pos = 0;
    bool hidden = false;
    bool eligible = drop && s->valid;
    while (pos < size) {
        size_t start = pos;
        struct obu o;
        if (!next_obu(data, size, &pos, &o))
            return size;
        switch (o.type) {
        case DAV1D_OBU_SEQ_HDR:
            set_sequence(s, data + start, pos - start);
            return size;
        case DAV1D_OBU_TD:
            if (start || o.len)
                return size;
            break;
        case DAV1D_OBU_FRAME_HDR:
        case DAV1D_OBU_FRAME: {
            if (!eligible || o.len < 4 || (o.payload[0] & 0x80))
                return size; // includes show_existing_frame
            if (o.type == DAV1D_OBU_FRAME_HDR) {
                // Only accept one complete tile group. Explicit tile ranges
                // may continue in another OBU; leave those samples intact.
                struct obu tiles;
                if (!next_obu(data, size, &pos, &tiles) || !tiles.len ||
                    tiles.type != DAV1D_OBU_TILE_GRP || (tiles.payload[0] & 0x80))
                    return size;
            }
            if (pos == size && disposable_frame(&s->seq, o.payload, o.len))
                return hidden ? start : 0;
            if ((o.payload[0] & 0xf0) != 0x20) // hidden INTER
                return size;
            hidden = true;
            break;
        }
        case DAV1D_OBU_METADATA:
        case DAV1D_OBU_PADDING:
            eligible = false;
            break;
        default:
            return size;
        }
    }
    return size;
}
