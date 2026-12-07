"""生成 Windows 任务栏/资源管理器用的 app_icon.ico。

owner 2026-12-07：「win版图标改为四个圆角，跟移动版一样」。

- 源图仍是 `assets/icon.png`（454186 字节，移动端与安装包图标共用，
  **不许改它的字节**）；它本身是满幅不透明方图，四角 alpha=255。
- 移动端之所以看起来是圆角，是 Android/iOS 的启动器自己套了圆角蒙版；
  Windows 的 .ico 没有这一层，于是同一个源图在桌面上显示成直角方块。
- 所以在**生成 .ico 时**套一次圆角蒙版：只影响 Windows 图标，
  不改源图、不影响 Android/iOS、不影响包内 assets 的大小与哈希。

ICO 容器由本文件自己拼装（[build_ico]）：
Pillow 的 `save(format="ICO", sizes=[...])` 只会拿一张图逐档缩放，
16/24/32 的圆角会缩放成一团糊；而它也不接受 `append_images`。
这里让每一档**按自己的尺寸**画圆角，再各自编码成 PNG 塞进 ICO，
小尺寸边缘才是清晰的。

[build_ico] 不依赖 Pillow，可以单独验证容器格式。
"""

import io
import struct
import sys

SRC = "assets/icon.png"
DST = "windows/runner/resources/app_icon.ico"

# Windows 资源管理器/任务栏实际会取的几档（由小到大）。
SIZES = [16, 24, 32, 48, 64, 128, 256]

# 与 iOS/Android 启动器视觉接近的圆角比例（半径 / 边长，iOS 连续圆角近似）。
RADIUS_RATIO = 0.2237
# 蒙版超采样倍数：画 4 倍大再缩回去，小图标边缘才不会一格格跳。
SUPERSAMPLE = 4


def build_ico(frames) -> bytes:
    """把若干 (边长, PNG 字节) 组装成 .ico 容器。

    ICO 结构：
      ICONDIR        6 字节：reserved=0, type=1, count=n
      ICONDIRENTRY   16 字节 × n：宽/高(0 表示 256)、色数、保留、平面数、
                                 位深、数据长度、数据偏移
      数据区          各帧 PNG（Vista 起支持 PNG 压缩帧）

    尺寸必须升序写入（资源管理器按顺序挑最合适的一档）。
    """
    frames = sorted(frames, key=lambda f: f[0])
    header = struct.pack("<HHH", 0, 1, len(frames))
    offset = 6 + 16 * len(frames)
    entries = []
    blobs = []
    for size, png in frames:
        if not (1 <= size <= 256):
            raise ValueError("ICO 边长必须在 1..256：%r" % (size,))
        # 256 在目录里写 0；其余写真实边长（都 ≤255）。
        dim = 0 if size >= 256 else size
        entries.append(
            struct.pack(
                "<BBBBHHII",
                dim,      # 宽
                dim,      # 高
                0,        # 调色板颜色数（真彩写 0）
                0,        # 保留
                1,        # 平面数
                32,       # 位深
                len(png), # 该帧数据长度
                offset,   # 该帧数据偏移
            )
        )
        blobs.append(png)
        offset += len(png)
    return header + b"".join(entries) + b"".join(blobs)


def rounded_square(img, size: int):
    """把任意方图裁成「圆角方图」，四角之外透明。"""
    from PIL import Image, ImageDraw

    s = size * SUPERSAMPLE
    base = img.convert("RGBA").resize((s, s), Image.LANCZOS)
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, s - 1, s - 1], radius=int(s * RADIUS_RATIO), fill=255
    )
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    out.paste(base, (0, 0), mask)
    return out.resize((size, size), Image.LANCZOS)


def main() -> None:
    try:
        from PIL import Image
    except ImportError:
        sys.exit("需要 pillow：python -m pip install pillow")

    src = Image.open(SRC)
    frames = []
    for size in SIZES:
        buf = io.BytesIO()
        rounded_square(src, size).save(buf, format="PNG", optimize=True)
        frames.append((size, buf.getvalue()))
    data = build_ico(frames)
    with open(DST, "wb") as f:
        f.write(data)
    print("ico written: %s (%d bytes, %d frames)"
          % (DST, len(data), len(frames)))


if __name__ == "__main__":
    main()
