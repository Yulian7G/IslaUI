#!/bin/bash
# Gestión de red (Wi-Fi y Ethernet) para el centro de control.
# Uso: wifi.sh list | eth-list | rescan | connect <ssid> [clave] | disconnect | forget <ssid> | eth-up <dev> | eth-down <dev>
export LC_ALL=C.UTF-8 LANGUAGE=C
print_eth() {
    while IFS=: read -r dev type state; do
        [ "$type" = "ethernet" ] && [ "$state" != "unmanaged" ] && [ -n "$dev" ] || continue
        info=$(nmcli -t -f GENERAL.STATE,GENERAL.CONNECTION,GENERAL.HWADDR,WIRED-PROPERTIES.CARRIER,CAPABILITIES.SPEED,IP4.ADDRESS device show "$dev" 2>/dev/null)
        st=""; conn=""; mac=""; carrier="0"; speed=""; ip4=""
        while IFS= read -r l; do
            k="${l%%:*}"; v="${l#*:}"
            case "$k" in
                GENERAL.STATE) [[ "$v" == 100* ]] && st="1" || st="0" ;;
                GENERAL.CONNECTION) conn="${v//\\:/:}"; [ "$conn" = "--" ] && conn="" ;;
                GENERAL.HWADDR) mac="${v//\\:/:}" ;;
                WIRED-PROPERTIES.CARRIER) [ "$v" = "on" ] && carrier="1" ;;
                CAPABILITIES.SPEED) speed="$v" ;;
                IP4.ADDRESS*) [ -z "$ip4" ] && ip4="${v%%/*}" ;;
            esac
        done <<< "$info"
        echo "E|$dev|${st:-0}|$carrier|$speed|$ip4|$mac|$conn"
    done < <(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null)
}
cmd="$1"; shift
case "$cmd" in
info)
    # I|clave|valor de la red Wi-Fi en uso
    dev=$(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
    [ -n "$dev" ] || exit 0
    conn=$(nmcli -g GENERAL.CONNECTION device show "$dev" 2>/dev/null); conn="${conn//\\:/:}"
    [ -n "$conn" ] && [ "$conn" != "--" ] || exit 0
    echo "I|conexion|$conn"
    ip=$(nmcli -g IP4.ADDRESS device show "$dev" 2>/dev/null); ip="${ip%% *}"; echo "I|ip|${ip%%/*}"
    echo "I|puerta|$(nmcli -g IP4.GATEWAY device show "$dev" 2>/dev/null)"
    dns=$(nmcli -g IP4.DNS device show "$dev" 2>/dev/null); echo "I|dns|${dns// | /, }"
    echo "I|auto|$(nmcli -g connection.autoconnect connection show id "$conn" 2>/dev/null)"
    nmcli -t -f IN-USE,FREQ,RATE,SIGNAL dev wifi list 2>/dev/null | while IFS=: read -r uso freq rate signal; do
        [ "$uso" = "*" ] || continue
        f="${freq%% *}"; banda="2.4 GHz"; [ "${f:-0}" -ge 4900 ] && banda="5 GHz"; [ "${f:-0}" -ge 5925 ] && banda="6 GHz"
        echo "I|banda|$banda"; echo "I|velocidad|$rate"; echo "I|senal|$signal"
        break
    done
    ;;
password|copy)
    # la contraseña guardada de una conexión; «copy» la deja en el portapapeles sin enseñarla
    pw=$(timeout 20 nmcli -s -g 802-11-wireless-security.psk connection show id "$1" 2>/dev/null)
    [ -n "$pw" ] || exit 1
    if [ "$cmd" = password ]; then
        printf '%s\n' "$pw"
    elif command -v wl-copy >/dev/null 2>&1; then
        printf '%s' "$pw" | wl-copy >/dev/null 2>&1
    else
        busctl --user call org.kde.klipper /klipper org.kde.klipper.klipper setClipboardContents s "$pw" >/dev/null 2>&1
    fi
    ;;
