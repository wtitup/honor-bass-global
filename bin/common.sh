#!/system/bin/sh
# ============================================================
#  荣耀尊享低音 · 全局  —— 公共函数库
#  被 post-fs-data.sh / service.sh / action.sh / bin/*.sh 引入
# ============================================================

HNB_DIR=/data/adb/honor_bass
HNB_LOGS=$HNB_DIR/logs
HNB_LOG=$HNB_LOGS/module.log
HNB_BAK=$HNB_DIR/backup

# 白名单 XML（荣耀 Magic8 Pro / MagicOS 10 实测路径）
HNB_XML_TARGET=/odm/etc/audio/hw_sound_effect_config.xml
HNB_XML_STOCK=$HNB_DIR/stock/hw_sound_effect_config.xml
HNB_XML_BUILD=$HNB_DIR/build/hw_sound_effect_config.xml
HNB_XML_MARK=HONOR_BASS_GLOBAL_PATCH

HNB_SYSPROP=${HNB_SYSPROP:-}
HNB_STAGE=${HNB_STAGE:-service}

hb_init() {
    mkdir -p "$HNB_DIR/overlay" "$HNB_DIR/pkgs" "$HNB_BAK" "$HNB_LOGS" \
             "$HNB_DIR/learn" "$HNB_DIR/bin" "$HNB_DIR/stock" "$HNB_DIR/build" 2>/dev/null
    chmod 0755 "$HNB_DIR" 2>/dev/null
}

hb_log() {
    [ -d "$HNB_LOGS" ] || mkdir -p "$HNB_LOGS" 2>/dev/null
    printf '[%s] %s\n' "$(date '+%m-%d %H:%M:%S' 2>/dev/null)" "$*" >> "$HNB_LOG" 2>/dev/null
}

hb_say() {
    echo "$*"
    hb_log "$*"
}

hb_trim() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# ------------------------------------------------------------
# 配置读取（逐行解析，写成 "KEY = VALUE" 也不会把脚本顶掉）
# ------------------------------------------------------------
hb_load_config() {
    hb_init

    ENABLE=1
    WHITELIST_XML=1
    WHITELIST_FORCE_ON=1
    WHITELIST_EXCLUDE=
    HIDE_APP_LIST=1
    SETTINGS_LIST=0
    APPLY_PROPS=1
    APPLY_OVERLAY=1
    APPLY_SETTINGS=1
    INSTALL_PKGS=1
    CLEAR_ENGINE=1
    ENGINE_PKGS=
    PACKAGE_WATCH=1
    WATCH_INTERVAL=60
    SETTINGS_NS=
    SETTINGS_KEY=
    PKG_SEP=","
    PKG_SCOPE=user
    LAST_PKGS_APPLY=

    f=$HNB_DIR/config.conf
    [ -f "$f" ] || return 0

    while IFS= read -r line; do
        line=$(printf '%s' "$line" | tr -d '\r')
        case "$line" in
            ''|'#'*) continue ;;
        esac
        case "$line" in
            *=*) : ;;
            *) continue ;;
        esac
        k=$(hb_trim "${line%%=*}")
        v=$(hb_trim "${line#*=}")
        case "$k" in
            ENABLE)             ENABLE=$v ;;
            WHITELIST_XML)      WHITELIST_XML=$v ;;
            WHITELIST_FORCE_ON) WHITELIST_FORCE_ON=$v ;;
            WHITELIST_EXCLUDE)  WHITELIST_EXCLUDE=$v ;;
            HIDE_APP_LIST)      HIDE_APP_LIST=$v ;;
            SETTINGS_LIST)      SETTINGS_LIST=$v ;;
            APPLY_PROPS)        APPLY_PROPS=$v ;;
            APPLY_OVERLAY)      APPLY_OVERLAY=$v ;;
            APPLY_SETTINGS)     APPLY_SETTINGS=$v ;;
            INSTALL_PKGS)       INSTALL_PKGS=$v ;;
            CLEAR_ENGINE)       CLEAR_ENGINE=$v ;;
            ENGINE_PKGS)        ENGINE_PKGS=$v ;;
            PACKAGE_WATCH)      PACKAGE_WATCH=$v ;;
            WATCH_INTERVAL)     WATCH_INTERVAL=$v ;;
            SETTINGS_NS)        SETTINGS_NS=$v ;;
            SETTINGS_KEY)       SETTINGS_KEY=$v ;;
            PKG_SEP)            PKG_SEP=$v ;;
            PKG_SCOPE)          PKG_SCOPE=$v ;;
        esac
    done < "$f"

    [ -n "$PKG_SEP" ] || PKG_SEP=","
    [ -n "$WATCH_INTERVAL" ] || WATCH_INTERVAL=60
    return 0
}

