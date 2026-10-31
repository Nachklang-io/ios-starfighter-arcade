#include "CLibretroBridge.h"

#include <stdarg.h>
#include <stdio.h>
#include <string.h>

static lr_frontend g_frontend;

lr_core_info lr_get_core_info(void) {
    struct retro_system_info info = {0};
    retro_get_system_info(&info);
    lr_core_info out = {
        .api_version = retro_api_version(),
        .library_name = info.library_name,
        .library_version = info.library_version,
        .valid_extensions = info.valid_extensions,
        .need_fullpath = info.need_fullpath,
        .block_extract = info.block_extract,
    };
    return out;
}

static bool tramp_environment(unsigned cmd, void *data) {
    return g_frontend.environment ? g_frontend.environment(g_frontend.context, cmd, data) : false;
}

static void tramp_video_refresh(const void *data, unsigned width, unsigned height, size_t pitch) {
    if (g_frontend.video_refresh) g_frontend.video_refresh(g_frontend.context, data, width, height, pitch);
}

static size_t tramp_audio_batch(const int16_t *data, size_t frames) {
    return g_frontend.audio_batch ? g_frontend.audio_batch(g_frontend.context, data, frames) : frames;
}

/* The core only uses the batch callback; single samples are dropped. */
static void tramp_audio_sample(int16_t left, int16_t right) {
    (void)left;
    (void)right;
}

static void tramp_input_poll(void) {
    if (g_frontend.input_poll) g_frontend.input_poll(g_frontend.context);
}

static int16_t tramp_input_state(unsigned port, unsigned device, unsigned index, unsigned id) {
    return g_frontend.input_state ? g_frontend.input_state(g_frontend.context, port, device, index, id) : 0;
}

static void tramp_log(enum retro_log_level level, const char *fmt, ...) {
    if (!g_frontend.log) return;
    char buffer[1024];
    va_list args;
    va_start(args, fmt);
    vsnprintf(buffer, sizeof buffer, fmt, args);
    va_end(args);
    g_frontend.log(g_frontend.context, level, buffer);
}

void lr_install_frontend(const lr_frontend *frontend) {
    g_frontend = *frontend;
    retro_set_environment(tramp_environment);
    retro_set_video_refresh(tramp_video_refresh);
    retro_set_audio_sample(tramp_audio_sample);
    retro_set_audio_sample_batch(tramp_audio_batch);
    retro_set_input_poll(tramp_input_poll);
    retro_set_input_state(tramp_input_state);
}

void lr_uninstall_frontend(void) {
    memset(&g_frontend, 0, sizeof g_frontend);
}

void lr_fill_log_interface(struct retro_log_callback *callback) {
    callback->log = tramp_log;
}
