#!/bin/sh
# 1 si Spectacle está grabando la pantalla: solo entonces pone su icono en la bandeja
lista=$(busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems 2>/dev/null)
for e in $(printf '%s' "$lista" | grep -o '"[^"]*"' | tr -d '"'); do
    pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s "${e%%/*}" 2>/dev/null | awk '{print $2}')
    [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = spectacle ] && { echo 1; exit 0; }
done
echo 0
