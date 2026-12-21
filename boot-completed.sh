#!/system/bin/sh
case "$0" in */*) cd "${0%/*}" || exit 1 ;; esac
. ./runtime.sh || exit 1
# One start on a normal boot. No sleeping parent, watchdog or polling.
for delay in 0 4 15 45; do
    [ "$delay" = 0 ] || sleep "$delay"
    cw_enabled || exit 0
    cw_verified && cw_start && exit 0
    case "$cw_error" in APK_DIFF|PACKAGE_DENIED|DISABLED) break ;; esac
done
echo "CaptionWatch: $cw_error" >&2
exit 1
