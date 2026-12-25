#include "SGLyricsIndex.h"
#include <math.h>
#include <stdlib.h>

struct SGTimeIndex {
    const SGTimeSpan *spans;
    size_t count, leaves;
    double *maxLit;
};

SGTimeIndex *SGTimeIndexCreate(const SGTimeSpan *spans, size_t count) {
    // Bound auxiliary memory. Unusually large or unordered providers use the core.
    if (!spans || !count || count > 16384) return NULL;
    for (size_t i = 0; i < count; i++)
        if (isnan(spans[i].in) || isnan(spans[i].out) || (i && spans[i].in < spans[i - 1].in)) return NULL;
    SGTimeIndex *index = calloc(1, sizeof(*index));
    if (!index) return NULL;
    size_t leaves = 1;
    while (leaves < count) leaves *= 2;
    index->maxLit = malloc(2 * leaves * sizeof(double));
    if (!index->maxLit) { free(index); return NULL; }
    index->spans = spans;
    index->count = count;
    index->leaves = leaves;
    for (size_t i = 0; i < leaves; i++)
        index->maxLit[leaves + i] = i < count ? fmin((double)spans[i].end, spans[i].out) : -INFINITY;
    for (size_t i = leaves - 1; i > 0; i--)
        index->maxLit[i] = fmax(index->maxLit[i * 2], index->maxLit[i * 2 + 1]);
    return index;
}

void SGTimeIndexDestroy(SGTimeIndex *index) {
    if (!index) return;
    free(index->maxLit);
    free(index);
}

static size_t firstLive(const SGTimeIndex *index, size_t node, size_t left, size_t right,
                        size_t from, size_t limit, double time) {
    if (right <= from || left >= limit || index->maxLit[node] <= time) return SIZE_MAX;
    if (right - left == 1) return left;
    size_t middle = left + (right - left) / 2;
    size_t result = firstLive(index, node * 2, left, middle, from, limit, time);
    return result != SIZE_MAX ? result : firstLive(index, node * 2 + 1, middle, right, from, limit, time);
}

bool SGTimeIndexQuery(const SGTimeIndex *index, double time, const SGTimeBreak *breaks,
                      size_t breakCount, int64_t active[6], size_t *activeCount,
                      int64_t *focus, int64_t *openBreak) {
    if (!index || !isfinite(time) || (breakCount && !breaks) || !active ||
        !activeCount || !focus || !openBreak) return false;
    size_t low = 0, high = index->count;
    while (low < high) {
        size_t mid = low + (high - low) / 2;
        if (index->spans[mid].in <= time) low = mid + 1;
        else high = mid;
    }
    size_t started = low;
    int64_t latest = (int64_t)started - 1, breakLine = -1;
    // Preserve the original order/precedence for overlaps and its exact boundaries.
    for (size_t i = 0; i < breakCount; i++) {
        if (breaks[i].line < 0 || (uint64_t)breaks[i].line >= index->count) return false;
        double opens = breaks[i].start > 0 ? (double)breaks[i].start - 500.0 : -INFINITY;
        if (time >= opens && time < index->spans[breaks[i].line].in) breakLine = breaks[i].line;
    }
    *openBreak = breakLine;
    size_t count = 0, from = 0, earlier = started ? started - 1 : 0;
    while (count < 6 && from < earlier) {
        size_t row = firstLive(index, 1, 0, index->leaves, from, earlier, time);
        if (row == SIZE_MAX) break;
        active[count++] = (int64_t)row;
        from = row + 1;
    }
    // The latest line stays selected after its end, also during a break, until its own `out`.
    if (count < 6 && latest >= 0 && time < index->spans[latest].out) active[count++] = latest;
    *activeCount = count;
    *focus = breakLine >= 0 ? breakLine : (count ? active[0] : latest);
    return true;
}
