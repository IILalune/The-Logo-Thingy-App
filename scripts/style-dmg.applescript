on run argv
    set volumePath to POSIX file (item 1 of argv) as alias
    set appName to item 2 of argv
    tell application "Finder"
        open volumePath
        set installerWindow to container window of volumePath
        set current view of installerWindow to icon view
        set toolbar visible of installerWindow to false
        set statusbar visible of installerWindow to false
        set bounds of installerWindow to {180, 120, 820, 520}
        set viewOptions to icon view options of installerWindow
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set text size of viewOptions to 12
        set background picture of viewOptions to file ".background:welcome.png" of volumePath
        set position of item appName of volumePath to {130, 220}
        set position of item "Manual.html" of volumePath to {320, 220}
        set position of item "Applications" of volumePath to {510, 220}
        update volumePath without registering applications
        delay 2
        close installerWindow
    end tell
end run
