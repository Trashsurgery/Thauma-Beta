// Test only: GitHub's Macs are virtual and have no hardware OpenGL, which GLFW insists on. This lets the software
// renderer stand in. It is loaded beside the published app, which is not changed.
#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#import <objc/runtime.h>
#include <stdio.h>
static id soft(id self, SEL sel, const NSOpenGLPixelFormatAttribute* in) {
    (void)sel; (void)in;
    #define CORE kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_3_2_Core
    const CGLPixelFormatAttribute tries[][10] = {
        {CORE, kCGLPFADoubleBuffer, kCGLPFAColorSize, (CGLPixelFormatAttribute)24, kCGLPFADepthSize, (CGLPixelFormatAttribute)24, 0},
        {CORE, kCGLPFADoubleBuffer, 0},
        {CORE, 0}};
    for (int i = 0; i < 3; ++i) {
        CGLPixelFormatObj f = NULL; GLint n = 0;
        if (CGLChoosePixelFormat(tries[i], &f, &n) == kCGLNoError && f) {
            fprintf(stderr, "stand-in: software format %d\n", i);
            return [self initWithCGLPixelFormatObj:f];
        }
    }
    return nil;
}
__attribute__((constructor)) static void start(void) {
    method_setImplementation(class_getInstanceMethod([NSOpenGLPixelFormat class], @selector(initWithAttributes:)), (IMP)soft);
}
