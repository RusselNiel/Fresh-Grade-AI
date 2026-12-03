class PredictionResult {
  final String label; // pananglitan: Fresh, Ripe, Rotten
  final double confidence; // 0.0 - 1.0
  final String fileName;
  final DateTime createdAt;

  const PredictionResult({
    required this.label,
    required this.confidence,
    required this.fileName,
    required this.createdAt,
  });

  /// Gi-expect nga JSON gikan sa server: {"label": "Fresh", "confidence": 0.93}
  factory PredictionResult.fromJson(Map<String, dynamic> json, String fileName) {
    return PredictionResult(
      label: json['label'].toString(),
      confidence: (json['confidence'] as num).toDouble(),
      fileName: fileName,
      createdAt: DateTime.now(),
    );
  }
}