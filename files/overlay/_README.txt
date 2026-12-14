把要覆盖到系统的文件，按「系统里的完整路径」放进这个目录。

例如要替换 /vendor/etc/audio_effects.xml，就这样放：
    overlay/vendor/etc/audio_effects.xml

开机时模块会把这个文件 bind 挂载到 /vendor/etc/audio_effects.xml。
要求：目标文件必须本来就存在（模块不会凭空造文件）。

取消挂载：
    su -c sh /data/adb/honor_bass/bin/revert.sh

以 _ 开头的文件会被忽略（比如本说明）。
