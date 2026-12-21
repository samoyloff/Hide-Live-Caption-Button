#!/system/bin/sh
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
. ./launch.sh || exit 1
# Limited boot retries only. Nothing runs on a timer after successful startup.
for delay in 0 4 12 30; do
    enabled || exit 0
    [ "$delay" = 0 ] || sleep "$delay"
    attempt boot && exit 0
    rc=$?
    case "$rc" in 3|4) exit "$rc" ;; esac
    read_state
    case "$state" in APK_DIFF|STOPPED|NO_HANDLER) exit 1 ;; esac
done
exit 1
