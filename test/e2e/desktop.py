import ctypes
from functools import partial
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import tempfile
import time

import gi
gi.require_version('Atspi', '2.0')
from gi.repository import Atspi as A
A.init()


def tree(node):
    yield node
    for i in range(node.get_child_count()):
        child = node.get_child_at_index(i)
        if child is not None:
            yield from tree(child)


def find(name, role=None, root=None, require_showing=True):
    for _ in range(30):
        scope = A.get_desktop(0) if root is None else root
        for n in tree(scope):
            if (
                n.get_name() == name
                and (role is None or n.get_role_name() == role)
                and (not require_showing or n.get_state_set().contains(A.StateType.SHOWING))
            ):
                return n
        time.sleep(0.08)
    raise AssertionError((name, role))


def find_substr(substring, role=None, root=None):
    for _ in range(30):
        scope = A.get_desktop(0) if root is None else root
        for n in tree(scope):
            if (
                substring in (n.get_name() or "")
                and (role is None or n.get_role_name() == role)
                and n.get_state_set().contains(A.StateType.SHOWING)
            ):
                return n
        time.sleep(0.08)
    raise AssertionError((substring, role))


def find_all(name=None, role=None, root=None):
    scope = A.get_desktop(0) if root is None else root
    return [
        n
        for n in tree(scope)
        if (name is None or n.get_name() == name)
        and (role is None or n.get_role_name() == role)
        and n.get_state_set().contains(A.StateType.SHOWING)
    ]


def action(name, role='button', root=None, require_showing=True):
    n = find(name, role, root=root, require_showing=require_showing)
    assert n.do_action(0)
    time.sleep(0.12)


def action_tooltip(tooltip, role='button', root=None):
    for _ in range(30):
        scope = A.get_desktop(0) if root is None else root
        for n in tree(scope):
            if (
                n.get_role_name() == role
                and n.get_state_set().contains(A.StateType.SHOWING)
                and (n.get_name() == tooltip or n.get_description() == tooltip)
            ):
                assert n.do_action(0)
                time.sleep(0.12)
                return
        time.sleep(0.08)
    raise AssertionError((tooltip, role))


def inspector_root():
    for n in tree(A.get_desktop(0)):
        if n.get_role_name() == 'split pane':
            return n.get_child_at_index(1)
    return A.get_desktop(0)


def field(name, value=None, root=None):
    scope = inspector_root() if root is None else root
    label = find(name, 'label', root=scope)
    n = label.get_parent().get_child_at_index(label.get_index_in_parent() + 1)
    if n.get_role_name() != 'text':
        n = find_text_entry_in(n, 0)
    assert n.get_role_name() == 'text', n.get_role_name()
    if value is None:
        return A.Text.get_text(n, 0, -1)
    assert n.set_text_contents(value)


def set_entry_by_placeholder(text, value, root=None):
    scope = A.get_desktop(0) if root is None else root
    for _ in range(30):
        for n in tree(scope):
            if n.get_role_name() == 'text' and n.get_state_set().contains(A.StateType.SHOWING):
                if n.get_name() == text or text in (n.get_description() or ""):
                    assert n.set_text_contents(value)
                    time.sleep(0.1)
                    return
        time.sleep(0.08)
    raise AssertionError(f"Entry with placeholder {text!r} not found")


def find_text_entry_in(root, idx=0):
    entries = find_all(role='text', root=root)
    assert len(entries) > idx, f"Expected text entry {idx}, got {len(entries)}"
    return entries[idx]


def combo_for_label(label_name):
    label = find(label_name, 'label', root=inspector_root())
    n = label.get_parent().get_child_at_index(label.get_index_in_parent() + 1)
    assert n.get_role_name() == 'combo box', n.get_role_name()
    return n


def choose_labeled(label_name, target):
    combo = combo_for_label(label_name)
    assert combo.do_action(0)
    time.sleep(0.12)
    action(target, 'menu item')
    assert combo_for_label(label_name).get_name() == target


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
    time.sleep(0.15)


