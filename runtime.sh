#!/system/bin/sh
# Shared by the installer, boot, diagnostics and the removal hook.
# shellcheck disable=SC2034
cw_pkg=local.captionwatch.volume
cw_component=local.captionwatch.volume/.WatchService
cw_permission=android.permission.WRITE_SECURE_SETTINGS
cw_sha=4c68de263391efe741e8acdedfb114d81bc9d3ddbafddc5f654ad179fc5ae711
cw_key=odi_captions_volume_ui_enabled

cw_enabled() {
    [ -s module.prop ] && [ ! -e remove ] && [ ! -e disable ] && [ ! -e update ]
}

# Use via command substitution. Binder must not inherit a log in /data/adb.
cw_cmd() {
    /system/bin/cmd "$@" </dev/null 2>&1
}

cw_hash_matches() {
    [ -f "$1" ] && cw_digest=$(sha256sum "$1" 2>/dev/null) &&
        [ "${cw_digest%% *}" = "$cw_sha" ]
}

# Accept exactly one APK, no split packages. Never source any app files.
cw_resolve() {
    printf '%s\n' "$1" | awk '
        {sub(/\r$/, ""); sub(/^[ \t]+/, ""); sub(/[ \t]+$/, "")}
        /^package:\// {n++; if (/\/base[.]apk$/) path=substr($0,9)}
        END {if(n==1 && path!="") print path; else if(n>1) print "SPLIT"}'
}

cw_verified() {
    cw_error=NO_PACKAGE
    cw_reply=$(cw_cmd package path --user 0 "$cw_pkg")
    cw_path=$(cw_resolve "$cw_reply")
    if [ -z "$cw_path" ]; then
        cw_alt=$(/system/bin/pm path --user 0 "$cw_pkg" </dev/null 2>&1)
        cw_path=$(cw_resolve "$cw_alt")
        if [ -z "$cw_path" ]; then
            case "$cw_reply $cw_alt" in
                *'Broken pipe'*|*'calling service'*|*'find service'*|*'DeadObjectException'*) cw_error=PACKAGE_SERVICE ;;
                *'Permission'*|*'SecurityException'*) cw_error=PACKAGE_DENIED ;;
            esac
            return 1
        fi
    fi
    cw_error=APK_DIFF
    [ "$cw_path" != SPLIT ] && cw_hash_matches "$cw_path" || return 1
    cw_error=''
}

cw_start() {
    cw_enabled || { cw_error=DISABLED; return 1; }
    cw_error=SERVICE_ERROR
    cw_reply=$(cw_cmd activity start-foreground-service --user 0 -n "$cw_component") || return 1
    case "$cw_reply" in
        *'Error:'*|*'Exception'*|*'Permission Denial'*|*'not allowed'*) return 1 ;;
    esac
    cw_error=''
}

# Only run on request. The service prints four fixed fields, never shell code.
cw_status() {
    cw_status_line=$(/system/bin/dumpsys -t 5 activity --user 0 service "$cw_component" </dev/null 2>&1 |
      awk '$1=="CW3" && NF==5 && $2~/^[A-Z_]+$/ && $3~/^[0-9]+$/ && $4~/^[0-9]+$/ && $5~/^[0-9]+$/ {print $2,$3,$4,$5}')
    [ -n "$cw_status_line" ] || return 1
    read -r cw_state cw_events cw_fixes cw_errors <<FIELDS
$cw_status_line
FIELDS
}

cw_key_value() {
    cw_value=$(cw_cmd settings --user 0 get secure "$cw_key") || return 1
    case "$cw_value" in
        0|1|null) printf '%s\n' "$cw_value" ;;
        *) printf '%s\n' "$cw_value" | awk '{sub(/\r$/, "")} /^(0|1|null)$/ {v=$0;n++} END{if(n==1)print v;else exit 1}' ;;
    esac
}
