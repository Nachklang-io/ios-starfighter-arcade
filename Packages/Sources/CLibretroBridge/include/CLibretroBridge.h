#ifndef CLIBRETRO_BRIDGE_H
#define CLIBRETRO_BRIDGE_H

#include "libretro.h"

/// Static information about the linked core (wraps retro_get_system_info).
typedef struct {
    unsigned api_version;
    const char *library_name;
    const char *library_version;
    const char *valid_extensions;
    bool need_fullpath;
    bool block_extract;
} lr_core_info;

lr_core_info lr_get_core_info(void);

/// Frontend callbacks. Every function receives `context` (an unretained Swift object).
/// libretro's callbacks carry no user pointer, so the bridge keeps one global set;
/// only one core instance can exist per process anyway.
typedef struct {
    void *context;
    bool (*environment)(void *context, unsigned cmd, void *data);
    void (*video_refresh)(void *context, const void *data, unsigned width, unsigned height, size_t pitch);
    size_t (*audio_batch)(void *context, const int16_t *data, size_t frames);
    void (*input_poll)(void *context);
    int16_t (*input_state)(void *context, unsigned port, unsigned device, unsigned index, unsigned id);
    /// Already formatted, no trailing newline guaranteed.
    void (*log)(void *context, enum retro_log_level level, const char *message);
} lr_frontend;

/// Installs the callbacks into the core (retro_set_*). Must be called before retro_init.
void lr_install_frontend(const lr_frontend *frontend);

/// Clears the callbacks after retro_deinit.
void lr_uninstall_frontend(void);

/// Fills a retro_log_callback with the bridge's variadic logger
/// (answer to RETRO_ENVIRONMENT_GET_LOG_INTERFACE; Swift cannot implement C varargs).
void lr_fill_log_interface(struct retro_log_callback *callback);

#endif
