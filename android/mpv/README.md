# Android AV1 倍速播放

`media_kit` 使用 `libpilimpv.so` 作为 mpv 入口。该库从 mpv 0.41.0 源码构建，动态链接现有 Android JAR 中 `libmpv.so` 导出的 FFmpeg、dav1d、libplacebo 和 libass。只增加播放器核心，不复制编解码库，不修改 pub 缓存。其他平台继续使用原来的库。

## 为什么在送包前处理

4K60 在 3× 下若全量解码，每秒要解码 180 张画面。`vo` 丢帧可以少画，但不能少解；在使用的 FFmpeg 9.0.1 `libavcodec/mediacodecdec.c` 中，`mediacodec_receive_frame` 取压缩包后送给 MediaCodec，并不根据 `skip_frame=NONREF` 过滤 AV1 帧。把纹理缩到 1280 或绕过 GPU 也不能消除这类累积延迟。

`early-drop.patch` 在 mpv 的音频时钟检测到画面持续落后（超过 50 ms、持续至少 100 ms），且倍速大于 1、输入需求超过 60 fps 时，允许解码线程在 `avcodec_send_packet` 之前跳过不可被后续帧引用的显示画面。策略保持到变速或解码器重置，避免刚追平又积压。`framedrop=no` 禁用。正常的 VO 丢帧逻辑仍在。只用当前包的时间戳和上一个保留样本比较；DASH 的 EDL 分段可能会令 mpv 标记整条流存在缺失 PTS，不能据此禁用整条流。

`av1_drop.h` 由 dav1d 读取序列头，按 AV1 `uncompressed_header()` 定位 `refresh_frame_flags`。仅处理可识别的单层、显示型、非容错 INTER 帧，要求参考刷新掩码为零。支持整帧 OBU，以及帧头后跟一个完整 tile group 的形式。含隐藏参考帧的包仅裁去末尾的非参考画面。保留 `show_existing_frame`、关键帧、元数据、带附加数据的包、未知语法和异常时间戳。不会修改解复用缓存、音轨、画面分辨率或保留帧的时间戳。

这不是任意编码都能用的倍速保证。若没有足够的非参考帧，必须保留参考链；HEVC、AVC 和软解仍走原路径。

## 构建与验证

- Android 构建机需要 Git、Python 3.12+、Flutter 指定版本的 NDK、Ninja（也会从 Android SDK 的 CMake 包查找）。首次构建下载校验过的源码、头文件和 Meson 到 `build/app/pilimpv`。升级 media_kit Android JAR 时需同步核对 `build.py` 的版本与校验和，不能仅跳过校验。
- `flutter build apk --profile --target-platform=android-arm64 --no-pub`。构建后可以用 NDK 的 `aarch64-linux-android24-clang` 编译本目录的 `av1_drop_test.c`，包含目录 `build/app/pilimpv/dav1d/include`，链接 `-Lbuild/app/pilimpv/lib/arm64-v8a -lmpv`。将测试程序和同一份 `libmpv.so` 放入设备临时目录，在该目录设置 `LD_LIBRARY_PATH` 运行测试程序。
- 回归时分别测固定 3×、1× → 3× → 1×，并覆盖音视频分离的 EDL、普通 MP4 和分块 AV1。以单调时钟记录 `time-pos` 与 `audio-pts` 的斜率，同时检查 `hwdec-current`、`video-params`、`video-out-params`、`avsync`、`decoder-frame-drop-count` 与 `frame-drop-count`。前两个时间戳不是同一时刻的物理呈现测量，不能仅凭 `avsync` 或丢帧计数判定同步。吞吐充足的对照样本不应持续触发早丢。
