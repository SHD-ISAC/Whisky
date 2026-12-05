// SPDX-License-Identifier: LGPL-2.1-or-later
#include "BridgeplaySettings.h"
#include <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define SETTINGS_DIR ".whisky-bridgeplay-2x"

// Resolve Wine's dosdevices symlinks before constructing the key. Internal game paths
// survive a bottle move; external Steam libraries keep their absolute identity.
static int marker_key(const char *prefix, const char *executable, char key[65])
{
    char *root = realpath(prefix, NULL);
    if (!root) return errno;
    char *game = realpath(executable, NULL);
    if (!game) {
        int error = errno;
        free(root);
        return error;
    }
    size_t length = strlen(root);
    const char *identity = game;
    if (!strncmp(game, root, length) && game[length] == '/') identity = game + length + 1;

    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(identity, (CC_LONG)strlen(identity), digest);
    for (size_t i = 0; i < sizeof(digest); ++i)
        snprintf(key + 2 * i, 3, "%02x", (unsigned int)digest[i]);
    free(game);
    free(root);
    return 0;
}

static int open_settings(const char *prefix, bool create)
{
    int root = open(prefix, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (root < 0) return -1;
    if (create && mkdirat(root, SETTINGS_DIR, 0700) && errno != EEXIST) {
        int error = errno;
        close(root);
        errno = error;
        return -1;
    }
    int dir = openat(root, SETTINGS_DIR, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    int error = errno;
    close(root);
    if (dir < 0) errno = error;
    return dir;
}

bool whisky_fg_has_settings(const char *prefix)
{
    if (!prefix) return false;
    int dir = open_settings(prefix, false);
    if (dir < 0) return false;
    close(dir);
    return true;
}

bool whisky_fg_enabled(const char *prefix, const char *executable)
{
    if (!prefix || !executable) return false;
    int dir = open_settings(prefix, false);
    if (dir < 0) return false;
    char key[65];
    struct stat entry;
    bool enabled = !marker_key(prefix, executable, key) &&
                   !fstatat(dir, key, &entry, AT_SYMLINK_NOFOLLOW) && S_ISREG(entry.st_mode);
    close(dir);
    return enabled;
}

int whisky_fg_set_enabled(const char *prefix, const char *executable, bool enabled)
{
    if (!prefix || !executable) return EINVAL;
    char key[65];
    int error = marker_key(prefix, executable, key);
    if (error) return error;
    int dir = open_settings(prefix, enabled);
    if (dir < 0) return (!enabled && errno == ENOENT) ? 0 : errno;
    if (enabled) {
        int fd = openat(dir, key, O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC | O_WRONLY, 0600);
        if (fd >= 0) close(fd);
        else if (errno != EEXIST) error = errno;
        else {
            struct stat entry;
            if (fstatat(dir, key, &entry, AT_SYMLINK_NOFOLLOW)) error = errno;
            else if (!S_ISREG(entry.st_mode)) error = EEXIST;
        }
    } else if (unlinkat(dir, key, 0) && errno != ENOENT) error = errno;
    close(dir);
    return error;
}
