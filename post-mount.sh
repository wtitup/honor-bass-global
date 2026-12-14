#!/system/bin/sh
# ============================================================
#  post-mount 阶段（KernelSU 独有）
#  metamodule（magic_mount_rs / meta-overlayfs）在 post-fs-data
#  之后才挂 OverlayFS，这里必须再确认一次白名单挂载没被盖住。
# ============================================================
MODDIR=${0%/*}
[ -f "$MODDIR/bin/common.sh" ] || MODDIR=/data/adb/modules/honor_bass_global
HNB_STAGE=post-mount
. "$MODDIR/bin/common.sh"

hb_init
hb_load_config

[ "$ENABLE" = "1" ] || exit 0

if [ "$WHITELIST_XML" = "1" ]; then
    hb_mount_whitelist_xml
fi

if [ "$APPLY_OVERLAY" = "1" ]; then
    hb_apply_overlay
fi

exit 0
