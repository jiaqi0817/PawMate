from pathlib import Path
root=Path.cwd()
app=root/'爪印伙伴.app'
files=[str(app)]
symlinks={'Applications':'/Applications'}
format='UDZO'
size='32m'
filesystem='HFS+'
icon=str(app/'Contents/Resources/Star.icns')
background=str(root/'.build/share/window.png')
icon_locations={app.name:(173,220),'Applications':(503,220)}
# The app bundle must keep its signed attributes intact.
hide_extensions=[]
window_rect=((176,110),(676,424))
icon_size=112
text_size=14
arrange_by=None
show_status_bar=False
show_tab_view=False
show_pathbar=False
show_toolbar=False
show_sidebar=False
show_icon_preview=False
show_item_info=False
default_view='icon-view'
include_icon_view_settings=True
include_list_view_settings=False

