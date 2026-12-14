#!/system/bin/sh
# ============================================================
#  卸载：摘挂载、还原 settings、清理数据
# ============================================================
MODDIR=${0%/*}
[ -f "$MODDIR/bin/common.sh" ] || MODDIR=/data/adb/modules/honor_bass_global
. "$MODDIR/bin/common.sh"

hb_init
hb_load_config

echo "- 卸载白名单挂载 ..."
hb_unmount_whitelist_xml

echo "- 卸载 overlay 挂载 ..."
hb_unmount_overlay

echo "- 还原 Settings 设置项 ..."
hb_revert_settings

hb_log "===== 模块卸载 ====="
rm -rf "$HNB_DIR" 2>/dev/null

echo "- 已卸载。白名单改动已撤销，重启后 audioserver 恢复正常。"
exit 0