autoconnect)
    nmcli connection modify id "$1" connection.autoconnect "$2" 2>&1
    ;;
hidden)
    if [ -n "$2" ]; then
        timeout 30 nmcli dev wifi connect "$1" password "$2" hidden yes 2>&1
    else
        timeout 30 nmcli dev wifi connect "$1" hidden yes 2>&1
    fi
    ;;
punto)
    # H|encendido|nombre|clave  del punto de acceso de IslaUI
    if nmcli -t -f NAME connection show --active 2>/dev/null | grep -qx IslaUI-Compartir; then
        echo "H|1|$(nmcli -g 802-11-wireless.ssid connection show id IslaUI-Compartir 2>/dev/null)|$(timeout 10 nmcli -s -g 802-11-wireless-security.psk connection show id IslaUI-Compartir 2>/dev/null)"
    else
        echo "H|0||"
    fi
    ;;
punto-on)
    dev=$(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
    [ -n "$dev" ] || exit 1
    clave="$2"
    [ "${#clave}" -ge 8 ] || clave=$(tr -dc 'a-z2-9' < /dev/urandom | head -c 10)
    nmcli connection delete id IslaUI-Compartir >/dev/null 2>&1
    timeout 30 nmcli dev wifi hotspot ifname "$dev" con-name IslaUI-Compartir ssid "${1:-IslaUI}" password "$clave" 2>&1 || exit 1
    # que no se encienda sola al arrancar
    nmcli connection modify id IslaUI-Compartir connection.autoconnect no >/dev/null 2>&1
    ;;
punto-off)
    nmcli connection down id IslaUI-Compartir 2>&1
    ;;
eth-list)
    print_eth
    ;;
list)
    # E|dev|conectada|carrier|velocidad|ip4|mac|conexion
    print_eth

    # K|nombre            -> conexiones guardadas
    # N|activa|señal|seguridad|ssid
    nmcli -t -f NAME,TYPE connection show 2>/dev/null | while IFS= read -r l; do
        t="${l##*:}"; n="${l%:*}"
        [ "$t" = "802-11-wireless" ] && echo "K|${n//\\:/:}"
    done
    declare -A best act sec
    while IFS= read -r l; do
        # IN-USE:SIGNAL:SECURITY:SSID (el SSID puede contener ":")
        IFS=: read -r inuse signal security ssid <<< "$l"
        ssid="${ssid//\\:/:}"
        [ -n "$ssid" ] || continue
        [ "$inuse" = "*" ] && act["$ssid"]=1
        if [ -z "${best[$ssid]}" ] || [ "${signal:-0}" -gt "${best[$ssid]}" ] 2>/dev/null; then
            best["$ssid"]="${signal:-0}"; sec["$ssid"]="$security"
        fi
    done < <(nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list 2>/dev/null)
    for s in "${!best[@]}"; do
        echo "N|${act[$s]:-0}|${best[$s]}|${sec[$s]}|$s"
    done
    ;;
rescan)
    nmcli dev wifi rescan 2>/dev/null
    ;;
connect)
    ssid="$1"; pw="$2"
    if [ -n "$pw" ]; then
        timeout 30 nmcli dev wifi connect "$ssid" password "$pw" 2>&1
    else
        timeout 30 nmcli dev wifi connect "$ssid" 2>&1
    fi
    ;;
disconnect)
    dev=$(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: '$2=="wifi"{print $1; exit}')
    [ -n "$dev" ] && nmcli dev disconnect "$dev" 2>&1
    ;;
eth-up)
    dev="$1"
    [ -n "$dev" ] && timeout 15 nmcli -w 2 dev connect "$dev" 2>&1
    ;;
eth-down)
    dev="$1"
    [ -n "$dev" ] && timeout 15 nmcli -w 2 dev disconnect "$dev" 2>&1
    ;;
forget)
    nmcli connection delete id "$1" 2>&1
    ;;
esac
