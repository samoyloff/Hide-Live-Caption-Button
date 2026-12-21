#!/system/bin/sh
# Sourced only from the module directory, never from application storage.
# Shared constants below are also referenced from launch.sh.
umask 077
cw_pkg=local.captionwatch.volume
cw_dir=/data/user_de/0/local.captionwatch.volume
cw_key=odi_captions_volume_ui_enabled
cw_want=4b166d8c67f609e6181e416c74d7cff57041ea1e852688359b5b38b2461279c2

# shellcheck disable=SC2034  # Constants consumed in the other module scripts.
readonly cw_pkg cw_dir cw_key cw_want

enabled() {
    [ -f module.prop ] && [ ! -e remove ] && [ ! -e disable ] && [ ! -e update ]
}

# Use via command substitution. Pass only /dev/null and a pipe to system services.
android_cmd() {
    /system/bin/cmd "$@" </dev/null 2>&1
}

key_value() {
    raw_value=$(android_cmd settings --user 0 get secure "$cw_key") || return 1
    case "$raw_value" in
        0|1|null) printf '%s\n' "$raw_value" ;;
        *) printf '%s\n' "$raw_value" | tr -d '\r' | awk '/^(0|1|null)$/ {v=$0; n++} END{if(n==1) print v; else exit 1}' ;;
    esac
}

read_state() {
    state=OFF events=0 fixes=0
    if [ -s observer.state ]; then
        read -r state events fixes <observer.state || state=OFF
        case "$events" in ''|*[!0-9]*) events=0 ;; esac
        case "$fixes" in ''|*[!0-9]*) fixes=0 ;; esac
    fi
}

write_state() {
    state=$1
    printf '%s %s %s\n' "$state" "$events" "$fixes" >"observer.$$.tmp" &&
        mv -f "observer.$$.tmp" observer.state
}
