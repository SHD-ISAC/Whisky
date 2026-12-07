// SPDX-License-Identifier: GPL-3.0-or-later
// Run as x86_64 like the Wine host. The first pass does not load the module.
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <QuartzCore/CABase.h>
#include "whisky_bridgeplay_module.h"
#include <stdatomic.h>
#include <stdio.h>
#include <unistd.h>

static atomic_int originalShown, originalDropped;

// A moving, textured disc and fixed reference marks supply motion and static detail.
static NSString *const source =
    @"#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "vertex float4 preview_vertex(uint n [[vertex_id]]) {\n"
    "    return float4(n == 1 ? 3 : -1, n == 2 ? 3 : -1, 0, 1);\n"
    "}\n"
    "fragment float4 preview_fragment(float4 pos [[position]], constant float &t [[buffer(0)]]) {\n"
    "    float2 p = pos.xy - float2(240,120);\n"
    "    float2 local = p - float2(178*sin(t*1.8),20*cos(t*1.8));\n"
    "    float3 bg = float3(.045,.09,.16);\n"
    "    if (abs(p.y) < 64 && fmod(pos.x,40.0) < 1.0) bg += .10;\n"
    "    float3 disc = mix(float3(.04,.72,.85),float3(.78,1,.86),\n"
    "                      .5+.5*cos(local.x*.26)*cos(local.y*.21));\n"
    "    return float4(mix(disc,bg,smoothstep(33.0,34.0,length(local))),1);\n"
    "}\n";

static BOOL render(CAMetalLayer *layer, id<MTLRenderPipelineState> pipeline, BOOL original)
{
    id<MTLCommandQueue> queue = [layer.device newCommandQueue];
    const int frames = original ? 75 : 225;
    double start = CACurrentMediaTime();
    for (int n = 0; n < frames; n++) @autoreleasepool {
        id<CAMetalDrawable> drawable = layer.nextDrawable;
        id<MTLCommandBuffer> buffer = queue.commandBuffer;
        if (!drawable || !buffer) return NO;
        MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture = drawable.texture;
        pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
        pass.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
        float t = (float)(CACurrentMediaTime() - start);
        [encoder setRenderPipelineState:pipeline];
        [encoder setFragmentBytes:&t length:sizeof(t) atIndex:0];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [encoder endEncoding];
        if (original) {
            [drawable addPresentedHandler:^(id<MTLDrawable> d) {
                if (d.presentedTime > 0) atomic_fetch_add(&originalShown, 1);
                else atomic_fetch_add(&originalDropped, 1);
            }];
        }
        [buffer presentDrawable:drawable];
        [buffer commit];
        [buffer waitUntilCompleted];
        if (buffer.error) { NSLog(@"%@", buffer.error); return NO; }
        double wait = start + (n + 1) / 25.0 - CACurrentMediaTime();
        if (wait > 0) usleep((useconds_t)(wait * 1000000));
    }
    return YES;
}

static BOOL runPass(NSWindow *window, id<MTLDevice> device, id<MTLRenderPipelineState> pipeline, BOOL original)
{
    CAMetalLayer *layer = [CAMetalLayer layer];
    layer.device = device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.drawableSize = CGSizeMake(480, 240);
    window.contentView.layer = layer;
    window.contentView.wantsLayer = YES;
    window.title = original ? @"Whisky · Original" : @"Whisky · Bridgeplay 2×";
    [window makeKeyAndOrderFront:nil];
    [window orderFrontRegardless];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        ok = render(layer, pipeline, original);
        dispatch_semaphore_signal(done);
    });
    while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    return ok;
}

int main(void)
{
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) { fputs("No Metal device.\n", stderr); return 77; }
        fprintf(stderr, "Metal device: %s\n", device.name.UTF8String);
        NSError *error = nil;
        id<MTLLibrary> library = [device newLibraryWithSource:source options:nil error:&error];
        if (!library) { NSLog(@"%@", error); return 1; }
        MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
        desc.vertexFunction = [library newFunctionWithName:@"preview_vertex"];
        desc.fragmentFunction = [library newFunctionWithName:@"preview_fragment"];
        desc.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
        id<MTLRenderPipelineState> pipeline = [device newRenderPipelineStateWithDescriptor:desc error:&error];
        if (!pipeline) { NSLog(@"%@", error); return 1; }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        NSWindow *window = nil;
        if ([NSScreen mainScreen]) {
            window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 240)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
            window.releasedWhenClosed = NO;
            [window center];
        }
        fprintf(stderr, "Test surface: %s\n", window ? "window" : "offscreen");
        if (!runPass(window, device, pipeline, YES)) return 1;
        char path[PATH_MAX];
        if (!whisky_bridgeplay_module_path(path)) {
            fprintf(stderr, "Bridgeplay module failed verification. Download the matching package again.\n");
            return 1;
        }
        void *module = dlopen(path, RTLD_NOW | RTLD_LOCAL);
        if (!module) { fprintf(stderr, "%s\n", dlerror()); return 1; }
        void (*start)(void) = (void (*)(void))dlsym(module, "whisky_bridgeplay_start");
        if (!start) return 1;
        start();
        BOOL ok = runPass(window, device, pipeline, NO);
        fprintf(stderr, "Reference without FG: presented=%d dropped=%d\n",
                atomic_load(&originalShown), atomic_load(&originalDropped));
        [window orderOut:nil];
        return ok ? 0 : 1;
    }
}
