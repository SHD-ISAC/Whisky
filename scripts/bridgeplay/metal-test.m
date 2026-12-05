// SPDX-License-Identifier: GPL-3.0-or-later
// Use the pinned project's synthetic CAMetalLayer and presentation loop with
// the shipping dylib. The Whisky build exports just its graphics entry point.
#import <AppKit/AppKit.h>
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
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        start();
        CAMetalLayer *layer = game_layer(device);
        NSWindow *window = nil;
        if ([NSScreen mainScreen]) {
            window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 256, 256)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
            window.contentView.layer = layer;
            window.contentView.wantsLayer = YES;
            [window center];
            [window orderFrontRegardless];
        }
        printf("Test surface: %s\n", window ? "window" : "offscreen");
        // Render at 25 fps while the main thread services the display link.
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block int ok = 0;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
            @autoreleasepool {
                ok = present_frames(device, layer, 8, 40000);
                sleep(2);
                ok = ok && present_frames(device, layer, 175, 40000);
                dispatch_semaphore_signal(done);
            }
        });
        while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        [window orderOut:nil];
        if (!ok) return 1;
    }
    return 0;
}