# ------------------------------------------------------------
# 基础工具
# ------------------------------------------------------------
hb_root_type() {
    if command -v ksud >/dev/null 2>&1; then
        echo "KernelSU"
    elif [ -d /data/adb/magisk ]; then
        echo "Magisk"
    elif [ -d /data/adb/ksu ]; then
        echo "KernelSU"
    else
        echo "未知"
    fi
}

hb_is_mounted() {
    awk -v t="$1" '$2 == t { f = 1 } END { exit !f }' /proc/mounts 2>/dev/null
}

hb_bind_same() {
    a=$(stat -c '%d:%i' "$1" 2>/dev/null)
    b=$(stat -c '%d:%i' "$2" 2>/dev/null)
    [ -n "$a" ] && [ "$a" = "$b" ]
}

# ------------------------------------------------------------
# 应用列表（post-fs-data 阶段拿不到 pm，直接读 packages.list）
# 输出：每行 "包名 uid"
# ------------------------------------------------------------
hb_pkg_uid_list() {
    f=/data/system/packages.list
    [ -r "$f" ] || return 1
    awk 'NF >= 2 { print $1, $2 }' "$f" 2>/dev/null
}

hb_pkg_all() {
    pm list packages 2>/dev/null | sed 's/^package://' | sort -u
}

hb_pkg_list() {
    if [ "$PKG_SCOPE" = "all" ]; then
        hb_pkg_all
    else
        pm list packages -3 2>/dev/null | sed 's/^package://' | sort -u
    fi
}

# ------------------------------------------------------------
# ★ 核心：尊享低音白名单 XML
#
# 实测（荣耀 Magic8 Pro / MagicOS 10.0.0.120）：
#   /system/lib64/libaudioflinger.honor.so
#     -> HonorAudioFlinger::InitBassSoundEffectWhiteList()
#     -> 解析 /odm/etc/audio/hw_sound_effect_config.xml
#   每个 <whiteapp index= package= open_base_sound= ignore_aaudio= />
#     open_base_sound=1 : 该应用默认走尊享低音
#     open_base_sound=0 : 默认走标准模式（抖音/微信/QQ 等）
#   所以：把本机所有应用以 open_base_sound=1 追加进表 = 全局低音
# ------------------------------------------------------------
hb_xml_max_index() {
    grep -o 'index="[0-9]*"' "$1" 2>/dev/null | sed 's/index="//; s/"//' | sort -n | tail -n 1
}

hb_xml_count() {
    grep -c '<whiteapp' "$1" 2>/dev/null
}

