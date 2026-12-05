import ctypes
from functools import partial
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time

import gi
gi.require_version('Atspi','2.0')
from gi.repository import Atspi as A
A.init()
def tree(node):
    yield node
    for i in range(node.get_child_count()):
        child=node.get_child_at_index(i)
        if child is not None:
            yield from tree(child)
def find(name,role=None):
    for _ in range(30):
        for n in tree(A.get_desktop(0)):
            if n.get_name()==name and (role is None or n.get_role_name()==role) and n.get_state_set().contains(A.StateType.SHOWING):
                return n
        time.sleep(.08)
    raise AssertionError((name,role))
def action(name,role='button'):
    n=find(name,role)
    assert n.do_action(0)
    time.sleep(.12)
def field(name,value=None):
    label=find(name,'label')
    n=label.get_parent().get_child_at_index(label.get_index_in_parent()+1)
    assert n.get_role_name()=='text'
    if value is None:
        return A.Text.get_text(n,0,-1)
    assert n.set_text_contents(value)
def pointer(x, y, end=None):
    x11 = ctypes.CDLL("libX11.so.6")
    xtst = ctypes.CDLL("libXtst.so.6")
    x11.XOpenDisplay.restype = ctypes.c_void_p
    display = ctypes.c_void_p(x11.XOpenDisplay(None))
    assert display.value, "Could not open the X11 display"
    try:
        xtst.XTestFakeMotionEvent(display, 0, x, y, 0)
        xtst.XTestFakeButtonEvent(display, 1, 1, 0)
        if end is not None:
            xtst.XTestFakeMotionEvent(display, 0, *end, 0)
        xtst.XTestFakeButtonEvent(display, 1, 0, 0)
    finally:
        x11.XCloseDisplay(display)
    time.sleep(.15)


