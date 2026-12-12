# Layout of the disk image, for https://dmgbuild.readthedocs.io
import os

app = defines["app"]  # noqa: F821 (dmgbuild provides it)
here = defines["here"]  # noqa: F821

files = [app]
symlinks = {"Applications": "/Applications"}
format = "ULFO"
background = os.path.join(here, "background.tiff")
badge_icon = None
icon = os.path.join(app, "Contents", "Resources", "AppIcon.icns")
window_rect = ((200, 160), (660, 448))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {os.path.basename(app): (180, 210), "Applications": (480, 210)}
