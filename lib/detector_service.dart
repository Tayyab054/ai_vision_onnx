import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:onnxruntime/onnxruntime.dart';

import 'detection.dart';

class DetectorService {
  OrtSession? _session;
  List<String> _classes = [];

  String debugInfo = 'Loading...';

  Future<void> loadModel() async {
    final labels = await rootBundle.loadString(
      'assets/models/labels.txt',
    );

    _classes = labels
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final modelData = await rootBundle.load(
      'assets/models/yolov8n.onnx',
    );

    final bytes = modelData.buffer.asUint8List();

    _session = OrtSession.fromBuffer(
      bytes,
      OrtSessionOptions(),
    );

    debugInfo = 'Model loaded';
  }

  Future<List<Detection>> detect(
      CameraImage image,
      int imageWidth,
      int imageHeight,
      ) async {
    try {
      if (_session == null) return [];

      const inputSize = 640;

      final rgb = _convertCameraImage(image);

      final resized = img.copyResize(
        rgb,
        width: inputSize,
        height: inputSize,
      );

      /// CHW tensor
      final input = Float32List(
        3 * inputSize * inputSize,
      );

      int redIndex = 0;
      int greenIndex = inputSize * inputSize;
      int blueIndex = inputSize * inputSize * 2;

      for (int y = 0; y < inputSize; y++) {
        for (int x = 0; x < inputSize; x++) {
          final pixel = resized.getPixel(x, y);

          input[redIndex++] =
              pixel.r / 255.0;

          input[greenIndex++] =
              pixel.g / 255.0;

          input[blueIndex++] =
              pixel.b / 255.0;
        }
      }

      final inputName =
          _session!.inputNames.first;

      final tensor =
      OrtValueTensor.createTensorWithDataList(
        input,
        [1, 3, inputSize, inputSize],
      );

      final outputs = await _session!.runAsync(
        OrtRunOptions(),
        {
          inputName: tensor,
        },
      );

      final dynamic raw =
          outputs?[0]?.value;

      /// FIXED: flatten nested output
      final flattened =
      _flattenOutput(raw);

      debugInfo =
      'Output: ${flattened.length} floats';

      return _parseYOLO(
        flattened,
        imageWidth,
        imageHeight,
      );
    } catch (e) {
      debugInfo = 'Error: $e';
      return [];
    }
  }

  Float32List _flattenOutput(
      dynamic raw) {
    final List<double> result = [];

    void flatten(dynamic item) {
      if (item is List) {
        for (final i in item) {
          flatten(i);
        }
      } else if (item is num) {
        result.add(item.toDouble());
      }
    }

    flatten(raw);

    return Float32List.fromList(
      result,
    );
  }

  List<Detection> _parseYOLO(
      Float32List data,
      int imageWidth,
      int imageHeight,
      ) {
    const numBoxes = 8400;
    const numClasses = 80;
    const threshold = 0.35;

    final detections =
    <Detection>[];

    final scaleX =
        imageWidth / 640.0;
    final scaleY =
        imageHeight / 640.0;

    for (int i = 0;
    i < numBoxes;
    i++) {
      final cx = data[i];
      final cy =
      data[i + numBoxes];
      final w =
      data[i + numBoxes * 2];
      final h =
      data[i + numBoxes * 3];

      double maxScore = 0;
      int classId = 0;

      for (int c = 0;
      c < numClasses;
      c++) {
        final score =
        data[i +
            numBoxes *
                (c + 4)];

        if (score > maxScore) {
          maxScore = score;
          classId = c;
        }
      }

      if (maxScore <
          threshold) continue;

      final x1 =
          (cx - w / 2) * scaleX;
      final y1 =
          (cy - h / 2) * scaleY;
      final x2 =
          (cx + w / 2) * scaleX;
      final y2 =
          (cy + h / 2) * scaleY;

      detections.add(
        Detection(
          x1: x1,
          y1: y1,
          x2: x2,
          y2: y2,
          classId: classId,
          className:
          classId <
              _classes.length
              ? _classes[classId]
              : 'unknown',
          score: maxScore,
        ),
      );
    }

    return detections;
  }

  img.Image _convertCameraImage(
      CameraImage image,
      ) {
    final width = image.width;
    final height = image.height;

    final out = img.Image(
      width: width,
      height: height,
    );

    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final uvRowStride =
        uPlane.bytesPerRow;

    final uvPixelStride =
        uPlane.bytesPerPixel ?? 1;

    for (int y = 0;
    y < height;
    y++) {
      for (int x = 0;
      x < width;
      x++) {
        final uvIndex =
            uvPixelStride *
                (x ~/ 2) +
                uvRowStride *
                    (y ~/ 2);

        final index =
            y *
                yPlane
                    .bytesPerRow +
                x;

        final yp =
        yPlane.bytes[index];

        final up =
            uPlane.bytes[
            uvIndex] -
                128;

        final vp =
            vPlane.bytes[
            uvIndex] -
                128;

        int r = (yp +
            vp * 1.402)
            .round();

        int g = (yp -
            up * 0.344136 -
            vp * 0.714136)
            .round();

        int b = (yp +
            up * 1.772)
            .round();

        r = r.clamp(0, 255);
        g = g.clamp(0, 255);
        b = b.clamp(0, 255);

        out.setPixelRgb(
          x,
          y,
          r,
          g,
          b,
        );
      }
    }

    return out;
  }
}