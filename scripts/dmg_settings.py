import os

app_path = defines.get("app", "build/TokenStats.app")
background_path = defines.get("background", "Resources/dmg-background.tiff")
icon_path = defines.get("icon", "Resources/AppIcon.icns")

format = "UDZO"
compression_level = 9
size = None

files = [app_path]
symlinks = {"Applications": "/Applications"}

if os.path.exists(icon_path):
    icon = icon_path

if os.path.exists(background_path):
    background = background_path

show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
sidebar_width = 180

window_rect = ((200, 140), (600, 412))
default_view = "icon-view"
show_icon_preview = False

icon_size = 96
text_size = 13
icon_locations = {
    "TokenStats.app": (168, 204),
    "Applications": (432, 204),
}
