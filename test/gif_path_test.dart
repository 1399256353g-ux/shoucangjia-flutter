import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/media_path.dart';
import 'package:shoucangjia/media_resize.dart';
import 'package:shoucangjia/main.dart' as app;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('合成双帧 GIF 保留源响应，解码器识别两帧', () async {
    final cfg = app.Cfg()..bindLibrary('1', 'https://s.invalid');
    expect(cfg.pictureUrl(originalPictureUrl('1.gif?w=16&v=2#3'), lib: '1'),
        'https://s.invalid/media/1/1.gif?v=2#3');
    expect(cfg.pictureUrl('1#2.png', lib: '1'),
        'https://s.invalid/media/1/1%232.png');
    final data = Uint8List.fromList([
      ...'GIF89a'.codeUnits,
      1, 0, 1, 0, 128, 0, 0, 0, 0, 0, 255, 255, 255,
      for (final pixel in [0x44, 0x4c]) ...[
        33, 249, 4, 0, 10, 0, 0, 0,
        44, 0, 0, 0, 0, 1, 0, 1, 0, 0,
        2, 2, pixel, 1, 0,
      ],
      59,
    ]);
    final codec = await ui.instantiateImageCodec(data);
    addTearDown(codec.dispose);
    expect(codec.frameCount, 2);
  });

  test('播放动图不传解码宽度或服务端缩略参数', () {
    for (final path in ['1.GIF?x=1', '2.WeBp#3', '3.apng', '4.PNG?w=44']) {
      expect(needsNativePictureDecode(path), isTrue);
    }
    expect(isImageMediaPath('3.apng'), isTrue);
    expect(isVideoMediaPath('5_anim.MP4#1'), isTrue);
    expect(originalPictureUrl('/1.webp?w=12&v=2&W=8#3'), '/1.webp?v=2#3');
    expect(originalPictureUrl('2.gif?w=40'), '2.gif');
    expect(needsNativePictureDecode('4.jpg?q=1.gif'), isFalse);
    final source = File('lib/main.dart').readAsStringSync();
    final start = source.indexOf('if (needsNativePictureDecode(path))');
    final body = source.substring(start, source.indexOf('return CachedNetworkImage(', start));
    expect(body, contains('Image.network(url'));
    expect(body, contains('FilterQuality.high'));
    expect(body, isNot(contains('cacheWidth:')));
    expect(body, isNot(contains('withImageWidth(')));
  });

  test('GIF 路径识别（含大小写与查询串）', () {
    expect(app.isGifPath('/media/lib/PIC/a_01.gif'), isTrue);
    expect(app.isGifPath('/media/lib/PIC/a_01.GIF'), isTrue);
    expect(app.isGifPath('/media/lib/PIC/a_01.gif?x=1'), isTrue);
    expect(app.isGifPath('/media/lib/PIC/a_01.webp'), isFalse);
    expect(app.isGifPath('/media/lib/PIC/a_01.jpg'), isFalse);
    expect(app.isGifPath('/media/lib/PIC/agif_01.png'), isFalse);
    expect(app.isGifPath('/media/lib/VID/a.mp4'), isFalse);
  });
}
