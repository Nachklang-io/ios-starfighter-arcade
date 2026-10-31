#ifndef CAUDIORING_H
#define CAUDIORING_H

#include <stddef.h>
#include <stdint.h>

/// Single-producer / single-consumer ring buffer of interleaved stereo Int16 frames.
/// The producer is the emulation thread, the consumer the real-time audio thread.
/// Lock-free (C11 atomics, acquire/release); no allocation after creation.
typedef struct ar_ring ar_ring;

ar_ring *ar_create(size_t capacity_frames);
void ar_destroy(ar_ring *ring);

/// Writes up to `frames` stereo frames; returns the number written (drops overflow).
size_t ar_write(ar_ring *ring, const int16_t *samples, size_t frames);

/// Reads up to `frames` stereo frames, converted to non-interleaved float [-1, 1].
/// Returns the number of frames read; the caller fills the remainder with silence.
size_t ar_read_float(ar_ring *ring, float *left, float *right, size_t frames);

/// Render-callback helper with priming: after start or an underrun, output stays silent
/// until `prime_frames` are buffered, so playback resumes with a cushion instead of
/// crackling on every short gap. A callback that runs dry counts as one underrun.
size_t ar_render(ar_ring *ring, float *left, float *right, size_t frames, size_t prime_frames);

size_t ar_available(const ar_ring *ring);
size_t ar_capacity(const ar_ring *ring);

/// Consumer-side counter of callbacks that could not be filled completely.
uint64_t ar_underruns(const ar_ring *ring);
void ar_note_underrun(ar_ring *ring);

/// Drops all buffered audio. Only call while the consumer is stopped.
void ar_clear(ar_ring *ring);

#endif
