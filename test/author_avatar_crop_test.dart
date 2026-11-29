import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/main.dart';

void main() {
  group('J12b 头像裁切几何', () {
    test('zoom 夹紧到 1..4，非法值回落到 1', () {
      expect(avatarCropClampZoom(0.2), 1.0);
      expect(avatarCropClampZoom(2.5), 2.5);
      expect(avatarCropClampZoom(99), 4.0);
      expect(avatarCropClampZoom(double.nan), 1.0);
      expect(avatarCropClampZoom(double.infinity), 1.0);
    });

    test('cover 后按 zoom 放大：横图短边贴合视窗', () {
      final s = avatarCropDisplaySize(const Size(1000, 500), 300, 1);
      expect(s.width, 600);
      expect(s.height, 300);
      final z2 = avatarCropDisplaySize(const Size(1000, 500), 300, 2);
      expect(z2.width, 1200);
      expect(z2.height, 600);
    });

    test('cover 后按 zoom 放大：竖图同理', () {
      final s = avatarCropDisplaySize(const Size(500, 1000), 300, 1);
      expect(s.width, 300);
      expect(s.height, 600);
    });

    test('参数非法时显示尺寸为零', () {
      expect(avatarCropDisplaySize(Size.zero, 300, 1), Size.zero);
      expect(avatarCropDisplaySize(const Size(100, 100), 0, 1), Size.zero);
    });

    test('平移夹紧：不露黑边，不可移动方向恒为 0', () {
      const display = Size(600, 300);
      expect(avatarCropClampOffset(const Offset(999, 999), display, 300),
          const Offset(150, 0));
      expect(avatarCropClampOffset(const Offset(-999, -999), display, 300),
          const Offset(-150, 0));
      expect(avatarCropClampOffset(const Offset(20, -50), display, 300),
          const Offset(20, 0));
    });

    // 批 A 拉伸复验（owner 判据：屏幕比例 vs 源图 <2%）——不靠截图，靠几何契约。
    // 覆盖的源图短边贴合视窗后按 zoom 放大；display 的宽高比必须与源图一致到
    // 0.1% 以内（远严于 2%），任何 zoom / 任意源图形状都成立。若哪天改成
    // 分别缩放两轴（BoxFit.fill 式），这里立刻红。
    test('拉伸复验：display 宽高比 == 源图宽高比（任意形状/zoom，<0.1%）', () {
      const sources = <Size>[
        Size(1000, 500),
        Size(500, 1000),
        Size(1080, 1080),
        Size(1920, 1080),
        Size(1080, 1920),
        Size(800, 600),
        Size(640, 1136),
        Size(1136, 640),
        Size(3024, 4032),
        Size(4032, 3024),
      ];
      for (final src in sources) {
        final srcRatio = src.width / src.height;
        for (final viewSide in const [1.0, 137.0, 300.0, 720.0]) {
          for (final zoom in const [1.0, 1.25, 2.0, 4.0]) {
            final d = avatarCropDisplaySize(src, viewSide, zoom);
            expect(d.width.sign, greaterThan(0));
            expect(d.height.sign, greaterThan(0));
            final dispRatio = d.width / d.height;
            final err = (dispRatio - srcRatio).abs() / srcRatio;
            expect(err, lessThan(0.001),
                reason: 'src=$src view=$viewSide zoom=$zoom -> $d');
          }
        }
      }
    });

    // 保存的裁切框是正方形（RepaintBoundary 边长 = viewSide），因此在裁切框内
    // 显示区始终按比例覆盖——方形截图里的内容天然不拉伸。验证：任意形状下
    // display 至少盖满正方形一维（cover 语义），不会把内容留黑边后再被拉满。
    test('拉伸复验：cover 后显示区至少盖满裁切框一维（不产生变形填充）', () {
      const sources = <Size>[
        Size(1000, 500),
        Size(500, 1000),
        Size(1080, 1080),
        Size(1920, 1080),
      ];
      for (final src in sources) {
        for (final viewSide in const [137.0, 300.0, 720.0]) {
          final d = avatarCropDisplaySize(src, viewSide, 1.0);
          // cover：短边方向恰好等于裁切框边长，长边方向 ≥ 边长。
          final minSide = d.width < d.height ? d.width : d.height;
          final maxSide = d.width < d.height ? d.height : d.width;
          expect((minSide - viewSide).abs(), lessThan(1e-6),
              reason: 'short side must equal crop side, src=$src view=$viewSide d=$d');
          expect(maxSide, greaterThanOrEqualTo(viewSide - 1e-6));
        }
      }
    });

    test('渲染像素比保证短边 ≥512，且不无限放大', () {
      expect(avatarCropPixelRatio(320), closeTo(1.6, 1e-9));
      expect(avatarCropPixelRatio(100), closeTo(5.12, 1e-9));
      expect(avatarCropPixelRatio(50), 6.0);
      expect(avatarCropPixelRatio(2000), 1.0);
      expect(avatarCropPixelRatio(0), 1.0);
    });
  });

  group('J13 简介校验', () {
    test('按 Unicode 码点计数（中文/emoji 各算 1）', () {
      expect(authorBioLength('中文abc'), 5);
      expect(authorBioLength('😀'), 1);
      expect(authorBioLength(''), 0);
    });

    test('去掉 CR 与首尾空白，空串合法（表示清空）', () {
      expect(normalizeAuthorBio('  a\r\nb  '), 'a\nb');
      expect(validateAuthorBio(''), isNull);
      expect(validateAuthorBio('   '), isNull);
    });

    test('0–500 字合法，501 字拒绝', () {
      expect(validateAuthorBio('a' * 500), isNull);
      final err = validateAuthorBio('a' * 501);
      expect(err, isNotNull);
      expect(err, contains('500'));
    });

    test('bioAt 时间格式化：0 为空串，正常值带日期时间', () {
      expect(formatAuthorBioAt(0), '');
      expect(formatAuthorBioAt(-1), '');
      final ts = DateTime(2026, 11, 17, 22, 2).millisecondsSinceEpoch ~/ 1000;
      expect(formatAuthorBioAt(ts), '2026-11-17 22:02');
    });
  });
}
