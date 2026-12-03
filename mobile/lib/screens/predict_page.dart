// Fresh Grade AI - Mobile Scanner View (Flutter / Dart)
// Specifically crafted to match the exact Mobile UI Screen (390px Handheld Scanner View).
// Larger preview and sequential snapshot detection; existing API signatures retained.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';

// Brand & Minimalist Design System Tokens
const _forest = Color(0xFF064E3B);
const _forestDark = Color(0xFF022C22);
const _emerald = Color(0xFF10B981);
const _mint = Color(0xFFD1FAE5);
const _bg = Color(0xFFF8FAFC);
const _cardBg = Colors.white;
const _border = Color(0xFFE2E8F0);
const _textMuted = Color(0xFF64748B);

  class PredictPage extends StatefulWidget {
    final String? username;

    const PredictPage({super.key, this.username});

    @override
    State<PredictPage> createState() => _PredictPageState();
  }

  class _PredictPageState extends State<PredictPage> {
  final _picker = ImagePicker();
  CameraController? _camera;
  Timer? _detectionTimer;
  bool _startingCamera = false;
  bool _detecting = false;
  bool _capturing = false;
  bool _hasLiveResult = false;
  bool _predicting = false;
  bool _liveEnabled = false;
  Uint8List? _photo;
  Uint8List? _annotated;
  Map<String, dynamic>? _prediction;
  List<Map<String, dynamic>> _liveApples = [];
  int _frameWidth = 0;
  int _frameHeight = 0;
  String? _error;
  bool _standardsExpanded = false;

  @override
  void dispose() {
    _detectionTimer?.cancel();
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _stopCamera() async {
    _detectionTimer?.cancel();
    _detectionTimer = null;
    _liveEnabled = false;
    _liveApples = [];
    _hasLiveResult = false;
    _frameWidth = 0;
    _frameHeight = 0;
    final old = _camera;
    _camera = null;
    if (mounted) setState(() {});
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> _startCamera() async {
    if (_startingCamera || _capturing || !mounted) return;
    await _stopCamera();
    if (!mounted) return;
    setState(() {
      _startingCamera = true;
      _error = null;
      _prediction = null;
      _annotated = null;
      _photo = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw Exception('No camera is available on this device.');
      }
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _liveEnabled = true;
      });
      _detectionTimer = Timer.periodic(
        const Duration(milliseconds: 1800),
        (_) => _detectFrame(),
      );
      await _detectFrame();
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    } finally {
      if (mounted) setState(() => _startingCamera = false);
    }
  }

  void _scheduleDetection([Duration delay = const Duration(milliseconds: 250)]) {
    _detectionTimer?.cancel();
    if (mounted && _liveEnabled) {
      _detectionTimer = Timer(delay, _detectFrame);
    }
  }

  Future<void> _detectFrame() async {
    final camera = _camera;
    if (!_liveEnabled ||
        _capturing ||
        _predicting ||
        camera == null ||
        !camera.value.isInitialized ||
        camera.value.isTakingPicture) {
      return;
    }
    if (_detecting) {
      _scheduleDetection();
      return;
    }
    _detecting = true;
    try {
      final shot = await camera.takePicture();
      final bytes = await shot.readAsBytes();
      final result = await ApiService.detectApples(
        imageBytes: bytes,
        filename: 'live_frame.jpg',
      );
      if (!mounted || !_liveEnabled || camera != _camera) return;
      final raw = result['apples'];
      setState(() {
        _error = null;
        _hasLiveResult = true;
        _liveApples = raw is List
            ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        _frameWidth = (result['image_width'] as num?)?.toInt() ?? 0;
        _frameHeight = (result['image_height'] as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (mounted && _liveEnabled && camera == _camera) {
        setState(() {
          _liveApples = [];
          _hasLiveResult = false;
          _error = 'Live detection retrying: $e';
        });
      }
    } finally {
      _detecting = false;
      if (mounted && _liveEnabled && camera == _camera) {
        _scheduleDetection(_error == null ? const Duration(milliseconds: 250) : const Duration(seconds: 2));
      }
    }
  }

  Future<void> _captureAndPredict() async {
    final camera = _camera;
    if (camera == null || _predicting || _capturing) return;
    setState(() => _capturing = true);
    _detectionTimer?.cancel();
    _liveEnabled = false;
    try {
      // Wait only for the camera shutter, not for the backend inference.
      for (var i = 0; i < 50 && camera.value.isTakingPicture; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!mounted || camera != _camera) return;
      }
      if (!mounted || camera != _camera) return;
      if (camera.value.isTakingPicture) throw Exception('Camera is busy. Try again.');
      final shot = await camera.takePicture();
      final bytes = await shot.readAsBytes();
      await _stopCamera();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _prediction = null;
        _annotated = null;
      });
      await _predict(bytes, shot.name);
    } catch (e) {
      if (mounted) setState(() => _error = 'Capture failed: $e');
    } finally {
      if (mounted) {
        setState(() => _capturing = false);
        if (_camera == camera) {
          _liveEnabled = true;
          _scheduleDetection();
        }
      }
    }
  }

  Future<void> _pickGallery() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await _stopCamera();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _prediction = null;
        _annotated = null;
        _error = null;
      });
      await _predict(bytes, picked.name);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gallery error: $e');
    }
  }

  Future<void> _predict(Uint8List bytes, String filename) async {
    setState(() {
      _predicting = true;
      _error = null;
      _prediction = null;
      _annotated = null;
    });
    try {
      final response = await ApiService.predictFruit(
        imageBytes: bytes,
        filename: filename,
        username: widget.username,
      );
      Uint8List? annotated;
      final encoded = response['annotated_image_base64'];
      if (encoded is String && encoded.isNotEmpty) {
        annotated = base64Decode(encoded.contains(',') ? encoded.split(',').last : encoded);
      }
      if (!mounted) return;
      setState(() {
        _prediction = response;
        _annotated = annotated;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not check this photo. Make sure it shows an apple and try again. Details: $e');
    } finally {
      if (mounted) setState(() => _predicting = false);
    }
  }

  Color _gradeColor(String grade) {
    switch (grade.trim().toUpperCase()) {
      case 'A+':
        return const Color(0xFF059669);
      case 'B+':
        return const Color(0xFFD97706);
      case 'C+':
        return const Color(0xFFDC2626);
      default:
        return _forest;
    }
  }

  String _quality(String grade) {
    switch (grade.trim().toUpperCase()) {
      case 'A+':
        return 'Fresh';
      case 'B+':
        return 'Needs Checking';
      case 'C+':
        return 'Rotten';
      default:
        return 'No result';
    }
  }

  String _percent(dynamic value) {
    final number = value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
    return '${(number <= 1 ? number * 100 : number).toStringAsFixed(1)}%';
  }

  double _probValue(dynamic value) {
    if (value is num) return (value <= 1 ? value.toDouble() : value / 100).clamp(0.0, 1.0);
    final parsed = double.tryParse('$value') ?? 0;
    return (parsed <= 1 ? parsed : parsed / 100).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;

    return Scaffold(
      backgroundColor: _bg,
      // Minimalist Clean Mobile AppBar
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: _forestDark,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: _border, height: 1),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: _mint,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.eco_rounded, color: _forest, size: 18),
            ),
            const SizedBox(width: 8),
            const Text(
              'Fresh Grade AI',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                letterSpacing: -0.3,
                color: _forestDark,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: CircleAvatar(
              radius: 15,
              backgroundColor: _mint,
              child: const Icon(Icons.person, size: 18, color: _forest),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Rig / Station Subheader Card
                _buildStationHeader(),
                const SizedBox(height: 12),

                // Live Camera / Optical HUD Viewfinder
                _buildOpticalViewfinder(camera),
                const SizedBox(height: 12),

                // Mobile 3-Button Action Row (Live Cam | Capture & Predict | Gallery)
                _buildActionButtons(camera),
                const SizedBox(height: 18),

                // Prediction Progress Bar if in-flight
                if (_predicting) ...[
                  const ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(6)),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: _border,
                      color: _emerald,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text('Checking your apple...', style: TextStyle(fontSize: 11, color: _textMuted)),
                  ),
                  const SizedBox(height: 14),
                ],

                // Error Notification Box
                if (_error != null) ...[
                  _buildErrorBanner(_error!),
                  const SizedBox(height: 14),
                ],

                // Apple Quality Results (3 Metric Cards)
                _buildBatchSummary(),
                const SizedBox(height: 18),

                // Apple Details List
                _buildSpecimenDiagnostics(),
                const SizedBox(height: 16),

                // What do the grades mean? Accordion
                _buildReferenceStandardsAccordion(),
                const SizedBox(height: 14),

                // QA Audit Sync Notification Card
                _buildAuditSyncBadge(),
                const SizedBox(height: 14),

                // Bottom Telemetry Bar
                _buildBottomTelemetry(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Station info badge & Model state
  Widget _buildStationHeader() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: _forest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.eco, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Fresh Grade AI',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _forestDark),
                      ),
                      SizedBox(width: 5),
                      CircleAvatar(radius: 3, backgroundColor: _emerald),
                    ],
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Apple Quality Checker',
                    style: TextStyle(fontSize: 10.5, color: _textMuted, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _mint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(radius: 3, backgroundColor: _forest),
                  SizedBox(width: 4),
                  Text(
                    'Apple Detection',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: _forest),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  // Optical HUD Camera Viewfinder
  Widget _buildOpticalViewfinder(CameraController? camera) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          color: const Color(0xFF0D1612),
          child: AspectRatio(
            aspectRatio: MediaQuery.sizeOf(context).width < 600 ? 3 / 4 : 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (camera != null && camera.value.isInitialized) ...[
                  Center(
                    child: AspectRatio(
                      aspectRatio: MediaQuery.orientationOf(context) == Orientation.portrait
                          ? 1 / camera.value.aspectRatio
                          : camera.value.aspectRatio,
                      child: CameraPreview(camera, child: CustomPaint(
                        painter: _AppleBoxesPainter(_liveApples, _frameWidth, _frameHeight),
                      )),
                    ),
                  ),
                ] else if (_annotated != null) ...[
                  Image.memory(_annotated!, fit: BoxFit.contain),
                ] else if (_photo != null) ...[
                  Image.memory(_photo!, fit: BoxFit.contain),
                ] else ...[
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.center_focus_weak_rounded, size: 48, color: Colors.white.withValues(alpha: 0.3)),
                        const SizedBox(height: 8),
                        const Text(
                          'No photo selected\nUse the camera or choose a photo',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],

                // Top HUD Stats Pill
                Positioned(
                  left: 10,
                  top: 10,
                  right: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            const CircleAvatar(radius: 3, backgroundColor: _emerald),
                            const SizedBox(width: 5),
                            Text(
                              '${camera != null ? 'LIVE' : 'PHOTO'} | ${camera != null ? (_hasLiveResult ? _liveApples.length : '…') : ((_prediction?['apples'] as List?)?.length ?? 0)} apple(s) found',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('APPLE SCAN', style: TextStyle(color: Colors.white70, fontSize: 9.5, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),

                // Bottom Optical Metadata Bar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    color: Colors.black.withValues(alpha: 0.75),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Live camera preview', style: TextStyle(color: Colors.white70, fontSize: 9, fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                        Text('Fresh Grade AI', style: TextStyle(color: Color(0xFF10B981), fontSize: 9, fontFamily: 'monospace', fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  // 3 Mobile Control Buttons
  Widget _buildActionButtons(CameraController? camera) => Row(
        children: [
          // Live Cam Toggle Button
          Expanded(
            flex: 3,
            child: OutlinedButton.icon(
              onPressed: (_startingCamera || _predicting || _capturing)
                  ? null
                  : (camera == null ? _startCamera : _stopCamera),
              icon: Icon(camera == null ? Icons.videocam_outlined : Icons.stop_circle_outlined, size: 16),
              label: Text(
                _startingCamera ? 'Starting' : (camera == null ? 'Live Cam' : 'Stop'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: _cardBg,
                foregroundColor: _forestDark,
                side: const BorderSide(color: _border),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Capture & Predict Main CTA
          Expanded(
            flex: 4,
            child: FilledButton.icon(
              onPressed: (_predicting || _capturing || camera == null) ? null : _captureAndPredict,
              icon: const Icon(Icons.center_focus_strong_rounded, size: 16),
              label: const Text(
                'Capture & Predict',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _forest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Gallery Pick Button
          Container(
            decoration: BoxDecoration(
              color: _cardBg,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IconButton(
              onPressed: (_predicting || _capturing || _startingCamera) ? null : _pickGallery,
              icon: const Icon(Icons.photo_library_outlined, size: 18, color: _forestDark),
              tooltip: 'From Gallery',
            ),
          ),
        ],
      );

  // Apple Quality Results (Grade A+, B+, C+)
  Widget _buildBatchSummary() {
    final summary = _prediction?['summary'] is Map ? Map<String, dynamic>.from(_prediction!['summary'] as Map) : <String, dynamic>{};
    final fresh = summary['fresh'] ?? 0;
    final neutral = summary['neutral'] ?? 0;
    final rotten = summary['rotten'] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Apple Quality Results',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _forestDark),
            ),
            Text(
              '${fresh + neutral + rotten} APPLE(S) CHECKED',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _forest),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _metricCard('GRADE A+', 'FRESH', '$fresh', 'Looks fresh', const Color(0xFF059669))),
            const SizedBox(width: 8),
            Expanded(child: _metricCard('GRADE B+', 'NEUTRAL', '$neutral', 'Check for damage', const Color(0xFFD97706))),
            const SizedBox(width: 8),
            Expanded(child: _metricCard('GRADE C+', 'ROTTEN', '$rotten', 'Looks rotten', const Color(0xFFDC2626))),
          ],
        ),
      ],
    );
  }

  Widget _metricCard(String grade, String status, String count, String subtext, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(grade, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color)),
                CircleAvatar(radius: 2.5, backgroundColor: color),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(count, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _forestDark)),
                const SizedBox(width: 5),
                Text(status, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color)),
              ],
            ),
            const SizedBox(height: 4),
            Text(subtext, style: const TextStyle(fontSize: 8.5, color: _textMuted)),
          ],
        ),
      );

  // Apple Details List
  Widget _buildSpecimenDiagnostics() {
    final raw = _prediction?['apples'];
    final apples = raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

    // Only show results returned by the backend. Never display sample apples.
    final displayApples = apples;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Apple Details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _forestDark)),
            Text('Quality Check', style: TextStyle(fontSize: 10, color: _textMuted, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 8),
        if (displayApples.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No apple results yet. Take or upload a photo to start.',
                style: TextStyle(fontSize: 11, color: _textMuted)),
          ),
        for (final apple in displayApples) ...[
          _specimenCard(apple),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  // Specimen Detail Card
  Widget _specimenCard(Map<String, dynamic> apple) {
    final grade = (apple['grade'] ?? '').toString();
    final color = _gradeColor(grade);
    final probs = apple['class_probabilities'];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: ID + Badge
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.apple_rounded, color: color, size: 22),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Apple #${apple['apple_id'] ?? '?'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: _forestDark)),
                        const SizedBox(width: 6),
                        Text('Quality result', style: const TextStyle(fontSize: 9.5, color: _textMuted)),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _quality(grade),
                      style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(grade == 'A+' ? Icons.check_circle_outline : Icons.warning_amber_rounded, size: 12, color: color),
                    const SizedBox(width: 4),
                    Text('$grade ${_quality(grade).split(' ').first}', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 10.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Confidence Pill Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('GRADE CONFIDENCE', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: _textMuted)),
                      const SizedBox(height: 2),
                      Text(_percent(apple['quality_confidence'] ?? 0), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _forestDark)),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('APPLE DETECTION', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: _textMuted)),
                      const SizedBox(height: 2),
                      Text(_percent(apple['detection_confidence'] ?? 0), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF059669))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Morphological Notes
          if (apple['quality_explanation'] != null)
            Text(
              '${apple['quality_explanation']}',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569), height: 1.35),
            ),
          const SizedBox(height: 8),

          // Probability Breakdown Sliders
          if (probs is Map) ...[
            _probProgress('A+ - FRESH', probs['A+'], const Color(0xFF059669)),
            const SizedBox(height: 5),
            _probProgress('B+ - NEEDS CHECKING', probs['B+'], const Color(0xFFD97706)),
            const SizedBox(height: 5),
            _probProgress('C+ - ROTTEN', probs['C+'], const Color(0xFFDC2626)),
          ],
        ],
      ),
    );
  }

  Widget _probProgress(String label, dynamic value, Color color) {
    final pct = _probValue(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: _textMuted)),
            Text('${(pct * 100).toStringAsFixed(1)}%', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 3.5,
            backgroundColor: const Color(0xFFE2E8F0),
            color: color,
          ),
        ),
      ],
    );
  }

  // Expandable Standards Accordion
  Widget _buildReferenceStandardsAccordion() => Container(
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Theme(
          data: ThemeData(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: _standardsExpanded,
            onExpansionChanged: (val) => setState(() => _standardsExpanded = val),
            leading: const Icon(Icons.fact_check_outlined, color: _forest, size: 20),
            title: const Text('What do the grades mean?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _forestDark)),
            subtitle: const Text('Simple guide to apple quality', style: TextStyle(fontSize: 9.5, color: _textMuted)),
            childrenPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            children: const [
              Text(
                '• A+ Fresh: The apple looks fresh and in good condition.\n• B+ Neutral: The apple may have bruises or marks. Check it before using.\n• C+ Rotten: The apple looks spoiled or rotten. Do not eat it.',
                style: TextStyle(fontSize: 10.5, color: Color(0xFF475569), height: 1.4),
              ),
            ],
          ),
        ),
      );

  // Show history status only when the backend confirms a saved prediction.
  Widget _buildAuditSyncBadge() {
    final saved = _prediction?['history_saved'] == true;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _forestDark, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(saved ? Icons.check_circle_outline : Icons.info_outline,
            color: _emerald, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(
          _prediction == null
              ? 'Your results will appear after scanning an apple.'
              : saved
                  ? 'Your apple results were saved to history.'
                  : 'Scan finished. History save not confirmed.',
          style: const TextStyle(color: Colors.white, fontSize: 11.5),
        )),
      ]),
    );
  }

  Widget _buildBottomTelemetry() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 4),
    child: Text('Tip: Use a clear, well-lit photo of an apple.',
        style: TextStyle(fontSize: 10, color: _textMuted)),
  );

  Widget _buildErrorBanner(String message) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 16, color: Color(0xFFDC2626)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

// Bounding Box Painter on Mobile Live Feed
class _AppleBoxesPainter extends CustomPainter {
  final List<Map<String, dynamic>> apples;
  final int imageWidth;
  final int imageHeight;
  _AppleBoxesPainter(this.apples, this.imageWidth, this.imageHeight);

  @override
  void paint(Canvas canvas, Size size) {
    if (imageWidth <= 0 || imageHeight <= 0) return;
    final scale = (size.width / imageWidth) < (size.height / imageHeight)
        ? size.width / imageWidth
        : size.height / imageHeight;
    final dx = (size.width - imageWidth * scale) / 2;
    final dy = (size.height - imageHeight * scale) / 2;

    final paintBox = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final apple in apples) {
      final raw = apple['bounding_box'];
      if (raw is! Map) continue;
      double val(String key) => (raw[key] as num?)?.toDouble() ?? 0;
      final rect = Rect.fromLTRB(
        dx + val('x1') * scale,
        dy + val('y1') * scale,
        dx + val('x2') * scale,
        dy + val('y2') * scale,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)), paintBox);
    }
  }

  @override
  bool shouldRepaint(covariant _AppleBoxesPainter oldDelegate) => true;
}
