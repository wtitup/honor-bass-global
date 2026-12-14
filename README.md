# 荣耀尊享低音 · 全局（Honor Bass Global）

> KernelSU / Magisk 模块 · 面向荣耀 MagicOS 的「尊享低音」全局化研究
>
> **状态：未完成（WIP）** — 机制已逆向清楚，但**尚未实现可听感的全局低音**，见下方「卡在哪」。

---

## 结论先行

这个仓库记录的是**一次真实的逆向过程**和**一个可用的调试骨架**，不是一个"装了就变全局"的成品。请先读这一节再决定要不要装。

| 项目 | 状态 |
|---|---|
| 白名单位置 | ✅ 已定位并验证 |
| 白名单注入（522 条 / 355 个已装应用全覆盖） | ✅ 已实现，系统层确实生效 |
| 设置项同步 | ✅ SWS 已把白名单从 9 条扩到 334 条 |
| 隐藏「支援的應用程式」入口 | ✅ 已验证（属性开关） |
| 新装应用自动纳入 | ✅ 已验证（含开机链路） |
| **可听感的全局低音** | ❌ **未达成**，最终闸门在厂商 DSP 层 |

**如果你要的是"刷完就有全局低音"，这个仓库目前给不了。** 它的价值在于：把链路挖清楚了、把不可行的路线排除了、留了一套可以继续做实验的工具。

---

## 一、已确证的链路

测试机型：荣耀 Magic8 Pro（BKQ-AN90）/ MagicOS 10.0.0.120 / Android 16。

```
设置 > 声音和振动 > 音质和音效 > 外放音效 > 尊享低音
   │
   ├─ SWSHeadphone（com.hihonor.imedia.sws）
   │     └─ 写 Settings.System.bass_sound_effect_app_list
   │        格式：包名,uid,开关;    （uid = userId*100000 + appId）
   │        例：com.tencent.mm,10243,1
   │        ⚠ 那个数字是 UID 不是索引，12810241 = 分身用户 128 的抖音
   │
   ├─ AudioFlinger 的荣耀扩展：/system/lib64/libaudioflinger.honor.so
   │     HonorAudioFlinger::InitBassSoundEffectWhiteList()
   │       └─ 解析 /odm/etc/audio/hw_sound_effect_config.xml
   │           <whiteapp index="86" package="com.ss.android.ugc.aweme"
   │                     open_base_sound="0" ignore_aaudio="0" />
   │           原厂 174 条：96 个 open_base_sound=1，78 个 =0
   │
   └─ 最终裁判在 DSP：
        SWS → setParameters(HP_SCENE_MODE / HP_EQ* ...) → libpal_cust.so
            → XISTEN 拼出场景名
              SPK_FOLD_BASS_OFF_PORTRAIT_MUSIC_TWO
```

### 关键发现

1. **`open_base_sound` 决定"默认走不走低音"**：音乐类 =1，抖音/微信/QQ/微博/小红书 =0。这是"为什么我的应用没低音"的直接原因。
2. **动态可观测**：`dumpsys media.audio_flinger` 里能看到 SWS 实时下发的全部 KVP 参数（实测 79 条），是很好的调试探针。
3. **`BASS_OFF` 是运行时拼出来的**，不在任何文件里——把 `/system/lib64`、`/vendor/lib64` 全 grep 过，无字面量。

---

## 二、卡在哪

注入 `hw_sound_effect_config.xml` 后：

- 文件挂载成功，522 条，355 个已装应用全覆盖；
- SWS 确实读到了这份表，把 `bass_sound_effect_app_list` 从 9 条扩写到 **334 条**，全部 `state=1`；
- **但听感无变化。**

结论：`bass_sound_effect_app_list` 与 `hw_sound_effect_config.xml` 只影响"谁被标记为支持"，**真正决定 BASS_ON/OFF 的是 `libpal_cust.so` → XISTEN DSP 那一段**，纯文件/设置层改不动。

### 已排除的路线

| 路线 | 结论 |
|---|---|
| 改 `bass_sound_effect_app_list` | 只影响 UI 与框架标记，不影响 DSP |
| 改 `hw_sound_effect_config.xml` | 同上，SWS 会同步，DSP 不认 |
| 改 `persist.vendor.audio.honorsound_spkswitch.default` | 已是 `bass`，改 standard/3d 无 DSP 反应 |
| `tinyplay` 直接喂 PCM | 绕过 AudioFlinger，不触发场景切换，无观测价值 |

### 下一步可尝试

1. `service call audio ...` 直接灌 `HP_SCENE_MODE`（绕开 SWS）
2. LSPosed 钩 `com.hihonor.imedia.sws`，让它永远上报"低音开"
3. native patch `libpal_cust.so`

以上都还没做。

---

## 三、仓库里有什么

虽然没达成目标，这些工具是可用的、经过实机验证的：

| 功能 | 说明 |
|---|---|
| 白名单注入 | 生成 522 条的 XML 并 bind mount 到 `/odm/etc/audio/` |
| **覆盖率自检** | `verify.sh`：已装应用是不是 100% 进了白名单 |
| **A/B 开关** | `toggle.sh`：原厂 ↔ 补丁，自动重启 audioserver |
| **新装应用自动纳入** | 后台监视 `packages.list`，60 秒内补进表（放音时不重启） |
| **隐藏「支援的應用程式」** | `ro.vendor.audio.honorsound_apklistswitch.support=0` |
| 原厂备份 / 一键回滚 | 卸载自动还原，`revert.sh` 手动回滚 |
| 诊断探针 | `probe.sh` 输出设备音效全貌 |

### 命令

```sh
su -c sh /data/adb/honor_bass/bin/verify.sh    # 覆盖率自检
su -c sh /data/adb/honor_bass/bin/toggle.sh    # A/B 对比
su -c sh /data/adb/honor_bass/bin/probe.sh     # 诊断报告
su -c sh /data/adb/honor_bass/bin/status.sh    # 状态
su -c sh /data/adb/honor_bass/bin/revert.sh    # 回滚
```

---

## 四、安装与回滚

**安装**：KernelSU / Magisk 管理器 → 从本地安装 zip → 重启。

**回滚**：管理器内卸载即可，`uninstall.sh` 会摘挂载、还原设置项、删除 `/data/adb/honor_bass`。

**最坏情况**：重启即恢复原厂（挂载不持久，模块不运行就无覆盖）。模块不改内核、不改框架、不注入进程。

---

## 五、兼容性

仅在 Magic8 Pro（BKQ-AN90）/ MagicOS 10 上验证。其他机型：

- 如果 `/odm/etc/audio/hw_sound_effect_config.xml` 不存在，模块会记录"不支持"并跳过，不会乱动系统；
- 跑一次 `probe.sh` 就能看出来你的机器是不是同一套实现。

---

## 六、致谢与免责

- 逆向结论来自对公开系统镜像内文件与运行时状态的分析，未使用任何未公开工具。
- 模块不包含、不提供任何荣耀音效资源。
- 改音效有烧喇叭的风险，音量别一上来拉满。**自己承担风险。**
