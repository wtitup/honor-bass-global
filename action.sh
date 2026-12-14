#!/system/bin/sh
# ============================================================
#  KernelSU / Magisk 管理器里的「操作」按钮（非交互）
#  重新生成白名单 -> 挂载 -> 重启 audioserver 立即生效
# ============================================================
MODDIR=${0%/*}
[ -f "$MODDIR/bin/common.sh" ] || MODDIR=/data/adb/modules/honor_bass_global
. "$MODDIR/bin/common.sh"

hb_init
hb_load_config

echo "=========================================="
echo "  荣耀尊享低音 · 全局"
echo "=========================================="
hb_status_print
echo
echo ">>> 重新生成白名单 ..."
hb_build_whitelist_xml
hb_mount_whitelist_xml
hb_apply_hide_applist
hb_watch_ensure

if [ "$SETTINGS_LIST" = "1" ]; then
    hb_write_settings_whitelist
fi

echo ">>> 重启 audioserver 让变化立即生效 ..."
stop audioserver 2>/dev/null
sleep 1
start audioserver 2>/dev/null
sleep 4

hb_status_write
echo
hb_status_print
echo
echo ">>> 完成。去放首歌听听外放低音。"
echo ">>> 想 A/B 对比：sh $HNB_DIR/bin/toggle.sh"
exit 0
