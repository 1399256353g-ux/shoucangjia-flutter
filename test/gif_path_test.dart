import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/media_path.dart';
import 'package:shoucangjia/media_resize.dart';
import 'package:shoucangjia/main.dart' as app;

void main() {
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
