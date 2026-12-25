#ifndef SG_LYRICS_INDEX_H
#define SG_LYRICS_INDEX_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// `lead` is the core's scroll-ahead time and is not read here. A line is current from `in` on and
// stays lit until its end or `out`, whichever is first; the latest line only leaves at `out`.
typedef struct { int64_t start, end; double lead, in, out; } SGTimeSpan;
typedef struct { int64_t start, end, line; } SGTimeBreak;
typedef struct SGTimeIndex SGTimeIndex;
// The caller owns immutable spans until destroy; timeLines and timeSpans invalidate this index.
SGTimeIndex *SGTimeIndexCreate(const SGTimeSpan *spans, size_t count);
void SGTimeIndexDestroy(SGTimeIndex *index);
// Matches the pinned 1.3.0 sungAt: contract: at most six earliest active lines, and a break that
// opens 500 ms before its start and lasts until its line comes in. No query allocation.
bool SGTimeIndexQuery(const SGTimeIndex *index, double time, const SGTimeBreak *breaks,
                      size_t breakCount, int64_t active[6], size_t *activeCount,
                      int64_t *focus, int64_t *openBreak);
#endif
