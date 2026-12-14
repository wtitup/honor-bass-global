#!/system/bin/sh
# ============================================================
#  post-fs-data 阶段
#  ⚠ 这里禁止 setprop（KernelSU 会死锁开机），属性走 system.prop
#  ★ 本阶段必须完成白名单挂载：audioserver 在 late_start 才启动，
#    它启动时才会解析 /odm/etc/audio/hw_sound_effect_config.xml
# ============================================================
MODDIR=${0%/*}
[ -f "$MODDIR/bin/common.sh" ] || MODDIR=/data/adb/modules/honor_bass_global
HNB_STAGE=post-fs-data
HNB_SYSPROP=$MODDIR/system.prop
. "$MODDIR/bin/common.sh"

hb_init
hb_load_config
hb_log "===== post-fs-data 开始 ====="

if [ "$ENABLE" != "1" ]; then
    rm -f "$MODDIR/system.prop" 2>/dev/null
    hb_unmount_whitelist_xml
    hb_log "模块已停用"
    exit 0
fi

# 重启后旧 pid 一律作废，清掉避免误判监视还活着
rm -f "$HNB_DIR/watch.pid" 2>/dev/null

if [ "$WHITELIST_XML" = "1" ]; then
    hb_build_whitelist_xml && hb_mount_whitelist_xml
fi

if [ "$APPLY_PROPS" = "1" ]; then
    hb_sync_system_prop
fi

if [ "$APPLY_OVERLAY" = "1" ]; then
    hb_apply_overlay
fi

hb_log "===== post-fs-data 结束 ====="
exit 0
