// Does a frameless GLFW window cover the whole screen on macOS, before and after the fix?
#define GLFW_EXPOSE_NATIVE_COCOA
#import <AppKit/AppKit.h>
#include <GLFW/glfw3.h>
#include <GLFW/glfw3native.h>
#include <cstdio>
#include <cstdlib>
#include <string>
void macCoverScreen(void* window, bool cover) {
    @autoreleasepool {
        NSWindow* const picture = (__bridge NSWindow*)window;
        const NSInteger above = NSMainMenuWindowLevel + 1;
        // Alone on its screen it goes above the menu bar, which then stays away whichever program is in front.
        // Beside another Thauma window (one screen only) it stays at the usual level, so the panel can come in front.
        bool alone = true, covered = cover;
        for (NSWindow* other in NSApp.windows) {
            if (other == picture || !other.visible || !other.screen) continue;
            const bool covers = other.styleMask == NSWindowStyleMaskBorderless && NSEqualRects(other.frame, other.screen.frame);
            if (covers) covered = true;
            else if (other.screen == picture.screen) alone = false;
        }
        NSApp.presentationOptions = covered ? NSApplicationPresentationAutoHideMenuBar | NSApplicationPresentationAutoHideDock
                                            : NSApplicationPresentationDefault;
        picture.level = cover && alone ? above : NSNormalWindowLevel;
        if (cover && picture.screen) [picture setFrame:picture.screen.frame display:YES];
    }
}

static void settle() { for (int i = 0; i < 40; ++i) { glfwPollEvents(); usleep(15000); } }
static GLFWwindow* make(const char* name, int x, int y) {
    glfwDefaultWindowHints(); glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API); glfwWindowHint(GLFW_COCOA_RETINA_FRAMEBUFFER, GLFW_FALSE);
    GLFWwindow* w = glfwCreateWindow(480, 270, name, nullptr, nullptr); glfwSetWindowPos(w, x, y);
    ((NSWindow*)glfwGetCocoaWindow(w)).contentView.wantsLayer = YES; ((NSWindow*)glfwGetCocoaWindow(w)).backgroundColor = NSColor.magentaColor; settle(); return w;
}
static bool report(GLFWwindow* w, const char* what) {
    settle(); int x, y, a, b, sx, sy; glfwGetWindowPos(w, &x, &y); glfwGetWindowSize(w, &a, &b);
    const GLFWvidmode* m = glfwGetVideoMode(glfwGetPrimaryMonitor()); glfwGetMonitorPos(glfwGetPrimaryMonitor(), &sx, &sy);
    system((std::string("screencapture -x out/") + what + ".png").c_str());
    const bool ok = x == sx && y == sy && a == m->width && b == m->height;
    printf("%s: %dx%d at %d,%d on a %dx%d screen, level %ld: %s\n", what, a, b, x, y, m->width, m->height, (long)((NSWindow*)glfwGetCocoaWindow(w)).level, ok ? "covers" : "does NOT cover"); return ok;
}
int main() {
    setvbuf(stdout, nullptr, _IONBF, 0);
    glfwInit(); const GLFWvidmode* m = glfwGetVideoMode(glfwGetPrimaryMonitor()); const int W = m->width, H = m->height; bool good = true;
    GLFWwindow* w = make("old", 200, 150);
    glfwSetWindowAttrib(w, GLFW_DECORATED, GLFW_FALSE); glfwSetWindowPos(w, 0, 0); glfwSetWindowSize(w, W, H); report(w, "1-as-published"); glfwDestroyWindow(w);
    w = make("new", 200, 150);
    auto cover = [&] { glfwSetWindowPos(w, 0, 0); glfwSetWindowSize(w, W, H); macCoverScreen(glfwGetCocoaWindow(w), true); };
    glfwSetWindowAttrib(w, GLFW_DECORATED, GLFW_FALSE); cover(); good &= report(w, "2-fixed-alone");
    macCoverScreen(glfwGetCocoaWindow(w), false); glfwSetWindowAttrib(w, GLFW_DECORATED, GLFW_TRUE); glfwSetWindowSize(w, 480, 270); glfwSetWindowPos(w, 200, 150); settle();
    int x, y, a, b; glfwGetWindowPos(w, &x, &y); glfwGetWindowSize(w, &a, &b); const bool back = x == 200 && y == 150 && a == 480 && b == 270; good &= back;
    printf("back to a window: %dx%d at %d,%d: %s\n", a, b, x, y, back ? "right" : "WRONG");
    GLFWwindow* panel = make("panel", 100, 100); ((NSWindow*)glfwGetCocoaWindow(panel)).backgroundColor = NSColor.greenColor;
    glfwSetWindowAttrib(w, GLFW_DECORATED, GLFW_FALSE); cover(); good &= report(w, "3-fixed-beside-panel");
    glfwFocusWindow(panel); settle(); system("screencapture -x out/4-panel-in-front.png");
    return good ? 0 : 1;
}