hb_build_whitelist_xml() {
    stock=$HNB_XML_STOCK
    out=$HNB_XML_BUILD

    if [ ! -f "$stock" ]; then
        hb_log "没有 stock XML，跳过白名单生成"
        return 1
    fi
    if grep -q "$HNB_XML_MARK" "$stock" 2>/dev/null; then
        hb_log "stock XML 被污染（含补丁标记），拒绝使用"
        return 1
    fi

    mkdir -p "$HNB_DIR/build" 2>/dev/null
    tmp=$out.tmp

    # 已有包名
    grep -o 'package="[^"]*"' "$stock" 2>/dev/null \
        | sed 's/package="//; s/"$//' > "$HNB_DIR/build/.existing"

    # 全部已安装包
    hb_pkg_uid_list | awk 'NF >= 1 { print $1 }' | sort -u > "$HNB_DIR/build/.pkgs"
    if [ ! -s "$HNB_DIR/build/.pkgs" ]; then
        hb_log "取不到应用列表"
        return 1
    fi

    # 跳过集合 = 已有 + 排除名单
    {
        cat "$HNB_DIR/build/.existing" 2>/dev/null
        printf '%s\n' "$WHITELIST_EXCLUDE" | tr ',' '\n'
    } | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' > "$HNB_DIR/build/.skip"
    [ -s "$HNB_DIR/build/.skip" ] || printf '%s\n' '__none__' > "$HNB_DIR/build/.skip"

    # 待追加
    awk '
        NR == FNR { skip[$0] = 1; next }
        ($0 != "" && !($0 in skip)) { print }
    ' "$HNB_DIR/build/.skip" "$HNB_DIR/build/.pkgs" > "$HNB_DIR/build/.new"

    start=$(hb_xml_max_index "$stock")
    [ -n "$start" ] || start=0
    start=$((start + 1))

    awk -v idx="$start" -v newlist="$HNB_DIR/build/.new" -v force="$WHITELIST_FORCE_ON" -v mark="$HNB_XML_MARK" '
        {
            line = $0
            if (force == "1") gsub(/open_base_sound="0"/, "open_base_sound=\"1\"", line)
            if (line ~ /<\/resources>[[:space:]]*$/) {
                while ((getline p < newlist) > 0) {
                    printf "    <whiteapp\n        index=\"%d\"\n        package=\"%s\"\n        open_base_sound=\"1\"\n        ignore_aaudio=\"0\" />\n", idx, p
                    idx++
                }
                close(newlist)
                printf "    <!-- %s -->\n", mark
            }
            print line
        }
    ' "$stock" > "$tmp" 2>/dev/null

    if [ -s "$tmp" ] && grep -q '</resources>' "$tmp"; then
        mv -f "$tmp" "$out" 2>/dev/null
        chmod 0644 "$out" 2>/dev/null
        hb_log "白名单 XML 生成成功：共 $(hb_xml_count "$out") 条，追加 $(wc -l < "$HNB_DIR/build/.new" 2>/dev/null) 条"
        hb_coverage_check
        return 0
    fi
    rm -f "$tmp" 2>/dev/null
    hb_log "白名单 XML 生成失败"
    return 1
}

# 覆盖率自检：已装应用是否 100% 在表里
hb_coverage_check() {
    xl=$HNB_XML_BUILD
    [ -f "$xl" ] || return 1
    grep -o 'package="[^"]*"' "$xl" 2>/dev/null | sed 's/package="//; s/"$//' | sort -u \
        > "$HNB_DIR/build/.xmlpkg"
    hb_pkg_uid_list 2>/dev/null | awk 'NF >= 1 { print $1 }' | sort -u \
        > "$HNB_DIR/build/.devpkg"
    total=$(wc -l < "$HNB_DIR/build/.devpkg" 2>/dev/null | tr -d ' ')
    miss=$(grep -vxF -f "$HNB_DIR/build/.xmlpkg" "$HNB_DIR/build/.devpkg" 2>/dev/null | wc -l | tr -d ' ')
    [ -n "$total" ] || total=0
    [ -n "$miss" ] || miss=0
    hb_log "覆盖率：已装 $total 个应用，未覆盖 $miss 个"
    if [ "$miss" -gt 0 ]; then
        hb_log "未覆盖：$(grep -vxF -f "$HNB_DIR/build/.xmlpkg" "$HNB_DIR/build/.devpkg" 2>/dev/null | head -10 | tr '\n' ' ')"
    fi
    return 0
}

