from pathlib import Path
import sys
from ds_store import DSStore
from mac_alias import Alias
root = Path(sys.argv[1])
background = Alias.for_file(str(root / '.background/background.tiff'))
if background.target.posix_path != b'/.background/background.tiff':
    raise ValueError(f'Background alias is not volume-relative: {background.target.posix_path!r}')
with DSStore.open(str(root / '.DS_Store'), 'w+') as store:
    store['.']['bwsp'] = {'ShowStatusBar': False, 'ShowTabView': False, 'ShowToolbar': False, 'ShowPathbar': False, 'ShowSidebar': False, 'ContainerShowSidebar': False, 'PreviewPaneVisibility': False, 'SidebarWidth': 0, 'WindowBounds': '{{160, 160}, {640, 400}}'}
    store['.']['icvp'] = {'viewOptionsVersion': 1, 'backgroundColorRed': 1.0, 'backgroundColorGreen': 1.0, 'backgroundColorBlue': 1.0, 'scrollPositionX': 0.0, 'scrollPositionY': 0.0, 'backgroundType': 2, 'backgroundImageAlias': background.to_bytes(), 'iconSize': 96.0, 'textSize': 14.0, 'gridSpacing': 100.0, 'gridOffsetX': 0.0, 'gridOffsetY': 0.0, 'arrangeBy': 'none', 'showIconPreview': True, 'showItemInfo': False, 'labelOnBottom': True}
    store['.']['vSrn'] = ('long', 1)
    store['.']['icvl'] = ('type', b'icnv')
    store['CMD En-Ru Light.app']['Iloc'] = (160, 200)
    store['Applications']['Iloc'] = (480, 200)
