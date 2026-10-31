# Used together with the core's own Makefile:
#   make -f Makefile -f core_static.mk static-lib STATIC_OUT=libfoo.a ...
#
# The core's STATIC_LINKING=1 mode leaves out libretro-common (Makefile.common,
# "ifeq ($(STATIC_LINKING),1) else SOURCES_C += ..."), because RetroArch links its
# own copy. We are the frontend and provide none, so we keep STATIC_LINKING=0
# (full source list) and archive $(OBJECTS) ourselves instead of linking a dylib.

static-lib: $(OBJECTS)
	@rm -f $(STATIC_OUT)
	$(AR) rcs $(STATIC_OUT) $(OBJECTS)
