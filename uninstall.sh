#!/system/bin/sh
# KernelSU may run this hook before the package manager is available.
# Load the functions first. No script is installed outside this module.
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
. ./runtime.sh || exit 1
cw_module=$PWD
(
    trap '' HUP
    cd / || exit 1
    # Finite, removal-only wait. Never block the boot sequence.
    for delay in 0 3 6 12 20 30 60 90 120 180; do
        [ "$delay" = 0 ] || sleep "$delay"
        [ "$(/system/bin/getprop sys.boot_completed)" = 1 ] || continue
        if [ -f "$cw_module/module.prop" ] && [ ! -e "$cw_module/remove" ]; then exit 0; fi
        if cw_verified; then
            cw_cmd activity force-stop --user 0 "$cw_pkg" >/dev/null
            cw_cmd package revoke --user 0 "$cw_pkg" "$cw_permission" >/dev/null && exit 0
        fi
        case "$cw_error" in NO_PACKAGE|APK_DIFF) exit 0 ;; esac
    done
) </dev/null >/dev/null 2>&1 &
exit 0