def click(name, role=None, root=None):
    n = find(name, role, root=root)
    r = n.get_extents(A.CoordType.SCREEN)
    pointer(r.x + r.width // 2, r.y + r.height // 2)


def tab(name):
    click(name, 'page tab')


def active_tab_panel():
    for n in tree(A.get_desktop(0)):
        if n.get_role_name() == 'page tab list':
            for child in tree(n):
                if (
                    child.get_role_name() == 'page tab'
                    and child.get_state_set().contains(A.StateType.SELECTED)
                ):
                    return child
    raise AssertionError("No selected page tab")


def graph_area():
    for _ in range(30):
        candidates = find_all('', 'drawing area')
        if candidates:
            return max(
                candidates,
                key=lambda n: (
                    n.get_extents(A.CoordType.SCREEN).width
                    * n.get_extents(A.CoordType.SCREEN).height
                ),
            )
        time.sleep(0.08)
    raise AssertionError("Graph drawing area not found")


def minimap_area():
    for _ in range(30):
        for n in find_all('', 'drawing area'):
            r = n.get_extents(A.CoordType.SCREEN)
            if 130 <= r.width <= 190 and 60 <= r.height <= 110:
                return n
        time.sleep(0.08)
    raise AssertionError("Minimap drawing area not found")


def graph_click(x, y, *, drag_by=None):
    r = graph_area().get_extents(A.CoordType.SCREEN)
    origin = r.x + x, r.y + y
    end = None if drag_by is None else (origin[0] + drag_by[0], origin[1] + drag_by[1])
    pointer(*origin, end=end)


def graph_image():
    gi.require_version('Gdk', '3.0')
    from gi.repository import Gdk
    r = graph_area().get_extents(A.CoordType.SCREEN)
    return Gdk.pixbuf_get_from_window(Gdk.get_default_root_window(), r.x, r.y, r.width, r.height)


def pixel_rgb(pix, x, y):
    pixels = pix.get_pixels()
    start = y * pix.get_rowstride() + x * pix.get_n_channels()
    return tuple(pixels[start:start + 3])


def color_near(pix, x, y, which):
    goal = {
        'area': (41, 122, 110),
        'project': (79, 89, 163),
        'area_dracula': (80, 250, 123),
        'project_dracula': (189, 147, 249),
        'node_area': (66, 133, 244),
        'node_project': (76, 175, 80),
        'node_task': (255, 167, 38),
        'node_resource': (0, 188, 212),
        'bg_dracula': (40, 42, 54),
        'bg_light': (242, 245, 247),
    }[which]
    return any(
        sum(abs(a - b) for a, b in zip(pixel_rgb(pix, i, j), goal)) < 65
        for i in range(max(0, x - 3), min(pix.get_width(), x + 4))
        for j in range(max(0, y - 3), min(pix.get_height(), y + 4))
    )


def showing(name, role, root=None):
    scope = A.get_desktop(0) if root is None else root
    return any(
        n.get_name() == name
        and n.get_role_name() == role
        and n.get_state_set().contains(A.StateType.SHOWING)
        for n in tree(scope)
    )


def find_task_checkbox(task_name, root):
    btn = find(task_name, 'button', root=root)
    row = btn.get_parent()
    for i in range(row.get_child_count()):
        child = row.get_child_at_index(i)
        if child is not None and child.get_role_name() == 'check box':
            return child
    raise AssertionError(f"No check box in row for {task_name}")


def find_progress_value(project_name, expected):
    for _ in range(30):
        ws = active_tab_panel()
        btn = find(project_name, 'button', root=ws)
        entry = btn.get_parent()
        for i in range(entry.get_child_count()):
            child = entry.get_child_at_index(i)
            if child is not None and child.get_role_name() == 'progress bar':
                val = A.Value.get_current_value(child)
                if abs(val - expected) < 0.01:
                    return child
        time.sleep(0.08)
    raise AssertionError(f"Progress bar for {project_name!r} did not reach {expected}")


def create_and_move_task(database):
    tab('Areas')
    action('New area')
    # Empty-name validation
    action('Save', root=inspector_root())
    find_substr('Enter a name', 'label', root=inspector_root())
    field('Name', 'Work')
    # Invalid date validation
    field('Due date (YYYY-MM-DD)', 'not-a-date')
    action('Save', root=inspector_root())
    find_substr('YYYY-MM-DD', 'label', root=inspector_root())
    field('Due date (YYYY-MM-DD)', '')
    action('Save', root=inspector_root())
    tab('Projects')
    for project in ['Draft', 'Review']:
        action('New project')
        field('Name', project)
        choose_labeled('Area', 'Work')
        action('Save')
    tab('Tasks')
    action('New task')
    field('Name', 'Check references')
    choose_labeled('Project', 'Draft')
    action('Save')
    tasks_panel = active_tab_panel()
    find('Draft', 'button', root=tasks_panel)
    tab('Graph')
    image = graph_image()
    assert color_near(image, 392, 50, 'project')
    assert not color_near(image, 392, 88, 'project')
    graph_click(488, 46)
    assert field('Name') == 'Check references'
    choose_labeled('Project', 'Review')
    with sqlite3.connect(database) as db:
        db.execute(
            "CREATE TRIGGER fail_move BEFORE UPDATE ON tasks "
            "BEGIN SELECT RAISE(ABORT, 'temporary move failure'); END"
        )
        action('Save')
        find_substr('temporary move failure', 'label', root=inspector_root())
        assert db.execute("SELECT project_id FROM tasks").fetchall() == [(1,)]
        tab('Tasks')
        tasks_panel = active_tab_panel()
        find('Draft', 'button', root=tasks_panel)
        assert not showing('Review', 'button', root=tasks_panel)
        db.execute("DROP TRIGGER fail_move")
    action('Save')
    tab('Graph')
    image = graph_image()
    assert not color_near(image, 392, 50, 'project')
    assert color_near(image, 392, 88, 'project')
    tab('Tasks')
    tasks_panel = active_tab_panel()
    find('Review', 'button', root=tasks_panel)
    assert not showing('Draft', 'button', root=tasks_panel)


def check_moved_task():
    tab('Tasks')
    tasks_panel = active_tab_panel()
    # Search hides non-matching tasks and Reset filters restores them
    search = find_text_entry_in(tasks_panel, 0)
    assert search.set_text_contents('nonexistent')
    time.sleep(0.12)
    assert not showing('Check references', 'button', root=tasks_panel)
    find_substr('match the current filters', 'label', root=tasks_panel)
    action('Reset filters', root=tasks_panel)
    find('Check references', 'button', root=tasks_panel)
    find('Review', 'button', root=tasks_panel)
    assert not showing('Draft', 'button', root=tasks_panel)
    tab('Projects')
    projects_panel = active_tab_panel()
    find('Draft', 'button', root=projects_panel)
    find('Review', 'button', root=projects_panel)
    tab('Graph')
    image = graph_image()
    assert not color_near(image, 392, 50, 'project')
    assert color_near(image, 392, 88, 'project')
    graph_click(488, 46)
    assert field('Name') == 'Check references'
    assert combo_for_label('Project').get_name() == 'Review'


def share_and_detach_resource():
    tab('Resources')
    action('New resource')
    field('Name', 'Style guide')
    choose_labeled('Area', 'Work')
    choose_labeled('Type', 'URL')
    field('Source', 'https://example.org/style')
    insp = inspector_root()
    find('Linked projects (0)', 'label', root=insp)
    action('Draft', 'check box', root=insp)
    find('Linked projects (1)', 'label', root=insp)
    action('Review', 'check box', root=insp)
    find('Linked projects (2)', 'label', root=insp)
    action('Save', root=insp)
    res_panel = active_tab_panel()
    link = find('https://example.org/style', root=res_panel)
    assert link.get_role_name() in ('link', 'button', 'push button'), link.get_role_name()
    insp = inspector_root()
    find('Open https://example.org/style', root=insp)
    tab('Graph')
    image = graph_image()
    assert color_near(image, 300, 88, 'area')
    assert color_near(image, 385, 57, 'project')
    assert color_near(image, 385, 122, 'project')
    graph_click(488, 122)
    assert field('Name') == 'Style guide'
    assert combo_for_label('Area').get_name() == 'Work'
    insp = inspector_root()
    find('Linked projects (2)', 'label', root=insp)
    # Remove Draft using the removable chip's "×" button (first unlink button next to Draft)
    draft_chip_btn = find('Draft', 'button', root=insp)
    chip_row = draft_chip_btn.get_parent()
    unlink_btn = find('×', 'button', root=chip_row)
    assert unlink_btn.do_action(0)
    time.sleep(0.12)
    find('Linked projects (1)', 'label', root=insp)
    action('Save', root=insp)
    image = graph_image()
    assert color_near(image, 300, 88, 'area')
    assert not color_near(image, 385, 57, 'project')
    assert color_near(image, 385, 122, 'project')


def check_shared_resource(database):
    tab('Resources')
    res_panel = active_tab_panel()
    find('Work', 'button', root=res_panel)
    find('Style guide', 'button', root=res_panel)
    link = find('https://example.org/style', root=res_panel)
    assert link.get_role_name() in ('link', 'button', 'push button'), link.get_role_name()
    tab('Graph')
    image = graph_image()
    assert color_near(image, 300, 88, 'area')
    assert not color_near(image, 385, 57, 'project')
    assert color_near(image, 385, 122, 'project')
    graph_click(488, 122)
    assert field('Name') == 'Style guide'
    assert combo_for_label('Area').get_name() == 'Work'
    insp = inspector_root()
    find('Linked projects (1)', 'label', root=insp)
    assert find('Review', 'check box', root=insp).get_state_set().contains(A.StateType.CHECKED)
    assert not find('Draft', 'check box', root=insp).get_state_set().contains(A.StateType.CHECKED)
    with sqlite3.connect(database) as db:
        assert db.execute('SELECT name,area_id,resource_type,archived FROM resources').fetchall() == [
            ('Style guide', 1, 'URL', 0)
        ]
        assert db.execute('SELECT * FROM project_resources').fetchall() == [(2, 1)]


def check_polish_shell_and_graph(database):
    tab("Graph")
    find("Minimap (click or drag to pan)", "label")
    mm = minimap_area()
    mr = mm.get_extents(A.CoordType.SCREEN)
    pointer(mr.x + mr.width // 2, mr.y + mr.height // 2)
    image = graph_image()
    assert color_near(image, 60, 24, "node_area")
    assert color_near(image, 250, 24, "node_project")
    assert color_near(image, 450, 24, "node_task")
    assert color_near(image, 450, 100, "node_resource")
    assert color_near(image, 10, 10, "bg_light")

    graph_click(80, 46)
    assert field("Name") == "Work"

    # Switch theme to Dracula and verify canvas + dark link colors adapt
    action("Theme", "menu")
    action("Dracula", "radio menu item", require_showing=False)
    time.sleep(0.25)
    image = graph_image()
    assert color_near(image, 10, 10, "bg_dracula")
    assert color_near(image, 300, 88, "area_dracula")
    assert color_near(image, 385, 122, "project_dracula")

    # Hide and restore Inspector via Window -> Inspector
    action("Window", "menu")
    action("Inspector", "check menu item", require_showing=False)
    time.sleep(0.15)
    assert not showing("Name", "label", root=inspector_root())
    action("Window", "menu")
    action("Inspector", "check menu item", require_showing=False)
    time.sleep(0.15)
    assert field("Name") == "Work"

    # Settings tab shows resolved DB path and Open Data Folder button
    tab("Settings")
    settings_panel = active_tab_panel()
    find(f"Database: {database}", "label", root=settings_panel)
    find(f"Folder: {database.parent}", "label", root=settings_panel)
    find(f"Markdown notes: {database.parent / 'notes'}", "label", root=settings_panel)
    find("Open Data Folder", "button", root=settings_panel)
    find("Open Notes Folder", "button", root=settings_panel)


def check_persisted_theme_and_reset_light():
    # App restarted after Dracula was chosen -> should launch directly in Dracula
    tab("Graph")
    time.sleep(0.2)
    image = graph_image()
    assert color_near(image, 10, 10, "bg_dracula")
    # Switch back to Light for remaining baseline pixel assertions
    action("Theme", "menu")
    action("Light", "radio menu item", require_showing=False)
    time.sleep(0.25)
    image = graph_image()
    assert color_near(image, 10, 10, "bg_light")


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
    assert combo_for_label("Project").get_name() == "Review"
    choose_labeled("Urgency", "High")
    choose_labeled("Energy", "Easy - 1h")
    action("Save")
    graph_click(488, 122)
    graph_click(510, 186)
    assert field("Name") == "Check references"
    assert combo_for_label("Urgency").get_name() == "High"
    assert combo_for_label("Energy").get_name() == "Easy - 1h"
    action("Reset layout")
    graph_click(488, 46)
    assert field("Name") == "Check references"

    action("Inbox", "check box", root=inspector_root())
    action("Save")
    tab("Workspace")
    ws = active_tab_panel()
    find("2 projects • 1 task", "label", root=ws)
    find("Style guide", "button", root=ws)
    find_progress_value("Review", 0.0)
    cb = find_task_checkbox("Check references", ws)
    assert cb.do_action(0)
    time.sleep(0.15)
    find_progress_value("Review", 1.0)
    assert not showing("Check references", "button", root=ws)


def check_completion_filters_navigation_and_delete(database):
    find_progress_value("Review", 1.0)
    tab("Tasks")
    tasks_panel = active_tab_panel()
    assert not showing("Check references", "button", root=tasks_panel)
    action("Done: No", root=tasks_panel)
    find("Check references", "button", root=tasks_panel)
    action("Check references", root=tasks_panel)
    insp = inspector_root()
    assert find("Completed", "check box", root=insp).get_state_set().contains(A.StateType.CHECKED)

    # Cross-navigation Task -> Work (Area) -> calendar picker -> back to Task
    action("Work", "button", root=insp, require_showing=False)
    assert field("Name") == "Work"
    field("Category", "Engineering")
    action_tooltip("Pick due date", root=insp)
    action("OK")
    action("Save")
    insp = inspector_root()
    assert len(field("Due date (YYYY-MM-DD)")) == 10
    action("Check references", "button", root=insp, require_showing=False)
    assert field("Name") == "Check references"

    # Put back in Inbox and verify inline toggle error reverts checkbox cleanly
    action("Inbox", "check box", root=inspector_root())
    action("Save")
    tab("Workspace")
    ws = active_tab_panel()
    with sqlite3.connect(database) as db:
        db.execute(
            "CREATE TRIGGER fail_toggle BEFORE UPDATE ON tasks "
            "BEGIN SELECT RAISE(ABORT, 'toggle blocked'); END"
        )
        cb = find_task_checkbox("Check references", ws)
        assert cb.get_state_set().contains(A.StateType.CHECKED)
        assert cb.do_action(0)
        time.sleep(0.15)
        find_substr("toggle blocked", "label", root=ws)
        cb = find_task_checkbox("Check references", ws)
        assert cb.get_state_set().contains(A.StateType.CHECKED)
        db.execute("DROP TRIGGER fail_toggle")
    assert cb.do_action(0)
    time.sleep(0.15)
    cb = find_task_checkbox("Check references", ws)
    assert not cb.get_state_set().contains(A.StateType.CHECKED)

    # Delete confirmation Cancel, DB failure rollback, then confirm Delete
    tab("Projects")
    action("Review", "button", root=active_tab_panel())
    action("Delete", root=inspector_root())
    find_substr("1 task will be unassigned", "label")
    action("Cancel")
    assert showing("Review", "button", root=active_tab_panel())

    with sqlite3.connect(database) as db:
        db.execute(
            "CREATE TRIGGER fail_proj_del BEFORE DELETE ON projects "
            "BEGIN SELECT RAISE(ABORT, 'delete blocked'); END"
        )
        action("Delete", root=inspector_root())
        dlg = find("Delete project", "dialog")
        action("Delete", "button", root=dlg)
        find_substr("delete blocked", "label", root=inspector_root())
        assert db.execute("SELECT name FROM projects").fetchall() == [("Draft",), ("Review",)]
        db.execute("DROP TRIGGER fail_proj_del")

    action("Delete", root=inspector_root())
    dlg = find("Delete project", "dialog")
    action("Delete", "button", root=dlg)
    time.sleep(0.15)
    with sqlite3.connect(database) as db:
        assert db.execute("SELECT name FROM projects").fetchall() == [("Draft",)]
        assert db.execute("SELECT name, project_id, completed FROM tasks").fetchall() == [
            ("Check references", None, 0)
        ]
        assert db.execute("SELECT * FROM project_resources").fetchall() == []
        assert db.execute("SELECT name, area_id FROM resources").fetchall() == [
            ("Style guide", 1)
        ]
        assert db.execute("SELECT name, category FROM areas").fetchall() == [
            ("Work", "Engineering")
        ]


def scrolled_textviews(root):
    result = []
    for n in tree(root):
        if (
            n.get_role_name() == "text"
            and n.get_state_set().contains(A.StateType.SHOWING)
            and n.get_parent() is not None
            and n.get_parent().get_role_name() == "scroll pane"
        ):
            result.append(n)
    return result


def wait_scrolled_textview(root, idx=0):
    for _ in range(30):
        views = scrolled_textviews(root)
        if len(views) > idx:
            return views[idx]
        time.sleep(0.08)
    raise AssertionError(f"Expected scrolled textview {idx} under {root.get_name()!r}")


def find_window_id(name="Paragraph"):
    tree = subprocess.check_output(["xwininfo", "-root", "-tree"], text=True)
    for match in re.finditer(
        rf'^\s+(0x[0-9a-fA-F]+)\s+"{re.escape(name)}":', tree, re.MULTILINE
    ):
        candidate = match.group(1)
        info = subprocess.check_output(["xwininfo", "-id", candidate], text=True)
        if "Map State: IsViewable" in info and "Class: InputOutput" in info:
            return candidate
    raise AssertionError(f"Expected viewable X11 window named {name!r}")


def check_markdown_editor_create_and_sync(database, close_window):
    tab("Tasks")
    tasks_panel = active_tab_panel()
    if showing("Done: Yes", "button", root=tasks_panel):
        action("Done: Yes", root=tasks_panel)
        action("Done: All", root=tasks_panel)
    action("New task")
    field("Name", "Write spec")
    insp = inspector_root()
    insp_src = wait_scrolled_textview(insp, 0)
    assert insp_src.set_text_contents("Initial quarterly audit")
    time.sleep(0.15)
    find("*Unsaved", "label", root=insp)
    action_tooltip("Open in Editor tab", "button", root=insp)
    time.sleep(0.15)
    editor_panel = active_tab_panel()
    editor_src = wait_scrolled_textview(editor_panel, 0)
    assert A.Text.get_text(editor_src, 0, -1) == "Initial quarterly audit"
    find("*Unsaved", "label", root=editor_panel)
    # Save new task via Inspector Save button (persists notes with record)
    action("Save", "button", root=inspector_root())
    time.sleep(0.2)
    assert not showing("*Unsaved", "label", root=editor_panel)
    # Use toolbar to toggle Heading formatting in Editor tab
    editor_src = wait_scrolled_textview(editor_panel, 0)
    assert editor_src.set_text_contents("Launch plan")
    time.sleep(0.15)
    find("*Unsaved", "label", root=editor_panel)
    action("H", "button", root=editor_panel)
    time.sleep(0.25)
    assert A.Text.get_text(editor_src, 0, -1) == "# Launch plan"
    # Check Split preview renders heading text without raw "# "
    preview = wait_scrolled_textview(editor_panel, 1)
    preview_text = A.Text.get_text(preview, 0, -1)
    assert "Launch plan" in preview_text
    assert not preview_text.startswith("# ")
    # Save failure preserves draft and *Unsaved
    assert editor_src.set_text_contents("# Quarterly audit\n- [ ] Ship v4")
    time.sleep(0.15)
    with sqlite3.connect(database) as db:
        db.execute(
            "CREATE TRIGGER fail_notes_save BEFORE UPDATE OF notes ON tasks "
            "BEGIN SELECT RAISE(ABORT, 'notes blocked'); END"
        )
        action("Save", "button", root=editor_panel)
        time.sleep(0.15)
        find_substr("notes blocked", "label", root=editor_panel)
        assert A.Text.get_text(editor_src, 0, -1) == "# Quarterly audit\n- [ ] Ship v4"
        find("*Unsaved", "label", root=editor_panel)
        db.execute("DROP TRIGGER fail_notes_save")
    # Explicit save via File -> Save Notes clears *Unsaved
    action("File", "menu")
    action("Save Notes", "menu item", require_showing=False)
    time.sleep(0.2)
    assert not showing("*Unsaved", "label", root=editor_panel)
    # Verify Preview mode renders task checkbox and Edit/Split/Preview toggles work
    action_tooltip("Preview only", "toggle button", root=editor_panel)
    time.sleep(0.25)
    preview = wait_scrolled_textview(editor_panel, 0)
    preview_text = A.Text.get_text(preview, 0, -1)
    assert "Quarterly audit" in preview_text
    assert "☐" in preview_text
    # Theme switch while viewing Markdown preview
    action("Theme", "menu")
    action("Dracula", "radio menu item", require_showing=False)
    time.sleep(0.2)
    action("Theme", "menu")
    action("Light", "radio menu item", require_showing=False)
    time.sleep(0.2)
    action_tooltip("Split view", "toggle button", root=editor_panel)
    time.sleep(0.15)
    # Search by notes text on Tasks tab
    tab("Tasks")
    tasks_panel = active_tab_panel()
    search = find_text_entry_in(tasks_panel, 0)
    assert search.set_text_contents("quarterly")
    time.sleep(0.15)
    find("Write spec", "button", root=tasks_panel)
    assert not showing("Check references", "button", root=tasks_panel)
    assert search.set_text_contents("")
    time.sleep(0.15)
    find("Check references", "button", root=tasks_panel)
    # Unsaved-changes guard on record switch: Cancel preserves draft, Discard proceeds
    insp = inspector_root()
    insp_src = wait_scrolled_textview(insp, 0)
    assert insp_src.set_text_contents("Temporary unsaved edit")
    time.sleep(0.15)
    find("*Unsaved", "label", root=insp)
    action("Check references", "button", root=tasks_panel)
    dlg = find("Unsaved notes", "dialog")
    action("Cancel", "button", root=dlg)
    time.sleep(0.15)
    assert field("Name") == "Write spec"
    assert A.Text.get_text(wait_scrolled_textview(inspector_root(), 0), 0, -1) == "Temporary unsaved edit"
    # Unsaved-changes guard on window close: Cancel keeps window alive
    window_id = find_window_id("Paragraph")
    subprocess.run([close_window, window_id], check=True)
    dlg = find("Unsaved notes", "dialog")
    action("Cancel", "button", root=dlg)
    time.sleep(0.15)
    assert field("Name") == "Write spec"
    # Discard allows switching to another record and preserves saved notes on Write spec
    action("Check references", "button", root=tasks_panel)
    dlg = find("Unsaved notes", "dialog")
    action("Discard", "button", root=dlg)
    time.sleep(0.15)
    assert field("Name") == "Check references"


def check_markdown_notes_persisted(database):
    tab("Tasks")
    action("Write spec", "button", root=active_tab_panel())
    insp_src = wait_scrolled_textview(inspector_root(), 0)
    assert A.Text.get_text(insp_src, 0, -1) == "# Quarterly audit\n- [ ] Ship v4"
    with sqlite3.connect(database) as db:
        rows = db.execute("SELECT name, notes FROM tasks WHERE name='Write spec'").fetchall()
        assert rows == [("Write spec", "# Quarterly audit\n- [ ] Ship v4")]
        version = db.execute("PRAGMA user_version").fetchone()[0]
        assert version == 4
    md_files = list((database.parent / "notes" / "tasks").glob("*-write-spec.md"))
    assert len(md_files) == 1, md_files
    assert md_files[0].read_text() == "# Quarterly audit\n- [ ] Ship v4"


def run_desktop(executable, database, close_window, *scenarios):
    env = dict(os.environ, PARAGRAPH_DB=str(database))
    with subprocess.Popen([executable], env=env) as app:
        try:
            find("Paragraph", "frame")
            for scenario in scenarios:
                scenario()
                name = scenario.func.__name__ if isinstance(scenario, partial) else scenario.__name__
                print(f"Passed {name}", flush=True)
            window_id = find_window_id("Paragraph")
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
        run_desktop(
            executable,
            database,
            close_window,
            partial(check_shared_resource, database),
            partial(check_polish_shell_and_graph, database),
        )
        run_desktop(
            executable,
            database,
            close_window,
            check_persisted_theme_and_reset_light,
            drag_and_complete_task,
        )
        run_desktop(
            executable,
            database,
            close_window,
            partial(check_completion_filters_navigation_and_delete, database),
            partial(check_markdown_editor_create_and_sync, database, close_window),
        )
        run_desktop(
            executable,
            database,
            close_window,
            partial(check_markdown_notes_persisted, database),
        )


if __name__ == "__main__":
    main()
