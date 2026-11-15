"""Close the TodoMe window the way a window manager's close button does.

A WM's × sends the window a WM_PROTOCOLS ClientMessage carrying
WM_DELETE_WINDOW; GLFW turns that into its close callback, which the
Scenic driver reports to the app (`on_close`). Xvfb has no WM, so this
sends that message itself. Only ever point it at the QA display.

usage: python3 -I xclose.py DISPLAY [window-title-substring]
"""
import sys

from Xlib import X, display, protocol

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from xgrab import find_window  # noqa: E402


def main():
    disp = sys.argv[1]
    needle = sys.argv[2] if len(sys.argv) > 2 else "TodoMe (test)"
    if disp in (":0", ":1"):
        sys.exit("xclose: refusing the user's display %s" % disp)
    d = display.Display(disp)
    win = find_window(d.screen().root, needle)
    if win is None:
        sys.exit("xclose: no window titled *%s* on %s" % (needle, disp))
    protocols = d.intern_atom("WM_PROTOCOLS")
    delete = d.intern_atom("WM_DELETE_WINDOW")
    event = protocol.event.ClientMessage(
        window=win, client_type=protocols, data=(32, [delete, X.CurrentTime, 0, 0, 0])
    )
    win.send_event(event, event_mask=X.NoEventMask)
    d.flush()
    print("xclose: sent WM_DELETE_WINDOW to 0x%x" % win.id)


if __name__ == "__main__":
    main()
