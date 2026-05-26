import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'detection.dart';
import 'detector_service.dart';
import 'overlay_painter.dart';

class CameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  final DetectorService detector;
  final FlutterTts tts;

  const CameraScreen({
    super.key,
    required this.cameras,
    required this.detector,
    required this.tts,
  });

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<Detection> _detections = [];
  bool _isProcessing = false;
  bool _isMuted = false;
  bool _isPaused = false;
  bool _isStarting = false;
  bool _isStreaming = false;
  int _cameraIndex = 0;
  String? _error;

  final Set<String> _important = {
    'person',
    'car',
    'dog',
    'cat',
    'motorcycle',
    'bicycle',
    'bus',
    'truck',
    'bird',
    'horse',
    'sheep',
    'cow',
    'traffic light',
    'stop sign',
    'cell phone',
    'laptop',
    'chair',
    'cup',
    'bottle',
    'book',
  };

  final Set<String> _spokenNow = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  Future<void> _startCamera() async {
    if (_isStarting) return;
    _isStarting = true;

    try {
      await _stopCamera();

      if (widget.cameras.isEmpty) {
        throw StateError('No cameras available on this device.');
      }

      final description = widget.cameras[_cameraIndex];
      final controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );

      _controller = controller;
      await controller.initialize();

      if (!mounted) return;
      setState(() => _error = null);

      await controller.startImageStream((image) {
        unawaited(_processFrame(image));
      });
      _isStreaming = true;

      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      _isStarting = false;
    }
  }

  Future<void> _stopCamera() async {
    final controller = _controller;
    _controller = null;
    _isStreaming = false;

    if (controller == null) return;

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}

    try {
      await controller.dispose();
    } catch (_) {}
  }

  Future<void> _processFrame(CameraImage image) async {
    if (_isPaused || _isProcessing || !_isStreaming) {
      return;
    }

    _isProcessing = true;

    try {
      final controller = _controller;

      if (controller == null ||
          !controller.value.isInitialized) {
        return;
      }

      final size =
          controller.value.previewSize;

      if (size == null) return;

      final detections =
      await widget.detector.detect(
        image,
        size.width.toInt(),
        size.height.toInt(),
      );

      if (!mounted) return;

      _updateDetections(detections);
    } catch (e) {
      debugPrint('Frame error: $e');
    } finally {
      _isProcessing = false;
    }
  }

  void _updateDetections(List<Detection> detections) {
    final important = detections
        .where((d) => _important.contains(d.className))
        .toList();
    final currentNames = important.map((d) => d.className).toSet();

    if (!_isMuted) {
      for (final name in currentNames) {
        if (!_spokenNow.contains(name)) {
          widget.tts.speak(name);
          _spokenNow.add(name);
        }
      }
    }

    _spokenNow.removeWhere((name) => !currentNames.contains(name));

    setState(() => _detections = detections);
  }

  void _flipCamera() {
    if (widget.cameras.length < 2) return;
    _cameraIndex = (_cameraIndex + 1) % widget.cameras.length;
    _startCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_controller == null) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_stopCamera());
    } else if (state == AppLifecycleState.resumed) {
      _startCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.tts.stop();
    unawaited(_stopCamera());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error: $_error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 16),
            ),
          ),
        ),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    final previewSize = controller.value.previewSize;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final screenSize = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraPreview(controller),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: OverlayPainter(
                          detections: _detections,
                          imageSize: previewSize ?? screenSize,
                          screenSize: screenSize,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          widget.detector.debugInfo,
                          style: const TextStyle(
                            color: Colors.yellow,
                            fontSize: 12,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 100,
                      left: 16,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Objects: ${_detections.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                    if (_spokenNow.isNotEmpty)
                      Positioned(
                        bottom: 140,
                        left: 16,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Speaking: ${_spokenNow.join(", ")}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      bottom: 24,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.cameras.length > 1)
                            IconButton(
                              icon: const Icon(
                                Icons.flip_camera_android,
                                color: Colors.white,
                                size: 32,
                              ),
                              onPressed: _flipCamera,
                            ),
                          const SizedBox(width: 20),
                          IconButton(
                            icon: Icon(
                              _isMuted ? Icons.volume_off : Icons.volume_up,
                              color: Colors.white,
                              size: 32,
                            ),
                            onPressed: () {
                              setState(() {
                                _isMuted = !_isMuted;
                                if (_isMuted) {
                                  widget.tts.stop();
                                }
                              });
                            },
                          ),
                          const SizedBox(width: 20),
                          IconButton(
                            icon: Icon(
                              _isPaused ? Icons.play_arrow : Icons.pause,
                              color: Colors.white,
                              size: 32,
                            ),
                            onPressed: () => setState(() => _isPaused = !_isPaused),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
