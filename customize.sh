#!/system/bin/sh
# ============================================================
#  荣耀尊享低音 · 全局  —— 安装脚本
#  兼容 Magisk（含 Delta）与 KernelSU
# ============================================================
SKIPUNZIP=0

command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }
command -v abort    >/dev/null 2>&1 || abort()    { echo "! $1"; exit 1; }

if [ -z "${MODPATH:-}" ]; then
    MODPATH=$PWD
fi
[ -d "$MODPATH" ] || abort "找不到模块目录（MODPATH 未定义）"

HNB_DIR=/data/adb/honor_bass
XML=/odm/etc/audio/hw_sound_effect_config.xml
MARK=HONOR_BASS_GLOBAL_PATCH

ui_print "=========================================="
ui_print "  荣耀尊享低音 · 全局   v2.0.0"
ui_print "=========================================="
ui_print "- 机型 : $(getprop ro.product.model) ($(getprop ro.product.brand))"
ui_print "- 系统 : Android $(getprop ro.build.version.release) / $(getprop ro.build.display.id)"

case "$(printf '%s' "$(getprop ro.product.brand)" | tr 'A-Z' 'a-z')" in
    honor|hihonor|huawei) : ;;
    *) ui_print "! 没检测到荣耀/华为品牌，模块仍会安装，但很可能无效" ;;
esac

ui_print "- 写入脚本权限 ..."
chmod 0755 "$MODPATH"/*.sh 2>/dev/null
chmod 0755 "$MODPATH"/bin/*.sh 2>/dev/null

ui_print "- 准备配置目录 ..."
mkdir -p "$HNB_DIR/overlay" "$HNB_DIR/pkgs" "$HNB_DIR/backup" \
         "$HNB_DIR/logs" "$HNB_DIR/learn" "$HNB_DIR/bin" \
         "$HNB_DIR/stock" "$HNB_DIR/build" 2>/dev/null

seed() {
    [ -f "$HNB_DIR/$1" ] || cp -f "$MODPATH/files/$1" "$HNB_DIR/$1" 2>/dev/null
}
seed config.conf
seed props.conf
seed settings.conf
seed overlay/_README.txt
seed pkgs/_README.txt

cp -f "$MODPATH"/bin/*.sh "$HNB_DIR/bin/" 2>/dev/null
chmod 0644 "$HNB_DIR"/*.conf 2>/dev/null
chmod 0755 "$HNB_DIR"/bin/*.sh 2>/dev/null

# 老配置迁移：补上 v2.1 新增的键
if [ -f "$HNB_DIR/config.conf" ]; then
    if ! grep -q '^PACKAGE_WATCH=' "$HNB_DIR/config.conf" 2>/dev/null; then
        printf '\n# 新装应用自动纳入白名单\nPACKAGE_WATCH=1\nWATCH_INTERVAL=60\n' >> "$HNB_DIR/config.conf"
        ui_print "- 已补充新配置项 PACKAGE_WATCH"
    fi
    if ! grep -q '^HIDE_APP_LIST=' "$HNB_DIR/config.conf" 2>/dev/null; then
        printf '\n# 隐藏「支援的應用程式」入口\nHIDE_APP_LIST=1\n' >> "$HNB_DIR/config.conf"
        ui_print "- 已补充新配置项 HIDE_APP_LIST"
    fi
fi

# ---- 备份原厂白名单 XML ----
ui_print "- 检查音效白名单 ..."
if [ -f "$XML" ]; then
    # 如果旧版模块正挂着，先摘掉，别把打过补丁的文件当原厂备份
    if awk -v t="$XML" '$2 == t { f = 1 } END { exit !f }' /proc/mounts 2>/dev/null; then
        umount -l "$XML" 2>/dev/null
        sleep 1
    fi
    if grep -q "$MARK" "$XML" 2>/dev/null; then
        ui_print "! 目标文件仍是补丁版本，跳过原厂备份（重启后再装一次即可修复）"
    else
        cp -f "$XML" "$HNB_DIR/stock/hw_sound_effect_config.xml" 2>/dev/null
        ui_print "- 原厂白名单已备份：$(grep -c '<whiteapp' "$HNB_DIR/stock/hw_sound_effect_config.xml" 2>/dev/null) 条"
    fi
else
    ui_print "! 没找到 $XML"
    ui_print "! 你的机型可能不是同一套实现，模块会退化为通用模式"
fi

ui_print ""
ui_print "- 配置目录 : $HNB_DIR"

# 装完顺手挂上，不用等重启
if [ -f "$HNB_DIR/bin/common.sh" ]; then
    . "$HNB_DIR/bin/common.sh"
    HNB_STAGE=service
    HNB_SYSPROP=$MODPATH/system.prop
    hb_init
    hb_load_config
    if hb_build_whitelist_xml; then
        hb_mount_whitelist_xml && ui_print "- 白名单已挂载，立即可用"
    fi
    hb_apply_hide_applist
    hb_watch_ensure
fi

ui_print "- 安装完成，重启后自动接管"
ui_print "- 想立刻生效：点模块「操作」按钮，或执行"
ui_print "  su -c sh $HNB_DIR/bin/toggle.sh"