hb_coverage_text() {
    [ -f "$HNB_XML_BUILD" ] || { echo "未生成"; return; }
    [ -f "$HNB_DIR/build/.devpkg" ] || hb_coverage_check >/dev/null 2>&1
    [ -f "$HNB_DIR/build/.xmlpkg" ] || { echo "未知"; return; }
    total=$(wc -l < "$HNB_DIR/build/.devpkg" 2>/dev/null | tr -d ' ')
    miss=$(grep -vxF -f "$HNB_DIR/build/.xmlpkg" "$HNB_DIR/build/.devpkg" 2>/dev/null | wc -l | tr -d ' ')
    echo "已装 ${total:-0} 个 / 未覆盖 ${miss:-0} 个"
}

# ------------------------------------------------------------
# 监视进程保活
# ------------------------------------------------------------
hb_watch_alive() {
    f=$HNB_DIR/watch.pid
    [ -f "$f" ] || return 1
    pid=$(cat "$f" 2>/dev/null)
    [ -n "$pid" ] || return 1
    case "$pid" in
        ''|*[!0-9]*) return 1 ;;
    esac
    kill -0 "$pid" 2>/dev/null || return 1
    # pid 可能是重启后复用给了别的进程，必须核对 cmdline
    cmd=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)
    case "$cmd" in
        *watch.sh*) return 0 ;;
    esac
    return 1
}

hb_watch_ensure() {
    [ "$PACKAGE_WATCH" = "1" ] || return 0
    if hb_watch_alive; then
        return 0
    fi
    if [ -f "$HNB_DIR/bin/watch.sh" ]; then
        if command -v setsid >/dev/null 2>&1; then
            setsid sh "$HNB_DIR/bin/watch.sh" >/dev/null 2>&1 &
        else
            sh "$HNB_DIR/bin/watch.sh" >/dev/null 2>&1 &
        fi
        hb_log "已拉起应用监视"
    fi
    return 0
}

hb_mount_whitelist_xml() {
    tgt=$HNB_XML_TARGET
    src=$HNB_XML_BUILD

    [ -f "$src" ] || return 1
    if [ ! -e "$tgt" ]; then
        hb_log "目标不存在，本机可能不支持该方案: $tgt"
        return 1
    fi
    if hb_bind_same "$src" "$tgt"; then
        return 0
    fi
    hb_is_mounted "$tgt" && umount -l "$tgt" 2>/dev/null

    chmod 0644 "$src" 2>/dev/null
    ctx=$(ls -Zd "$tgt" 2>/dev/null | awk '{print $1}')
    case "$ctx" in
        *:*) chcon "$ctx" "$src" 2>/dev/null ;;
    esac

    if mount --bind "$src" "$tgt" 2>/dev/null; then
        hb_log "白名单已挂载 -> $tgt"
        return 0
    fi
    hb_log "白名单挂载失败: $tgt"
    return 1
}

hb_unmount_whitelist_xml() {
    tgt=$HNB_XML_TARGET
    if hb_is_mounted "$tgt"; then
        umount -l "$tgt" 2>/dev/null && hb_log "白名单已卸载: $tgt"
    fi
    return 0
}

hb_whitelist_state() {
    if hb_is_mounted "$HNB_XML_TARGET"; then
        echo "已挂载（$(hb_xml_count "$HNB_XML_TARGET" 2>/dev/null) 条）"
    elif [ -f "$HNB_XML_BUILD" ]; then
        echo "已生成未挂载"
    elif [ -f "$HNB_XML_STOCK" ]; then
        echo "未生成"
    else
        echo "不支持（无 stock）"
    fi
}

# ------------------------------------------------------------
# 新装应用自动纳入
# packages.list 一变（装/卸应用）就重建白名单；
# audioserver 只在「没在放音」时重启，避免放歌时被打断。
# ------------------------------------------------------------
hb_pkglist_stamp() {
    stat -c '%Y:%s' /data/system/packages.list 2>/dev/null
}

hb_audio_idle() {
    dumpsys media_session 2>/dev/null | grep -q 'state=PLAYING' && return 1
    return 0
}

