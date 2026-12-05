// SPDX-License-Identifier: LGPL-2.1-or-later
// Use the very same path resolution and preferences as Whisky and winemac.
#include "BridgeplaySettings.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>

int main(int argc, char **argv)
{
    if (argc != 4 || (strcmp(argv[1], "on") && strcmp(argv[1], "off") && strcmp(argv[1], "check"))) {
        fprintf(stderr, "Usage: game on|off|check BOTTLE GAME.exe\n");
        return 2;
    }
    const char *prefix = argv[2], *exe = argv[3], *ext = strrchr(exe, '.');
    struct stat st;
    if (!ext || strcasecmp(ext, ".exe") || stat(exe, &st) || !S_ISREG(st.st_mode)) {
        fprintf(stderr, "Choose an existing Windows .exe file.\n");
        return 2;
    }
    if (strcmp(argv[1], "check")) {
        int error = whisky_fg_set_enabled(prefix, exe, !strcmp(argv[1], "on"));
        if (error) {
            fprintf(stderr, "Could not change the game setting: %s\n", strerror(error));
            return 1;
        }
    }
    printf("Bridgeplay 2x %s: %s\n", whisky_fg_enabled(prefix, exe) ? "on" : "off", exe);
    return 0;
}
