// 第二百五十三批（owner 清单 2-10）：Windows 版图标四角圆角，与移动版一致。
//
// 根因：`assets/icon.png` 是满幅不透明方图（454186 字节，移动端与安装包共用，
// 不许改它的字节）。移动端看起来是圆角，是启动器自己套了圆角蒙版；Windows
// 的 `.ico` 没有这一层，于是同一个源图在桌面上是直角方块。
//
// 修法：只在**生成 .ico 时**套一次圆角蒙版（`tool/make_ico.py`），
// 不改源图、不影响 Android/iOS、不影响包内 assets 的大小与哈希。
//
// 本测试只断言源码与工作流事实（不启 Python、不截图）：
//  - 分层：`rounded_square` 每档按自己的尺寸画圆角（超采样后缩回），
//    而不是让 Pillow 拿一张图逐档缩放（16/24/32 的圆角会缩成一团糊）；
//  - 容器：ICO 由 `build_ico` 自己拼装，PNG 帧升序写入，256 在目录里写 0；
//  - 源图：仍读 `assets/icon.png` 且不改写它；
//  - 接线：Windows 工作流仍在构建前调用这个脚本。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('#'))
    .join('\n');

void main() {
  group('Windows 图标：圆角在生成 .ico 时套，不动源图', () {
    final py = codeOf('tool/make_ico.py');

    test('源图与输出路径未被改写', () {
      expect(py.contains('SRC = "assets/icon.png"'), isTrue);
      expect(py.contains('DST = "windows/runner/resources/app_icon.ico"'),
          isTrue);
      // 不许回写源图：只 open 读，唯一写出目标是 DST。
      expect(py.contains('Image.open(SRC)'), isTrue);
      expect(py.contains('open(DST, "wb")'), isTrue);
      expect(py.contains('save(SRC'), isFalse);
    });

    test('每档按自己的尺寸画圆角（超采样后缩回）', () {
      final hit = py.indexOf('def rounded_square(');
      expect(hit, greaterThan(0), reason: '圆角蒙版函数不见了');
      final body = py.substring(hit, (hit + 700).clamp(0, py.length));
      expect(body.contains('rounded_rectangle'), isTrue,
          reason: '必须真的画圆角矩形蒙版');
      expect(body.contains('RADIUS_RATIO'), isTrue,
          reason: '圆角半径必须来自同一个常量，不能每档各写一个数');
      expect(body.contains('resize((size, size)'), isTrue,
          reason: '蒙版必须缩回目标边长');
      // 超采样：画大再缩，小尺寸边缘才不糊。
      expect(py.contains('SUPERSAMPLE'), isTrue);
      expect(RegExp(r'RADIUS_RATIO = 0\.\d+').hasMatch(py), isTrue,
          reason: '圆角比例应是一个显式常量');
    });

    test('逐档各自编码成 PNG，不走 Pillow 的 ICO 缩放', () {
      final hit = py.indexOf('def main(');
      expect(hit, greaterThan(0));
      final body = py.substring(hit, (hit + 700).clamp(0, py.length));
      expect(body.contains('for size in SIZES'), isTrue,
          reason: '必须逐档自己渲染');
      expect(body.contains('rounded_square(src, size)'), isTrue);
      expect(body.contains('format="PNG"'), isTrue,
          reason: '每帧应是 PNG（Vista 起 ICO 支持）');
      expect(body.contains('build_ico(frames)'), isTrue);
      expect(body.contains('sizes=['), isFalse,
          reason: 'Pillow 的 ICO 逐档缩放会把小尺寸圆角缩糊，不能用');
    });

    test('ICO 容器自己拼：帧升序、256 写 0、偏移连续', () {
      final hit = py.indexOf('def build_ico(');
      expect(hit, greaterThan(0), reason: 'ICO 容器拼装函数不见了');
      final body = py.substring(hit, (hit + 1600).clamp(0, py.length));
      expect(body.contains('sorted(frames'), isTrue,
          reason: '目录必须按边长升序');
      expect(body.contains('dim = 0 if size >= 256 else size'), isTrue,
          reason: 'ICO 目录里 256 要写 0');
      expect(body.contains('struct.pack("<HHH", 0, 1, len(frames))'), isTrue,
          reason: 'ICONDIR 头必须是 reserved=0/type=1/count=n');
      expect(body.contains('"<BBBBHHII"'), isTrue,
          reason: 'ICONDIRENTRY 是 16 字节定长');
      expect(body.contains('offset += len(png)'), isTrue,
          reason: '数据偏移必须累加，否则读出来的帧是错的');
    });

    test('Windows 工作流仍在构建前调用脚本', () {
      final wf = codeOf('.github/workflows/windows.yml');
      expect(wf.contains('python tool/make_ico.py'), isTrue,
          reason: '脚本没接线，改了也不会生效');
      final ico = wf.indexOf('python tool/make_ico.py');
      final build = wf.indexOf('flutter build windows --release');
      expect(build, greaterThan(0));
      expect(ico, lessThan(build), reason: '图标必须在打包前生成');
      expect(wf.contains('pillow'), isTrue, reason: '需要 pillow 才能画蒙版');
    });
  });
}
