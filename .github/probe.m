// Lists which OpenGL pixel formats this Mac offers.
#import <AppKit/AppKit.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl3.h>
#include <stdio.h>
static void tryFormat(const char* name, const CGLPixelFormatAttribute* a) {
    CGLPixelFormatObj f = NULL; GLint n = 0; CGLError e = CGLChoosePixelFormat(a, &f, &n);
    printf("%s: %s, %d formats", name, CGLErrorString(e), n);
    CGLContextObj c = NULL;
    if (f && !(e = CGLCreateContext(f, NULL, &c))) { CGLSetCurrentContext(c); printf(", %s | %s", glGetString(GL_RENDERER), glGetString(GL_VERSION)); }
    else if (f) printf(", context: %s", CGLErrorString(e));
    puts("");
}
int main(void) {
    CGLRendererInfoObj info; GLint n = 0;
    printf("renderers: %s", CGLErrorString(CGLQueryRendererInfo(0xffffffff, &info, &n))); printf(", %d\n", n);
    for (GLint i = 0; i < n; ++i) { GLint id = 0, acc = 0, v = 0; CGLDescribeRenderer(info, i, kCGLRPRendererID, &id); CGLDescribeRenderer(info, i, kCGLRPAccelerated, &acc); CGLDescribeRenderer(info, i, kCGLRPMajorGLVersion, &v); printf("  id %x accelerated %d GL %d\n", id, acc, v); }
    CGLPixelFormatAttribute core[] = {kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_3_2_Core, 0};
    CGLPixelFormatAttribute gl4[] = {kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_GL4_Core, 0};
    CGLPixelFormatAttribute hw[] = {kCGLPFAAccelerated, kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_3_2_Core, 0};
    CGLPixelFormatAttribute soft[] = {kCGLPFARendererID, (CGLPixelFormatAttribute)kCGLRendererGenericFloatID, kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_3_2_Core, 0};
    CGLPixelFormatAttribute legacy[] = {kCGLPFAColorSize, (CGLPixelFormatAttribute)24, 0};
    tryFormat("3.2 core", core); tryFormat("4.1 core", gl4); tryFormat("3.2 accelerated", hw); tryFormat("3.2 software", soft); tryFormat("legacy", legacy);
    NSOpenGLPixelFormatAttribute glfw[] = {NSOpenGLPFAAccelerated, NSOpenGLPFAClosestPolicy, NSOpenGLPFAOpenGLProfile, NSOpenGLProfileVersion3_2Core, NSOpenGLPFAColorSize, 24, NSOpenGLPFAAlphaSize, 8, NSOpenGLPFADepthSize, 24, NSOpenGLPFAStencilSize, 8, NSOpenGLPFADoubleBuffer, NSOpenGLPFASampleBuffers, 0, 0};
    printf("as GLFW asks: %s\n", [[NSOpenGLPixelFormat alloc] initWithAttributes:glfw] ? "yes" : "no");
}
