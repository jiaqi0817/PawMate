# Source from the Windows project root. This test prefix is project-local.
export WINEPREFIX="$PWD/.build/testprefix"
export WINE_BIN="$PWD/.build/wine/Wine Stable.app/Contents/Resources/wine/bin"
export WINEDLLOVERRIDES="mscoree,mshtml,winemenubuilder.exe=d"
export WINEDEBUG=-all
export PATH="$WINE_BIN:$PATH"
export MVK_CONFIG_LOG_LEVEL=0
