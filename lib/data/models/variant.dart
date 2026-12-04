/// Empat varian presisi model yang dibandingkan.
enum Variant {
  fp32('fp32', 'Presisi penuh (acuan)', 'assets/models/mobilenet_v3_small_fp32.onnx'),
  fp16('fp16', 'Setengah presisi', 'assets/models/mobilenet_v3_small_fp16.onnx'),
  int8('int8', 'Kuantisasi 8-bit', 'assets/models/mobilenet_v3_small_int8.onnx'),
  int16('int16', 'Kuantisasi 16-bit', 'assets/models/mobilenet_v3_small_int16.onnx');

  const Variant(this.label, this.description, this.asset);
  final String label;
  final String description;
  final String asset;
}
