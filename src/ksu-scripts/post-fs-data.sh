#!/system/bin/sh
# 开机音总开关：
# - AOSP audioplay 看 persist.sys.bootanim.play_sound
# - MIUI playBackgroundMusic 看 persist.sys.boot_audio.enabled
# - ColorOS BootSound 看 persist.sys.poweronsound（1=播）和 persist.sys.nobootsound（1=禁）
# 均是 persist 属性，卸载时要在 uninstall.sh 里还原。
# KSU 执行 post-fs-data.sh 时不设 $MODPATH，路径必须写死。
MODDIR=/data/adb/modules/__ID__
CONF=/data/adb/genshin_bootanim/config.conf
DST=/data/system/theme/boots/bootaudio.mp3
SRC="$MODDIR/files/bootaudio.mp3"
COLOROS_DIR=/my_product/media/bootanimation
COLOROS_ANIM="$MODDIR/files/coloros_bootanimation.zip"

MUTE=0
if [ -f "$CONF" ] && grep -q '^SILENT=1$' "$CONF"; then
    MUTE=1
fi

if [ "$MUTE" = "1" ]; then
    setprop persist.sys.bootanim.play_sound 0
    setprop persist.sys.boot_audio.enabled 0
    setprop persist.sys.poweronsound 0
    setprop persist.sys.nobootsound 1
else
    setprop persist.sys.bootanim.play_sound 1
    setprop persist.sys.boot_audio.enabled 1
    setprop persist.sys.poweronsound 1
    setprop persist.sys.nobootsound 0
fi

if [ -f "$COLOROS_ANIM" ] && [ -d "$COLOROS_DIR" ]; then
    # ColorOS bootanim 启动（~12.6s）早于 audioserver/AudioService 就绪（~23s）；
    # 默认 BootSound 会等 permission + sleep(2)，6 秒动画退出前音效根本来不及播。
    # 有声模式下启用 OPLUS 官方开关，让 bootanim 等 audio 服务就绪后再音画同步播放。
    if [ "$MUTE" != "1" ] && [ -x /data/adb/ksu/bin/resetprop ]; then
        /data/adb/ksu/bin/resetprop ro.boot.sound.wait.audio true
    fi

    chmod 644 "$COLOROS_ANIM"
    chown 0:0 "$COLOROS_ANIM" 2>/dev/null
    chcon u:object_r:system_file:s0 "$COLOROS_ANIM" 2>/dev/null
    if [ -f "$SRC" ]; then
        chmod 644 "$SRC"
        chown 0:0 "$SRC" 2>/dev/null
        chcon u:object_r:system_file:s0 "$SRC" 2>/dev/null
    fi

    BB=/data/adb/ksu/bin/busybox
    if [ -x "$BB" ]; then
        MOUNT="$BB mount"
    else
        MOUNT=mount
    fi

    TMP_ORIG=/dev/.genshin_bootanim_orig
    MOUNTED=0
    if mkdir -p "$TMP_ORIG" 2>/dev/null \
        && $MOUNT -o bind "$COLOROS_DIR" "$TMP_ORIG" 2>/dev/null \
        && $MOUNT --make-private "$TMP_ORIG" 2>/dev/null; then
        if $MOUNT -t tmpfs -o mode=755 tmpfs "$COLOROS_DIR" 2>/dev/null; then
            chcon u:object_r:system_file:s0 "$COLOROS_DIR" 2>/dev/null
            for item in "$TMP_ORIG"/*; do
                [ -e "$item" ] || continue
                name="${item##*/}"
                case "$name" in
                    bootanimation.zip|poweron.ogg) continue ;;
                esac
                target="$COLOROS_DIR/$name"
                if [ -d "$item" ]; then
                    mkdir -p "$target"
                    chmod 755 "$target"
                    chcon u:object_r:system_file:s0 "$target" 2>/dev/null
                    $MOUNT -o bind "$item" "$target" 2>/dev/null
                elif [ -f "$item" ]; then
                    : > "$target"
                    chmod 644 "$target"
                    chcon u:object_r:system_file:s0 "$target" 2>/dev/null
                    $MOUNT -o bind "$item" "$target" 2>/dev/null
                fi
            done

            : > "$COLOROS_DIR/bootanimation.zip"
            chmod 644 "$COLOROS_DIR/bootanimation.zip"
            chcon u:object_r:system_file:s0 "$COLOROS_DIR/bootanimation.zip" 2>/dev/null
            if $MOUNT -o bind "$COLOROS_ANIM" "$COLOROS_DIR/bootanimation.zip" 2>/dev/null; then
                MOUNTED=1
                if [ -f "$SRC" ]; then
                    : > "$COLOROS_DIR/poweron.ogg"
                    chmod 644 "$COLOROS_DIR/poweron.ogg"
                    chcon u:object_r:system_file:s0 "$COLOROS_DIR/poweron.ogg" 2>/dev/null
                    $MOUNT -o bind "$SRC" "$COLOROS_DIR/poweron.ogg" 2>/dev/null
                fi
            else
                umount "$COLOROS_DIR" 2>/dev/null
            fi
        fi
        umount -l "$TMP_ORIG" 2>/dev/null
        rmdir "$TMP_ORIG" 2>/dev/null
    else
        umount -l "$TMP_ORIG" 2>/dev/null
        rmdir "$TMP_ORIG" 2>/dev/null
    fi

    if [ "$MOUNTED" != "1" ]; then
        mount -o bind "$COLOROS_ANIM" "$COLOROS_DIR/bootanimation.zip" 2>/dev/null
    fi
elif [ "$MUTE" != "1" ] && [ -f "$SRC" ]; then
    mkdir -p "${DST%/*}"
    cp -f "$SRC" "$DST"
    chmod 644 "$DST"
    chown 0:0 "$DST" 2>/dev/null
    restorecon "$DST" 2>/dev/null
fi
