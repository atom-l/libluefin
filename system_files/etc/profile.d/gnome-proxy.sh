# shellcheck shell=bash
# Login shells sync only on GNOME. The Brew wrapper opts in as the brew owner,
# who may have saved desktop settings even when there is no active session.
_libluefin_sync_proxy() {
    local mode kind host port bypass same http='' https='' socks=''
    case "${XDG_CURRENT_DESKTOP:-}" in
        *GNOME*) ;;
        *) [ "${LIBLUEFIN_BREW_PROXY:-}" = 1 ] || return 0 ;;
    esac
    command -v gsettings >/dev/null 2>&1 || return 0
    mode=$(gsettings get org.gnome.system.proxy mode 2>/dev/null) || return 0
    case "$mode" in
        "'manual'") ;;
        "'none'"|"'auto'")
            unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY no_proxy NO_PROXY
            return 0 ;;
        *) return 0 ;;
    esac

    # Do not partially replace the environment if a settings query fails.
    for kind in http https socks; do
        host=$(gsettings get "org.gnome.system.proxy.$kind" host 2>/dev/null) || return 0
        host=${host#\'}; host=${host%\'}
        [ -n "$host" ] || continue
        port=$(gsettings get "org.gnome.system.proxy.$kind" port 2>/dev/null) || return 0
        case "$port" in ''|0|*[!0-9]*) continue ;; esac
        case "$host" in \[*\]) ;; *:*) host="[$host]" ;; esac
        case "$kind" in
            http)  http="http://$host:$port" ;;
            https) https="http://$host:$port" ;;
            socks) socks="socks5h://$host:$port" ;;
        esac
    done
    same=$(gsettings get org.gnome.system.proxy use-same-proxy 2>/dev/null) || return 0
    bypass=$(gsettings get org.gnome.system.proxy ignore-hosts 2>/dev/null) || return 0
    # Read quoted GVariant strings individually. A comma, space or bare star
    # inside one GNOME entry must not turn into extra libcurl bypass rules.
    bypass=$(printf '%s\n' "$bypass" | LC_ALL=C awk '
        {
            sub(/^@as /, "")
            if ($0 !~ /^\[.*\]$/) exit 1
            rest = substr($0, 2, length($0) - 2)
            while (length(rest)) {
                if (!match(rest, /^(\047([^\047\\]|\\.)*\047|"([^"\\]|\\.)*")/)) exit 1
                host = substr(rest, 2, RLENGTH - 2)
                rest = substr(rest, RLENGTH + 1)
                if (length(rest) && !sub(/^,[[:space:]]*/, "", rest)) exit 1
                sub(/^\*\./, ".", host)
                if (host ~ /^\[[0-9A-Fa-f:.]+\]$/) host = substr(host, 2, length(host) - 2)
                # DNS suffix / IPv4, IPv4 CIDR, or IPv6 with optional CIDR.
                # A port-qualified exemption cannot be represented by NO_PROXY.
                if (host ~ /^\.?[[:alnum:]_-]+(\.[[:alnum:]_-]+)*\.?$/ ||
                    host ~ /^[0-9]+(\.[0-9]+){3}\/[0-9]+$/ ||
                    (host ~ /:.*:/ && host ~ /^[[:xdigit:].:]+(\/[0-9]+)?$/)) {
                    out = out (length(out) ? "," : "") host
                }
            }
            print out
        }') || return 0

    # GNOME uses HTTP for HTTPS when there is no separate HTTPS endpoint.
    https=${https:-$http}
    if [ -z "$socks" ] && [ "$same" = true ]; then socks=$http; fi
    unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY no_proxy NO_PROXY
    if [ -n "$http" ]; then export http_proxy="$http" HTTP_PROXY="$http"; fi
    if [ -n "$https" ]; then export https_proxy="$https" HTTPS_PROXY="$https"; fi
    if [ -n "$socks" ]; then export all_proxy="$socks" ALL_PROXY="$socks"; fi
    if [ -n "$bypass" ]; then export no_proxy="$bypass" NO_PROXY="$bypass"; fi
}
_libluefin_sync_proxy
unset -f _libluefin_sync_proxy
