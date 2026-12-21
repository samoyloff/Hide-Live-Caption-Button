[ "$API" -ge 34 ] || abort "Нужен Android 14 или новее."
[ -x /system/bin/toybox ] || abort "В системе отсутствует toybox."
/system/bin/toybox inotifyd --help >/dev/null 2>&1 || abort "В системе отсутствует inotifyd."
for cw_script in boot-completed.sh action.sh on-event.sh; do
    set_perm "$MODPATH/$cw_script" 0 0 0755 || abort "Ошибка доступа к $cw_script"
done
for cw_script in runtime.sh launch.sh; do
    [ -s "$MODPATH/$cw_script" ] || abort "Нет $cw_script в ZIP."
done
cw_hash=$(sha256sum "$MODPATH/CaptionWatch.apk" 2>/dev/null)
[ "${cw_hash%% *}" = 4b166d8c67f609e6181e416c74d7cff57041ea1e852688359b5b38b2461279c2 ] ||
    abort "Не удалось подтвердить целостность CaptionWatch.apk из ZIP."
ui_print "Устанавливаю CaptionWatch для основного профиля Android."
ui_print "Приложению не нужны root, микрофон и доступ к сети."
cw_size=$(wc -c < "$MODPATH/CaptionWatch.apk" | tr -d '[:space:]')
cw_result=$(cat "$MODPATH/CaptionWatch.apk" | /system/bin/cmd package install --user 0 -r -S "$cw_size" 2>&1)
cw_rc=$?
ui_print "$cw_result"
[ "$cw_rc" = 0 ] && printf '%s\n' "$cw_result" | tr -d '\r' | grep -qx 'Success' ||
    abort "Android не подтвердил установку CaptionWatch."
ui_print "После перезагрузки разблокируйте телефон и нажмите «Действие»."
ui_print "При удалении модуля удалите и приложение CaptionWatch через настройки."
