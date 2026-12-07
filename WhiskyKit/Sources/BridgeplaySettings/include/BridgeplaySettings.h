// SPDX-License-Identifier: LGPL-2.1-or-later
#ifndef WHISKY_BRIDGEPLAY_SETTINGS_H
#define WHISKY_BRIDGEPLAY_SETTINGS_H

#include <stdbool.h>

// An absent marker means off. Both Whisky and Wine use this implementation.
bool whisky_fg_enabled(const char *prefix, const char *executable);
int whisky_fg_set_enabled(const char *prefix, const char *executable, bool enabled);
// Allows the driver to skip DOS path conversion for untouched bottles.
bool whisky_fg_has_settings(const char *prefix);

#endif