hb_restart_audioserver() {
    stop audioserver 2>/dev/null
    sleep 1
    start audioserver 2>/dev/null
    sleep 2
    hb_log "audioserver 已重启（$(getprop init.svc.audioserver)）"
}

hb_restart_audioserver_idle() {
    i=0
    max=${1:-60}
    while [ "$i" -lt "$max" ]; do
        if hb_audio_idle; then
            hb_log "当前空闲，重启 audioserver 加载新白名单"
            hb_restart_audioserver
            return 0
        fi
        sleep 10
        i=$((i + 1))
    done
    hb_log "一直在放音，本次不重启；新应用在下次重启后生效"
    return 1
}

hb_watch_packages() {
    last=$(hb_pkglist_stamp)
    hb_log "应用监视启动（间隔 ${WATCH_INTERVAL}s，当前 stamp=$last）"
    while true; do
        sleep "$WATCH_INTERVAL"
        cur=$(hb_pkglist_stamp)
        [ "$cur" = "$last" ] && continue
        sleep 3
        cur=$(hb_pkglist_stamp)
        hb_log "检测到应用变化（$last -> $cur），重建白名单"
        last=$cur
        if hb_build_whitelist_xml; then
            hb_mount_whitelist_xml
            hb_restart_audioserver_idle 60
        fi
        hb_status_write
    done
}

# ------------------------------------------------------------
# 可选：把全机应用写进 Settings.System.bass_sound_effect_app_list
# 格式 包名,uid,1;   （uid = userId*100000 + appId）
# ------------------------------------------------------------
hb_write_settings_whitelist() {
    key=bass_sound_effect_app_list
    out=$HNB_DIR/build/.settings_list

    hb_pkg_uid_list > "$HNB_DIR/build/.pkg_uid" 2>/dev/null
    [ -s "$HNB_DIR/build/.pkg_uid" ] || return 1

    awk -v ex="$WHITELIST_EXCLUDE" '
        BEGIN { n = split(ex, e, ","); for (i = 1; i <= n; i++) skip[e[i]] = 1 }
        NF >= 2 && !($1 in skip) {
            if (out != "") out = out ";"
            out = out $1 "," $2 ",1"
        }
        END { print out }
    ' "$HNB_DIR/build/.pkg_uid" > "$out" 2>/dev/null

    [ -s "$out" ] || return 1
    cur=$(settings get system "$key" 2>/dev/null)
    [ "$cur" = "null" ] && cur=""
    hb_backup_setting system "$key"
    want=$(cat "$out" 2>/dev/null)
    if [ "$cur" = "$want" ]; then
        hb_log "settings 白名单已是最新"
        return 0
    fi
    if settings put system "$key" "$want" 2>/dev/null; then
        hb_log "settings 白名单已写入 ${#want} 字节"
        return 0
    fi
    hb_log "settings 白名单写入失败（可能超长）"
    return 1
}

# ------------------------------------------------------------
# 属性（post-fs-data 不能用 setprop，走 system.prop）
# ------------------------------------------------------------
hb_sync_system_prop() {
    dst=$HNB_SYSPROP
    [ -n "$dst" ] || return 0
    tmp=$HNB_DIR/.system.prop.tmp
    : > "$tmp"

    src=$HNB_DIR/props.conf
    if [ -f "$src" ]; then
        while IFS= read -r line; do
            line=$(printf '%s' "$line" | tr -d '\r')
            case "$line" in
                ''|'#'*) continue ;;
            esac
            case "$line" in
                *=*) : ;;
                *) continue ;;
            esac
            printf '%s\n' "$line" >> "$tmp"
        done < "$src"
    fi

    # 隐藏「支援的應用程式」入口（SWS 读这个属性决定是否显示该行）
    if [ "$HIDE_APP_LIST" = "1" ]; then
        printf 'ro.vendor.audio.honorsound_apklistswitch.support=0\n' >> "$tmp"
    fi

    if [ -s "$tmp" ]; then
        mv -f "$tmp" "$dst" 2>/dev/null && hb_log "已同步 system.prop"
    else
        rm -f "$tmp" "$dst" 2>/dev/null
    fi
    return 0
}

