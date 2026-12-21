[ "$API" -ge 34 ] || abort 'Нужен Android 14 или новее.'
[ -s "$MODPATH/runtime.sh" ] || abort 'Нет runtime.sh в ZIP.'
. "$MODPATH/runtime.sh"
for cw_script in boot-completed.sh action.sh uninstall.sh; do
    set_perm "$MODPATH/$cw_script" 0 0 0755 || abort "Ошибка доступа к $cw_script"
done
cw_hash_matches "$MODPATH/CaptionWatch.apk" || abort 'Неверный SHA-256 файла CaptionWatch.apk.'
ui_print 'Hide Live Caption Button 1.3.0 • основной профиль Android'
ui_print 'CaptionWatch получает WRITE_SECURE_SETTINGS. Это широкое право на изменение системных настроек.'
ui_print 'В этой сборке приложение меняет только показ кнопки автосубтитров.'
if ! cw_verified; then
    cw_size=$(wc -c <"$MODPATH/CaptionWatch.apk" | tr -d '[:space:]')
    result=$(cat "$MODPATH/CaptionWatch.apk" | /system/bin/cmd package install --user 0 -r -S "$cw_size" 2>&1)
    rc=$?
    ui_print "$result"
    [ "$rc" = 0 ] && printf '%s\n' "$result" | tr -d '\r' | grep -qx Success ||
        abort 'Android не подтвердил установку CaptionWatch.'
    cw_verified || { sleep 1; cw_verified; } ||
        abort "APK не подтверждён ($cw_error). Разрешение не выдано."
fi
# Grant only during explicit installation, after comparing installed bytes.
cw_grant=$(cw_cmd package grant --user 0 "$cw_pkg" "$cw_permission")
rc=$?
case "$cw_grant" in *'Exception'*|*'Error:'*|*'Permission Denial'*|*'Failure'*) rc=1 ;; esac
[ "$rc" = 0 ] || { ui_print "$cw_grant"; abort 'Нет WRITE_SECURE_SETTINGS. Для отката удалите CaptionWatch и установите ZIP 1.2.1.'; }
ui_print 'Перезагрузите телефон. Откройте «Действие» и проверьте READY и значение 0.'
ui_print 'После удаления модуля удалите также CaptionWatch в настройках Android.'
