#!/system/bin/sh
# ============================================================
#  service 阶段（late_start，非阻塞）
#  这里刷新白名单文件，供「下次开机」使用；
#  本次开机要生效请点模块「操作」按钮或跑 bin/toggle.sh
# ============================================================
MODDIR=${0%/*}
[ -f "$MODDIR/bin/common.sh" ] || MODDIR=/data/adb/modules/honor_bass_global
. "$MODDIR/bin/common.sh"

hb_init
hb_load_config
hb_log "===== service 开始 ====="

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 240 ]; do
    sleep 2
    i=$((i + 1))
done
sleep 8

if [ "$ENABLE" != "1" ]; then
    hb_log "模块已停用"
    exit 0
fi

if [ "$APPLY_OVERLAY" = "1" ]; then
    hb_apply_overlay
fi

if [ "$WHITELIST_XML" = "1" ]; then
    hb_build_whitelist_xml && hb_mount_whitelist_xml
fi

if [ "$APPLY_PROPS" = "1" ]; then
    hb_apply_props
fi

hb_apply_hide_applist

if [ "$SETTINGS_LIST" = "1" ]; then
    hb_write_settings_whitelist
fi

if [ "$APPLY_SETTINGS" = "1" ]; then
    hb_apply_settings
fi

if [ "$INSTALL_PKGS" = "1" ]; then
    hb_install_pkgs
fi

hb_status_write
hb_log "===== service 结束 ====="

if [ "$PACKAGE_WATCH" = "1" ]; then
    hb_watch_ensure
    hb_log "应用监视已就绪"
fi

exit 0
