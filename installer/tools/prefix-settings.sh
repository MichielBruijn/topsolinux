# Shared by the installer and the TopSolid AppImage (sourced; needs WINE and WINEPREFIX)
#
# Settings the installer puts in the prefix, by level. A prefix made by an older version gets the
# levels it misses on its next start, each once, so the user's own changes to earlier settings stay
# (re-importing tweaks.reg would reset their SpaceMouse speeds, for example).
# A new setting: add settings_N with the next N and raise SETTINGS_LEVEL. Never change an existing level.
# Settings that should follow the desktop on every start (scale, formats) belong in topsolinux-run.
SETTINGS_LEVEL=10

# 1.6.5: the installer's settings up to here (tweaks.reg, DLL overrides, crash dialog)
settings_1() { :; }

# 1.6.25: the window manager gives the keyboard focus itself; with WM_TAKE_FOCUS, mutter's request was
# sometimes ignored and keys went to another program
settings_2() { "$WINE" reg add 'HKCU\Software\Wine\X11 Driver' /v UseTakeFocus /d N /f >/dev/null 2>&1; }

# 1.6.34: undo 1.6.33's ServicesPipeTimeout of 60 seconds (never released): SQL Server's first start then
# hung for the whole minute instead of 10 seconds before the starter started it again
settings_3()
{
    "$WINE" reg delete 'HKLM\System\CurrentControlSet\Control' /v ServicesPipeTimeout /f >/dev/null 2>&1
    return 0
}

# 1.6.34: SQL Server starts SamSs while it starts itself. Wine names the control pipe of a service process
# after a counter that SamSs's process then moves on, so SQL Server opened SamSs's pipe and its start
# failed after 10 seconds (the starter's retry started it). Started as a dependency, SamSs runs already
settings_4()
{
    "$WINE" reg add 'HKLM\System\CurrentControlSet\Services\MSSQL$SQLTOPSOLID' /v DependOnService /t REG_MULTI_SZ \
        /d SamSs /f >/dev/null 2>&1
}

# TopSolid's first start turns hardware rendering off on any GPU but NVIDIA or AMD Pro (Intel, Radeon) and
# draws with its own Mesa on the CPU (bin/mesadrv) instead. Realistic rendering and environments need the GPU,
# so they were greyed out or left trails. Wine's OpenGL works on Intel and Radeon: the check is done, hardware on.
hardware_rendering()
{
    local d conf
    for d in "$WINEPREFIX/drive_c/Program Files/TOPSOLID/TopSolid 7."*; do
        [ -d "$d" ] || continue
        conf="$WINEPREFIX/drive_c/ProgramData/TOPSOLID/TopSolid/${d##*TopSolid }/TopSolid/Kernel/SX"
        mkdir -p "$conf" &&
            python3 "$TOOLS/userconfig.py" "$conf/Config.ConfigData.xml" TopSolid/Kernel/WG/Application \
                GraphicCardCompatibilityCheckDone Bool True &&
            python3 "$TOOLS/userconfig.py" "$conf/Config.ConfigData.xml" TopSolid/Kernel/GR/GL/State \
                SoftwareRendering Bool False || return 1
    done
}

# 1.6.40: hardware rendering, also when TopSolid turned it off (see hardware_rendering)
settings_5() { hardware_rendering; }

# Z: is the home folder, so file dialogs start close to the user's files (Wine's default is /); Y: keeps
# the rest of the system (USB sticks, mounts) reachable
home_drive()
{
    ln -sfn "$HOME" "$WINEPREFIX/dosdevices/z:" || return 1
    [ -e "$WINEPREFIX/dosdevices/y:" ] || [ -L "$WINEPREFIX/dosdevices/y:" ] || ln -s / "$WINEPREFIX/dosdevices/y:"
    return 0
}

# 1.6.41: Z: is the home folder (see home_drive)
settings_6() { home_drive; }

# 1.6.41: text and rich text documents open in the desktop's programs instead of Wine's Notepad and WordPad
# (Wine patch 76 does that for images, and for these in a new prefix; wine.inf doesn't overwrite them)
settings_7()
{
    local c
    for c in txtfile inifile rtffile wrifile; do
        "$WINE" reg add "HKLM\Software\Classes\\$c\shell\open\command" /ve \
            /d '"C:\windows\system32\winebrowser.exe" "%1"' /f >/dev/null 2>&1 || return 1
    done
}

# Windows 10's padded border (4 pixels) around resizable windows; Wine has none. TopSolid draws its own frame and
# takes the width of its resize edges from the frame it got, minus 3 pixels: without it the top edge was 1 pixel
# high and the bottom one hidden under the status bar, so the window could hardly be resized vertically
resize_border()
{
    "$WINE" reg add 'HKCU\Control Panel\Desktop\WindowMetrics' /v PaddedBorderWidth /d -60 /f >/dev/null 2>&1
}

# 1.6.42: Windows 10's resize border (see resize_border)
settings_8() { resize_border; }

# Wine's HID bus asks SDL for game controllers, and SDL looks for them about a thousand times a second, also
# while nothing is plugged in. TopSolid uses no game controllers; the SpaceMouse goes through spacenavd.
# The HID bus reads it when it starts: in a prefix that was running already, from the next start
no_game_controllers()
{
    "$WINE" reg add 'HKLM\System\CurrentControlSet\Services\winebus' /v 'Enable SDL' /t REG_DWORD /d 0 /f >/dev/null 2>&1
}

# 1.6.50: no game controllers (see no_game_controllers)
settings_9() { no_game_controllers; }

# Without a tray on the desktop (GNOME) Wine shows tray icons, such as those of the background services, in a
# little window of its own that stays after TopSolid closed. A tray that is there (KDE) still gets them
no_systray_window()
{
    "$WINE" reg add 'HKCU\Software\Wine\Explorer' /v ShowSystray /t REG_DWORD /d 0 /f >/dev/null 2>&1
}

# 1.6.59: no tray window (see no_systray_window)
settings_10() { no_systray_window; }

# the level of the prefix, 0 for one made before levels existed
settings_level() { local l; l="$(cat "$WINEPREFIX/.topsolinux-settings" 2>/dev/null)"; echo "${l:-0}"; }

# bring the prefix up to SETTINGS_LEVEL; one made by a newer version is left as it is
update_settings()
{
    local level
    level="$(settings_level)"
    while [ "$level" -lt "$SETTINGS_LEVEL" ]; do
        level=$((level + 1))
        "settings_$level" || return 1
        echo "$level" > "$WINEPREFIX/.topsolinux-settings"
    done
}

# a new installation has all settings
settings_done() { echo "$SETTINGS_LEVEL" > "$WINEPREFIX/.topsolinux-settings"; }
