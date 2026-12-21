#!/system/bin/sh
# Only a fixed pathname and four names are accepted. No data from the app
# is executed, opened by root, or used in a command.
[ "$1" = w ] && [ "$2" = /data/user_de/0/local.captionwatch.volume ] || exit 0
case "$3" in cw-ready|cw-change|cw-error|cw-stop) ;; *) exit 0 ;; esac
cd "${0%/*}" || exit 1
. ./runtime.sh || exit 1
enabled || exit 0
read_state
report() {
    write_state "$1"
    exit 0
}
case "$3" in
    cw-stop) report STOPPED ;;
    cw-error) report REGISTER_ERROR ;;
    cw-change) events=$((events+1)) ;;
esac
case "$(key_value)" in
    0|null) report READY ;;
    1)
        enabled || exit 0
        result=$(android_cmd settings --user 0 put secure "$cw_key" 0) || report WRITE_ERROR
        case "$result" in *'Error:'*|*'Exception'*) report WRITE_ERROR ;; esac
        if [ "$(key_value)" = 0 ]; then
            fixes=$((fixes+1))
            report READY
        fi
        report WRITE_ERROR ;;
    *) report READ_ERROR ;;
esac
