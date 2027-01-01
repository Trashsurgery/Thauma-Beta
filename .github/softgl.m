// Test only: GitHub's Macs are virtual and have no hardware OpenGL, which GLFW insists on. This lets the software
// renderer stand in. It is loaded beside the published app, which is not changed.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
static id (*original)(id, SEL, const NSOpenGLPixelFormatAttribute*);
static id soft(id self, SEL sel, const NSOpenGLPixelFormatAttribute* in) {
    NSOpenGLPixelFormatAttribute out[64]; int n = 0;
    for (; *in && n < 62; ++in) if (*in != NSOpenGLPFAAccelerated) out[n++] = *in;
    out[n] = 0;
    return original(self, sel, out);
}
__attribute__((constructor)) static void start(void) {
    Method m = class_getInstanceMethod([NSOpenGLPixelFormat class], @selector(initWithAttributes:));
    original = (void*)method_setImplementation(m, (IMP)soft);
}
