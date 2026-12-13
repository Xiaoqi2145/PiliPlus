#pragma once

#include <stdbool.h>
#include <string.h>

// Recent runs of PCM at each speed, newest first. AO delay is in wall
// seconds but written_audio_pts and mpctx->delay are in media seconds.
// Keep several boundaries for quick repeated presses without an allocation.
struct rate_queue {
    struct { double speed, wall; } runs[8];
    int count;
};

static inline void rate_append(struct rate_queue *q, double speed, double wall)
{
    if (!(speed > 0 && wall > 0))
        return;
    if (!q->count || q->runs[0].speed != speed) {
        if (q->count < 8)
            q->count++;
        memmove(q->runs + 1, q->runs, (q->count - 1) * sizeof(q->runs[0]));
        q->runs[0].speed = speed;
        q->runs[0].wall = 0;
    }
    q->runs[0].wall += wall;
}

// Convert a distance measured backwards from the last written sample.
// Older history (including an already late video frame) uses the oldest run.
static inline double rate_convert(const struct rate_queue *q, double value,
                                  bool to_media)
{
    double result = 0;
    for (int i = 0; i < q->count; i++) {
        double speed = q->runs[i].speed;
        double span = q->runs[i].wall * (to_media ? 1 : speed);
        double scale = to_media ? speed : 1 / speed;
        if (value <= span || i == q->count - 1)
            return result + value * scale;
        result += span * scale;
        value -= span;
    }
    return value;
}
