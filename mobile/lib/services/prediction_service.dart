import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import '../models/prediction_result.dart';

class PredictionService {
  PredictionService._();
  static final instance = PredictionService._();

  /// Parehas sa ApiService/ApiConfig — ayaw na og hardcode og laing
  /// address dinhi.
  static String get baseUrl => ApiConfig.baseUrl;

  /// I-set sa false kung andam na ang imong server.
  static bool useMock = false;

  Future<PredictionResult> predict(File file) async {
    final name = file.path.split(Platform.pathSeparator).last;

    if (useMock) {
      await Future.delayed(const Duration(seconds: 2));
      const labels = ['Fresh', 'Ripe', 'Rotten'];
      final r = Random();
      return PredictionResult(
        label: labels[r.nextInt(labels.length)],
        confidence: 0.7 + r.nextDouble() * 0.29,
        fileName: name,
        createdAt: DateTime.now(),
      );
    }

    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/predict'))
      ..files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final res = await http.Response.fromStream(streamed);

    if (res.statusCode != 200) {
      throw Exception('Server error (${res.statusCode})');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return PredictionResult.fromJson(data, name);
  }
}