# 立即隐藏（不重启）：改 ro 属性 + 重启 SWS
hb_apply_hide_applist() {
    [ "$HIDE_APP_LIST" = "1" ] || return 0
    hb_set_prop ro.vendor.audio.honorsound_apklistswitch.support 0
    am force-stop com.hihonor.imedia.sws 2>/dev/null
    return 0
}

hb_resetprop() {
    for p in /data/adb/magisk/resetprop /data/adb/ksu/bin/resetprop; do
        [ -x "$p" ] && { echo "$p"; return 0; }
    done
    if command -v resetprop >/dev/null 2>&1; then
        command -v resetprop
        return 0
    fi
    return 1
}

hb_set_prop() {
    k=$1
    v=$2
    [ -n "$k" ] || return 1
    case "$k" in
        ro.*)
            rp=$(hb_resetprop)
            if [ -n "$rp" ] && "$rp" -n "$k" "$v" 2>/dev/null; then
                hb_log "resetprop $k=$v"
                return 0
            fi
            hb_log "跳过只读属性 $k（无 resetprop）"
            return 1
            ;;
        *)
            if [ "$HNB_STAGE" = "post-fs-data" ]; then
                rp=$(hb_resetprop)
                if [ -n "$rp" ] && "$rp" -n "$k" "$v" 2>/dev/null; then
                    hb_log "resetprop $k=$v"
                    return 0
                fi
                hb_log "post-fs-data 阶段跳过 $k（setprop 会死锁）"
                return 1
            fi
            if setprop "$k" "$v" 2>/dev/null; then
                hb_log "setprop $k=$v"
                return 0
            fi
            hb_log "setprop 失败: $k=$v"
            return 1
            ;;
    esac
}

hb_apply_props() {
    f=$HNB_DIR/props.conf
    [ -f "$f" ] || return 0
    while IFS= read -r line; do
        line=$(printf '%s' "$line" | tr -d '\r')
        case "$line" in
            ''|'#'*) continue ;;
        esac
        case "$line" in
            *=*) : ;;
            *) continue ;;
        esac
        k=$(hb_trim "${line%%=*}")
        v=$(hb_trim "${line#*=}")
        [ -n "$k" ] || continue
        hb_set_prop "$k" "$v"
    done < "$f"
    return 0
}

# ------------------------------------------------------------
# 通用文件覆盖（overlay/）
# ------------------------------------------------------------
hb_apply_overlay() {
    ov=$HNB_DIR/overlay
    [ -d "$ov" ] || return 0
    lst=$HNB_DIR/.overlay.lst
    find "$ov" -type f 2>/dev/null > "$lst"
    while IFS= read -r src; do
        rel=${src#"$ov"/}
        case "$rel" in
            _*|.*) continue ;;
        esac
        dst=/$rel
        if [ ! -e "$dst" ]; then
            hb_log "overlay 跳过（目标不存在）: $dst"
            continue
        fi
        hb_bind_same "$src" "$dst" && continue
        hb_is_mounted "$dst" && umount -l "$dst" 2>/dev/null
        ctx=$(ls -Zd "$dst" 2>/dev/null | awk '{print $1}')
        case "$ctx" in
            *:*) chcon "$ctx" "$src" 2>/dev/null ;;
        esac
        m=$(stat -c '%a' "$dst" 2>/dev/null)
        [ -n "$m" ] && chmod "$m" "$src" 2>/dev/null
        mount --bind "$src" "$dst" 2>/dev/null \
            && hb_log "overlay 挂载: $src -> $dst" \
            || hb_log "overlay 挂载失败: $dst"
    done < "$lst"
    rm -f "$lst" 2>/dev/null
    return 0
}

