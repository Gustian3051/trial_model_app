class BenchConfig {
  const BenchConfig({this.warmup = 10, this.iterations = 100, this.threads = 2});
  final int warmup;
  final int iterations;
  final int threads;
}
