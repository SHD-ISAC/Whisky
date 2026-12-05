// SPDX-License-Identifier: GPL-3.0-or-later
// Use the pinned project's synthetic CAMetalLayer and presentation loop with
// the shipping dylib. The Whisky build exports just its graphics entry point.
#define main bridgeplay_test_main
#include "framegen.m"
#undef main

int main(int argc, char **argv)
{
    if (argc != 2) return 1;
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) {
            puts("No Metal device available for the synthetic frame test.");
            return 77;
        }
        printf("Metal device: %s\n", device.name.UTF8String);
        void *module = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
        if (!module) {
            fprintf(stderr, "%s\n", dlerror());
            return 1;
        }
        void (*start)(void) = (void (*)(void))dlsym(module, "whisky_bridgeplay_start");
        if (!start) return 1;
        start();
        CAMetalLayer *layer = game_layer(device);
        if (!present_frames(device, layer, 8, 25000)) return 1;
        // Allow the first shader compilation to finish before pacing real frames.
        sleep(2);
        if (!present_frames(device, layer, 180, 25000)) return 1;
    }
    return 0;
}