def click(name,role=None):
    n=find(name,role)
    r=n.get_extents(A.CoordType.SCREEN)
    pointer(r.x+r.width//2,r.y+r.height//2)
def tab(name):
    click(name,'page tab')
def graph_click(x, y, *, drag_by=None):
    r=find('','drawing area').get_extents(A.CoordType.SCREEN)
    origin = r.x + x, r.y + y
    end = None if drag_by is None else (origin[0] + drag_by[0], origin[1] + drag_by[1])
    pointer(*origin, end=end)
def graph_image():
    gi.require_version('Gdk','3.0')
    from gi.repository import Gdk
    r=find('','drawing area').get_extents(A.CoordType.SCREEN)
    return Gdk.pixbuf_get_from_window(Gdk.get_default_root_window(),r.x,r.y,r.width,r.height)
def color_near(pix,x,y,which):
    goal={'area':(41,122,110),'project':(79,89,163)}[which]
    pixels=pix.get_pixels()
    def color(i,j):
        start=j*pix.get_rowstride()+i*pix.get_n_channels()
        return pixels[start:start+3]
    return any(sum(abs(a-b) for a,b in zip(color(i,j),goal))<60
               for i in range(x-2,x+3) for j in range(y-2,y+3))
def choose(current,target):
    action(current,'combo box')
    action(target,'menu item')
    find(target,'combo box')
def showing(name,role):
    return any(n.get_name()==name and n.get_role_name()==role and n.get_state_set().contains(A.StateType.SHOWING)
               for n in tree(A.get_desktop(0)))


def create_and_move_task(database):
    tab('Areas')
    action('New area')
    field('Name','Work')
    action('Save')
    tab('Projects')
    for project in ['Draft','Review']:
        action('New project')
        field('Name',project)
        choose('Unassigned','Work')
        action('Save')
    tab('Tasks')
    action('New task')
    field('Name','Check references')
    choose('Unassigned','Draft')
    action('Save')
    find('Draft','label')
    tab('Graph')
    image=graph_image()
    assert color_near(image,392,50,'project')
    assert not color_near(image,392,88,'project')
    graph_click(488,46)
    assert field('Name')=='Check references'
    choose('Draft','Review')
    with sqlite3.connect(database) as db:
        db.execute("CREATE TRIGGER fail_move BEFORE UPDATE ON tasks "
                   "BEGIN SELECT RAISE(ABORT, 'temporary move failure'); END")
        action('Save')
        assert any("temporary move failure" in node.get_name() for node in tree(A.get_desktop(0)))
        assert db.execute("SELECT project_id FROM tasks").fetchall() == [(1,)]
        tab('Tasks')
        find('Draft', 'label')
        assert not showing('Review', 'label')
        db.execute("DROP TRIGGER fail_move")
    action('Save')
    tab('Graph')
    image=graph_image()
    assert not color_near(image,392,50,'project')
    assert color_near(image,392,88,'project')
    tab('Tasks')
    find('Review','label')
    assert not showing('Draft','label')


def check_moved_task():
    tab('Tasks')
    find('Review','label')
    assert not showing('Draft','label')
    assert sum(n.get_name()=='Check references' for n in tree(find('Tasks','page tab')))==1
    tab('Projects')
    find('Draft','button')
    find('Review','button')
    tab('Graph')
    image=graph_image()
    assert not color_near(image,392,50,'project')
    assert color_near(image,392,88,'project')
    graph_click(488,46)
    assert field('Name')=='Check references'
    find('Review','combo box')


def share_and_detach_resource():
    tab('Resources')
    action('New resource')
    field('Name','Style guide')
    choose('Unassigned','Work')
    action('Draft','check box')
    action('Review','check box')
    action('Save')
    tab('Graph')
    image=graph_image()
    assert color_near(image,300,88,'area')
    assert color_near(image,385,57,'project')
    assert color_near(image,385,122,'project')
    graph_click(488,122)
    assert field('Name')=='Style guide'
    find('Work','combo box')
    assert find('Draft','check box').get_state_set().contains(A.StateType.CHECKED)
    assert find('Review','check box').get_state_set().contains(A.StateType.CHECKED)
    action('Draft','check box')
    action('Save')
    image=graph_image()
    assert color_near(image,300,88,'area')
    assert not color_near(image,385,57,'project')
    assert color_near(image,385,122,'project')


def check_shared_resource(database):
    tab('Resources')
    find('Work','label')
    assert sum(n.get_role_name()=='button' and n.get_name()!='New resource'
               for n in tree(find('Resources','page tab')))==1
    tab('Graph')
    image=graph_image()
    assert color_near(image,300,88,'area')
    assert not color_near(image,385,57,'project')
    assert color_near(image,385,122,'project')
    graph_click(488,122)
    assert field('Name')=='Style guide'
    find('Work','combo box')
    assert find('Review','check box').get_state_set().contains(A.StateType.CHECKED)
    assert not find('Draft','check box').get_state_set().contains(A.StateType.CHECKED)
    with sqlite3.connect(database) as db:
        assert db.execute('SELECT name,area_id FROM resources').fetchall() == [('Style guide', 1)]
        assert db.execute('SELECT * FROM project_resources').fetchall() == [(2, 1)]


def drag_and_complete_task():
    tab("Graph")
    graph_click(80, 46)
    assert field("Name") == "Work"
    graph_click(488, 46, drag_by=(22, 140))
    assert field("Name") == "Work", "Dragging from a node also selected it"
    image = graph_image()
    assert color_near(image, 403, 158, "project")
    assert not color_near(image, 392, 88, "project")
    graph_click(488, 46)
    assert field("Name") == "Work"
    graph_click(488, 122)
    assert field("Name") == "Style guide"
    graph_click(510, 186)
    assert field("Name") == "Check references"
    find("Review", "combo box")
    field("Urgency", "High")
    action("Save")
    graph_click(488, 122)
    graph_click(510, 186)
    assert field("Name") == "Check references"
    assert field("Urgency") == "High"
    action("Reset layout")
    graph_click(488, 46)
    assert field("Name") == "Check references"

    action("Inbox", "check box")
    action("Save")
    tab("Workspace")
    find("Review · 0 of 1 complete", "button")
    action("Complete Check references")
    find("Review · 1 of 1 complete", "button")
    assert not showing("Complete Check references", "button")


def check_completion():
    find("Review · 1 of 1 complete", "button")
    tab("Tasks")
    action("Check references")
    assert find("Completed", "check box").get_state_set().contains(A.StateType.CHECKED)


def run_desktop(executable, database, close_window, *scenarios):
    env = dict(os.environ, PARAGRAPH_DB=str(database))
    with subprocess.Popen([executable], env=env) as app:
        try:
            find("Paragraph", "frame")
            for scenario in scenarios:
                scenario()
                name = scenario.func.__name__ if isinstance(scenario, partial) else scenario.__name__
                print(f"Passed {name}", flush=True)
            info = subprocess.check_output(["xwininfo", "-name", "Paragraph"], text=True)
            window_id = info.split("Window id:", 1)[1].split()[0]
            subprocess.run([close_window, window_id], check=True)
            assert app.wait(timeout=5) == 0
        finally:
            if app.poll() is None:
                app.kill()


def main():
    executable = str(Path(sys.argv[1]).resolve())
    with tempfile.TemporaryDirectory(prefix="paragraph-desktop-") as temp:
        database = Path(temp) / "workspace.sqlite3"
        close_window = str(Path(temp) / "close-window")
        subprocess.run(["cc", "close_window.c", "-lX11", "-o", close_window], check=True)
        run_desktop(executable, database, close_window, partial(create_and_move_task, database))
        run_desktop(executable, database, close_window, check_moved_task, share_and_detach_resource)
        run_desktop(executable, database, close_window,
                    partial(check_shared_resource, database), drag_and_complete_task)
        run_desktop(executable, database, close_window, check_completion)


if __name__ == "__main__":
    main()
