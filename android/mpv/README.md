# Android 倍速播放：切速时钟与硬解前丢帧

`media_kit` 使用 `libpilimpv.so` 作为 mpv 入口。该库从 mpv 0.41.0 源码构建，动态链接现有 Android JAR 中 `libmpv.so` 导出的 FFmpeg、dav1d、libplacebo 和 libass。只增加播放器核心，不复制编解码库，不修改 pub 缓存。其他平台继续使用原来的库。

## 切速时的音频时钟与画面调度

`video-sync=audio` 下，改变 `speed` 并不会改变已送给音频输出的 PCM。原先用新倍速乘整段 AO 延迟，会在 1× → 3× 时把 120 ms 旧 PCM 当成 360 ms 媒体时间，音频时钟瞬间倒退 240 ms。反向切速则会向前跳。`rate_queue.h` 按滤镜实际输出的音频帧倍速记录最近 8 段连续 PCM，用同一个分段映射计算当前音频位置、视频呈现截止时间和预计呈现时的音画偏差。仅混合倍速期间绕过原先的单速平滑预测；清空音频输出或 seek 时清空历史。不会冲掉切速前的声音，不改请求倍速。

原 VO 在落后时最多可以连续约 100 ms 不画新帧。对于音频时钟驱动的加速播放，帧逾期不足 100 ms 时，将连续跳过绘制的时间窗口缩至 16 ms。严重过载时仍沿用原保护，避免因强制绘制继续积压。这个门限不是屏幕帧间隔保证。

## 为什么在送包前处理

4K60 在 3× 下若全量解码，每秒要解码 180 张画面。`vo` 丢帧可以少画，但不能少解；在使用的 FFmpeg 9.0.1 `libavcodec/mediacodecdec.c` 中，`mediacodec_receive_frame` 取压缩包后送给 MediaCodec，并不根据 `skip_frame=NONREF` 过滤 AV1 帧。把纹理缩到 1280 或绕过 GPU 也不能消除这类累积延迟。

`early-drop.patch` 在 mpv 的音频时钟检测到画面持续落后（超过 25 ms、持续至少 35 ms），且倍速大于 1、输入需求超过 60 fps 时，允许解码线程在 `avcodec_send_packet` 之前跳过不可被后续帧引用的显示画面。策略保持到变速或解码器重置，避免刚追平又积压。同一段播放内记住最近一次过载的倍速，再次长按到该倍速时不必重新积压。seek 或解码器重置会清除记录。`framedrop=no` 禁用。正常的 VO 丢帧逻辑仍在。AV1 用 PTS、AVC/HEVC 用 DTS（避免 B 帧乱序），将当前包的时间戳和上一个保留样本比较；DASH 的 EDL 分段可能会令 mpv 标记整条流存在缺失 PTS，不能据此禁用整条流。

`av1_drop.h` 由 dav1d 读取序列头，按 AV1 `uncompressed_header()` 定位 `refresh_frame_flags`。仅处理可识别的单层、显示型、非容错 INTER 帧，要求参考刷新掩码为零。支持整帧 OBU，以及帧头后跟一个完整 tile group 的形式。含隐藏参考帧的包仅裁去末尾的非参考画面。保留 `show_existing_frame`、关键帧、元数据、带附加数据的包、未知语法和异常时间戳。不会修改解复用缓存、音轨、画面分辨率或保留帧的时间戳。

`nal_drop.h` 在 MediaCodec 的 AVC/HEVC 入口按 avcC / hvcC 解析 MP4、DASH 长度前缀。必须整包检查所有切片：H.264 仅接受 `nal_ref_idc=0` 的非 IDR 普通切片；HEVC 仅接受明确声明单时间层的基层 `TRAIL_N`。允许前置 AUD，保留参数集、SEI、混合参考切片和异常长度。不按 B 帧标签丢包，参考 B 帧也必须解码。

这不是任意编码都能用的倍速保证。软解、Annex B、无法确认层级的 HEVC 仍按原路径解码。如果片源没有足够的可省略帧，就必须保留参考链。

## 构建与验证

- Android 构建机需要 Git、Python 3.12+、Flutter 指定版本的 NDK、Ninja（也会从 Android SDK 的 CMake 包查找）。首次构建下载校验过的源码、头文件和 Meson 到 `build/app/pilimpv`。升级 media_kit Android JAR 时需同步核对 `build.py` 的版本与校验和，不能仅跳过校验。
- `flutter build apk --profile --target-platform=android-arm64 --no-pub`。构建后可以用 NDK 的 `aarch64-linux-android24-clang` 编译本目录的 `av1_drop_test.c`，包含目录 `build/app/pilimpv/dav1d/include`，链接 `-Lbuild/app/pilimpv/lib/arm64-v8a -lmpv`。将测试程序和同一份 `libmpv.so` 放入设备临时目录，在该目录设置 `LD_LIBRARY_PATH` 运行测试程序。
- 回归时分别测固定 3×、1× → 3× → 1×，并覆盖音视频分离的 EDL、普通 MP4 和分块 AV1。以单调时钟记录 `time-pos` 与 `audio-pts` 的斜率，同时检查 `hwdec-current`、`video-params`、`video-out-params`、`avsync`、`decoder-frame-drop-count` 与 `frame-drop-count`。前两个时间戳不是同一时刻的物理呈现测量，不能仅凭 `avsync` 或丢帧计数判定同步。吞吐充足的对照样本不应持续触发早丢。
- `cc -std=c11 -Wall -Wextra -Werror android/mpv/rate_switch_test.c -o rate-test && ./rate-test`（也可用上述 NDK 编译后在设备上执行）。覆盖 AVC/HEVC 混合切片、错误长度、时间层、参考标记、快速连续切换和时钟双向换算。
- 切速测试要同时记录 SurfaceTexture 产生新时间戳时的单调时钟。比较 1× → 3× 和 3× → 1× 各自的最大更新间隔与音频时钟跳变；稳态速度另算，不能用 `speed` 属性替代。不要让另一路视频同时占用硬解器。
