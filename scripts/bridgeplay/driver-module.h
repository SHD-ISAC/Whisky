/* SPDX-License-Identifier: LGPL-2.1-or-later */
#include <CommonCrypto/CommonDigest.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* Locate and check the module beside the driver or preview before loading it.
 * In Wine this runs only for opted-in processes, once at driver startup. */
static bool whisky_bridgeplay_module_path(char path[PATH_MAX])
{
    static const char hex[] = "0123456789abcdef";
    Dl_info info;
    struct stat st;
    CC_SHA256_CTX ctx;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH], buffer[4096];
    size_t total = 0;
    ssize_t count;
    char *slash;
    int fd;

    if (!dladdr((const void *)&whisky_bridgeplay_module_path, &info) ||
        !info.dli_fname || !realpath(info.dli_fname, path)) return false;
    slash = strrchr(path, '/');
    if (!slash || (size_t)(slash + 1 - path) + sizeof(WHISKY_MODULE_NAME) > PATH_MAX) return false;
    memcpy(slash + 1, WHISKY_MODULE_NAME, sizeof(WHISKY_MODULE_NAME));
    fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    if (fd == -1) return false;
    if (fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size != WHISKY_MODULE_SIZE)
    {
        close(fd);
        return false;
    }
    CC_SHA256_Init(&ctx);
    while ((count = read(fd, buffer, sizeof(buffer))) > 0)
    {
        total += count;
        if (total > WHISKY_MODULE_SIZE) break;
        CC_SHA256_Update(&ctx, buffer, (CC_LONG)count);
    }
    close(fd);
    if (count != 0 || total != WHISKY_MODULE_SIZE) return false;
    CC_SHA256_Final(digest, &ctx);
    for (unsigned int i = 0; i < sizeof(digest); ++i)
        if (WHISKY_MODULE_SHA256[2 * i] != hex[digest[i] >> 4] ||
            WHISKY_MODULE_SHA256[2 * i + 1] != hex[digest[i] & 15]) return false;
    return true;
}
