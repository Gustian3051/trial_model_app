
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../models/labels_meta.dart';
import '../models/test_image.dart';

class LoadedImages {
  LoadedImages(this.images, this.preprocessMsPerImage, this.meta);
  final List<TestImage> images;
  final double preprocessMsPerImage;
  final LabelsMeta meta;
}

/// Memuat gambar uji dari assets/test_images lalu mempraproses:
/// RGB, resize bilinear 224x224, 0..255, NCHW.
class TestImageLoader {
  static const _size = 224;

  Future<LoadedImages> load({
    int stride = 1,
    int? limit,
    void Function(int done, int total)? onProgress,
  }) async {
    final meta = await LabelsMeta.load();
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    var paths = manifest
        .listAssets()
        .where((p) => p.startsWith('assets/test_images/'))
        .toList()
      ..sort();
    if (stride > 1 || limit != null) {
      paths = [for (var i = 0; i < paths.length; i += stride) paths[i]];
      if (limit != null && paths.length > limit) {
        paths = paths.sublist(0, limit);
      }
    }

    final images = <TestImage>[];
    final sw = Stopwatch();
    var done = 0;
    var totalUs = 0;
    for (final path in paths) {
      final name = path.split('/').last;
      final label = meta.codes.indexOf(name.split('_').first);
      if (label < 0) continue;
      final bytes = (await rootBundle.load(path)).buffer.asUint8List();
      sw
        ..reset()
        ..start();
      final decoded = img.decodeImage(bytes)!;
      final resized = img.copyResize(
        decoded,
        width: _size,
        height: _size,
        interpolation: img.Interpolation.linear,
      );
      final t = Uint8List(3 * _size * _size);
      const plane = _size * _size;
      for (var y = 0; y < _size; y++) {
        for (var x = 0; x < _size; x++) {
          final px = resized.getPixel(x, y);
          final i = y * _size + x;
          t[i] = px.r.toInt();
          t[plane + i] = px.g.toInt();
          t[2 * plane + i] = px.b.toInt();
        }
      }
      sw.stop();
      totalUs += sw.elapsedMicroseconds;
      images.add(TestImage(name, label, t));
      if (++done % 50 == 0) {
        onProgress?.call(done, paths.length);
        // beri kesempatan UI menggambar
        await Future<void>.delayed(Duration.zero);
      }
    }
    return LoadedImages(
      images,
      images.isEmpty ? 0.0 : totalUs / 1000 / images.length,
      meta,
    );
  }
}
