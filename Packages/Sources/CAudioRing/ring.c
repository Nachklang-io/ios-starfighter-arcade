#include "CAudioRing.h"

#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>

struct ar_ring {
    int16_t *data;          /* capacity * 2 samples */
    size_t capacity;        /* in frames */
    _Atomic size_t head;    /* total frames written (producer) */
    _Atomic size_t tail;    /* total frames read (consumer) */
    _Atomic uint64_t underruns;
    _Atomic bool primed;    /* consumer only */
};

ar_ring *ar_create(size_t capacity_frames) {
    ar_ring *ring = calloc(1, sizeof *ring);
    if (!ring) return NULL;
    ring->data = calloc(capacity_frames * 2, sizeof(int16_t));
    if (!ring->data) {
        free(ring);
        return NULL;
    }
    ring->capacity = capacity_frames;
    atomic_init(&ring->head, 0);
    atomic_init(&ring->tail, 0);
    atomic_init(&ring->underruns, 0);
    atomic_init(&ring->primed, false);
    return ring;
}

void ar_destroy(ar_ring *ring) {
    if (!ring) return;
    free(ring->data);
    free(ring);
}

size_t ar_write(ar_ring *ring, const int16_t *samples, size_t frames) {
    size_t head = atomic_load_explicit(&ring->head, memory_order_relaxed);
    size_t tail = atomic_load_explicit(&ring->tail, memory_order_acquire);
    size_t space = ring->capacity - (head - tail);
    if (frames > space) frames = space;
    for (size_t i = 0; i < frames; i++) {
        size_t slot = ((head + i) % ring->capacity) * 2;
        ring->data[slot] = samples[i * 2];
        ring->data[slot + 1] = samples[i * 2 + 1];
    }
    atomic_store_explicit(&ring->head, head + frames, memory_order_release);
    return frames;
}

size_t ar_read_float(ar_ring *ring, float *left, float *right, size_t frames) {
    size_t tail = atomic_load_explicit(&ring->tail, memory_order_relaxed);
    size_t head = atomic_load_explicit(&ring->head, memory_order_acquire);
    size_t available = head - tail;
    if (frames > available) frames = available;
    const float scale = 1.0f / 32768.0f;
    for (size_t i = 0; i < frames; i++) {
        size_t slot = ((tail + i) % ring->capacity) * 2;
        left[i] = ring->data[slot] * scale;
        right[i] = ring->data[slot + 1] * scale;
    }
    atomic_store_explicit(&ring->tail, tail + frames, memory_order_release);
    return frames;
}

size_t ar_render(ar_ring *ring, float *left, float *right, size_t frames, size_t prime_frames) {
    bool primed = atomic_load_explicit(&ring->primed, memory_order_relaxed);
    if (!primed) {
        if (ar_available(ring) < prime_frames) return 0;
        atomic_store_explicit(&ring->primed, true, memory_order_relaxed);
    }
    size_t read = ar_read_float(ring, left, right, frames);
    if (read < frames) {
        ar_note_underrun(ring);
        atomic_store_explicit(&ring->primed, false, memory_order_relaxed);
    }
    return read;
}

size_t ar_available(const ar_ring *ring) {
    size_t head = atomic_load_explicit(&ring->head, memory_order_acquire);
    size_t tail = atomic_load_explicit(&ring->tail, memory_order_acquire);
    return head - tail;
}

size_t ar_capacity(const ar_ring *ring) { return ring->capacity; }

uint64_t ar_underruns(const ar_ring *ring) {
    return atomic_load_explicit(&ring->underruns, memory_order_relaxed);
}

void ar_note_underrun(ar_ring *ring) {
    atomic_fetch_add_explicit(&ring->underruns, 1, memory_order_relaxed);
}

void ar_clear(ar_ring *ring) {
    size_t head = atomic_load_explicit(&ring->head, memory_order_acquire);
    atomic_store_explicit(&ring->tail, head, memory_order_release);
    atomic_store_explicit(&ring->primed, false, memory_order_relaxed);
}
