#include <X11/Xlib.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    if (argc != 2) return 1;
    Display *d = XOpenDisplay(NULL);
    if (!d) return 2;
    Window w = strtoul(argv[1], NULL, 0);
    XEvent event = {0};
    event.xclient.type = ClientMessage;
    event.xclient.window = w;
    event.xclient.message_type = XInternAtom(d, "WM_PROTOCOLS", False);
    event.xclient.format = 32;
    event.xclient.data.l[0] = XInternAtom(d, "WM_DELETE_WINDOW", False);
    XSendEvent(d, w, False, NoEventMask, &event);
    XCloseDisplay(d);
}