hb_unmount_overlay() {
    ov=$HNB_DIR/overlay
    [ -d "$ov" ] || return 0
    lst=$HNB_DIR/.overlay.lst
    find "$ov" -type f 2>/dev/null > "$lst"
    while IFS= read -r src; do
        rel=${src#"$ov"/}
        case "$rel" in
            _*|.*) continue ;;
        esac
        dst=/$rel
        if hb_bind_same "$src" "$dst"; then
            umount "$dst" 2>/dev/null && hb_log "已卸载 $dst"
        fi
    done < "$lst"
    rm -f "$lst" 2>/dev/null
    return 0
}

# ------------------------------------------------------------
# Settings（通用扩表，learn 校准后使用）
# ------------------------------------------------------------
hb_backup_setting() {
    ns=$1
    key=$2
    f=$HNB_BAK/$ns.$key
    [ -f "$f" ] && return 0
    settings get "$ns" "$key" > "$f" 2>/dev/null
    hb_log "已备份原值 $ns/$key"
}

hb_settings_patch() {
    ns=$1
    key=$2
    sep=${3:-$PKG_SEP}
    [ -n "$ns" ] && [ -n "$key" ] || return 0
    [ -n "$sep" ] || sep=,

    cur=$(settings get "$ns" "$key" 2>/dev/null)
    [ "$cur" = "null" ] && cur=""
    hb_backup_setting "$ns" "$key"

    pkgs=$(hb_pkg_list)
    if [ -z "$pkgs" ]; then
        hb_log "[$ns/$key] 没取到应用列表，跳过"
        return 1
    fi

    old=$cur
    cnt=0
    for p in $pkgs; do
        case "$cur" in
            "["*"]")
                case "$cur" in
                    *'"'$p'"'*) continue ;;
                esac
                cur=${cur%]}
                if [ "$cur" = "[" ]; then
                    cur="[\"$p\"]"
                else
                    cur="$cur,\"$p\"]"
                fi
                ;;
            *)
                case "$sep$cur$sep" in
                    *"$sep$p$sep"*) continue ;;
                esac
                cur=${cur:+$cur$sep}$p
                ;;
        esac
        cnt=$((cnt + 1))
    done

    if [ "$cur" = "$old" ]; then
        hb_log "[$ns/$key] 已是最新（新增 $cnt）"
        LAST_PKGS_APPLY="$ns/$key 无变化"
        return 0
    fi
    if settings put "$ns" "$key" "$cur" 2>/dev/null; then
        hb_log "[$ns/$key] 写入成功，新增 $cnt"
        LAST_PKGS_APPLY="$ns/$key +$cnt"
        return 0
    fi
    hb_log "[$ns/$key] 写入失败"
    LAST_PKGS_APPLY="$ns/$key 失败"
    return 1
}

hb_apply_settings() {
    rc=0
    if [ -n "$SETTINGS_NS" ] && [ -n "$SETTINGS_KEY" ]; then
        hb_settings_patch "$SETTINGS_NS" "$SETTINGS_KEY" "$PKG_SEP" || rc=1
    fi
    f=$HNB_DIR/settings.conf
    if [ -f "$f" ]; then
        while IFS= read -r line; do
            line=$(printf '%s' "$line" | tr -d '\r')
            case "$line" in
                ''|'#'*) continue ;;
            esac
            case "$line" in
                *'|'*) : ;;
                *) continue ;;
            esac
            ns=$(hb_trim "${line%%|*}")
            rest=${line#*|}
            key=$(hb_trim "${rest%%|*}")
            case "$rest" in
                *'|'*) sep=$(hb_trim "${rest#*|}") ;;
                *)     sep=$PKG_SEP ;;
            esac
            [ -n "$sep" ] || sep=$PKG_SEP
            [ -n "$ns" ] && [ -n "$key" ] || continue
            hb_settings_patch "$ns" "$key" "$sep" || rc=1
        done < "$f"
    fi
    return $rc
}

