import 'dart:typed_data';

/// Satu gambar uji yang sudah dipraproses: piksel RGB 224x224 tersusun NCHW
/// (uint8, 0..255). Disimpan uint8 agar 652 gambar hanya ~98 MB; diubah ke
/// Float32 [1,3,224,224] saat dibutuhkan.
class TestImage {
  TestImage(this.name, this.label, this.rgb);
  final String name;
  final int label;
  final Uint8List rgb;

  Float32List toTensor() {
    final t = Float32List(rgb.length);
    for (var i = 0; i < rgb.length; i++) {
      t[i] = rgb[i].toDouble();
    }
    return t;
  }
}
