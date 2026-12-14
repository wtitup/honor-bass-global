#!/system/bin/sh
# ============================================================
#  一键回滚：白名单还原成模块改动前的原值 + 卸载 overlay
#  用法： su -c sh .../bin/revert.sh
# ============================================================
BINDIR=${0%/*}
[ -f "$BINDIR/common.sh" ] || BINDIR=/data/adb/honor_bass/bin
. "$BINDIR/common.sh"

hb_init
hb_load_config

echo "- 还原 Settings 白名单 ..."
hb_revert_settings

echo "- 卸载 overlay 挂载 ..."
hb_unmount_overlay

hb_status_write
echo
echo "已回滚。属性的改动需要重启才会消失。"
exit 0