hb_revert_settings() {
    [ -d "$HNB_BAK" ] || return 0
    for f in "$HNB_BAK"/*.*; do
        [ -f "$f" ] || continue
        b=$(basename "$f")
        ns=${b%%.*}
        key=${b#*.}
        v=$(tr -d '\r' < "$f" 2>/dev/null)
        if [ -z "$v" ] || [ "$v" = "null" ]; then
            settings delete "$ns" "$key" 2>/dev/null && hb_log "恢复 $ns/$key（删除）"
        else
            settings put "$ns" "$key" "$v" 2>/dev/null && hb_log "恢复 $ns/$key"
        fi
    done
    return 0
}

# ------------------------------------------------------------
# 音效包 / 状态
# ------------------------------------------------------------
hb_clear_engine() {
    pkgs="$ENGINE_PKGS"
    if [ -z "$pkgs" ]; then
        pkgs=$(hb_pkg_all | grep -iE 'hnaudio|hn_audio|imedia\.sws|histen|com\.dts')
    fi
    [ -n "$pkgs" ] || { hb_log "没有找到音效引擎包"; return 0; }
    for p in $pkgs; do
        am force-stop "$p" 2>/dev/null
        pm clear "$p" >/dev/null 2>&1 \
            && hb_log "已清除音效引擎数据: $p" \
            || hb_log "清除数据失败: $p"
    done
    return 0
}

hb_install_pkgs() {
    d=$HNB_DIR/pkgs
    [ -d "$d" ] || return 0
    marker=$HNB_DIR/pkgs/.installed
    changed=0
    for apk in "$d"/*.apk; do
        [ -f "$apk" ] || continue
        h=$(md5sum "$apk" 2>/dev/null | awk '{print $1}')
        [ -n "$h" ] || h=$(stat -c '%s' "$apk" 2>/dev/null)
        [ -n "$h" ] || continue
        grep -qx "$h" "$marker" 2>/dev/null && continue
        hb_log "安装音效包: $apk"
        if pm install -r -d "$apk" >/dev/null 2>&1; then
            echo "$h" >> "$marker"
            changed=1
            hb_log "安装成功: $apk"
        else
            hb_log "安装失败: $apk"
        fi
    done
    [ "$changed" = "1" ] && [ "$CLEAR_ENGINE" = "1" ] && hb_clear_engine
    return 0
}

hb_status_write() {
    f=$HNB_DIR/status.txt
    {
        echo "time=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
        echo "enable=$ENABLE"
        echo "whitelist=$(hb_whitelist_state)"
        echo "settings_list=$SETTINGS_LIST"
        echo "last=$LAST_PKGS_APPLY"
    } > "$f" 2>/dev/null
    return 0
}

hb_status_print() {
    echo "机型    : $(getprop ro.product.model)（$(getprop ro.product.brand)）"
    echo "系统    : Android $(getprop ro.build.version.release) / $(getprop ro.build.display.id)"
    echo "Root    : $(hb_root_type)"
    if [ "$ENABLE" = "1" ]; then
        echo "模块    : 已启用"
    else
        echo "模块    : 已停用"
    fi
    echo "白名单  : $(hb_whitelist_state)"
    echo "覆盖率  : $(hb_coverage_text)"
    if [ -f "$HNB_XML_TARGET" ]; then
        echo "目标文件: 存在"
    else
        echo "目标文件: 不存在（本机可能不支持）"
    fi
    echo "全开模式: $WHITELIST_FORCE_ON（1=连原本关闭的应用也打开）"
    if [ "$HIDE_APP_LIST" = "1" ]; then
        echo "隐藏入口: 是（设置里看不到「支援的應用程式」）"
    else
        echo "隐藏入口: 否"
    fi
    echo "备注    : $LAST_PKGS_APPLY"
    return 0
}

hb_guess_sep() {
    v=$1
    case "$v" in
        *';'*) echo ';' ;;
        *','*) echo ',' ;;
        *' '*) echo ' ' ;;
        *) echo ',' ;;
    esac
}
