import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../../core/config/app_config.dart';
import '../../data/models/export_grant.dart';
import '../../data/repositories/quota_repository.dart';

enum ExportOutcome { success, paywall, failed }

class ExportResult {
  final ExportOutcome outcome;
  final String? outputPath;
  final ExportGrant? grant;
  final String? message;
  const ExportResult(this.outcome, {this.outputPath, this.grant, this.message});
}

/// Flow: ask server for a grant -> render (watermark if required) ->
/// confirm on success / refund on failure. One unit is only spent for a
/// finished export.
class ExportService {
  final QuotaRepository _quota;
  ExportService(this._quota);

  /// [inputPath] is the already-composited timeline render (or a single clip).
  /// In the full app the timeline engine produces this file; the watermark
  /// pass below is the last step so it cannot be edited out in the timeline.
  Future<ExportResult> export({
    required String projectId,
    required String inputPath,
    int height = 1080,
    int fps = 30,
    void Function(double progress)? onProgress,
  }) async {
    final grant = await _quota.requestExport(projectId: projectId);
    if (!grant.allowed) {
      return ExportResult(ExportOutcome.paywall, grant: grant);
    }

    final outDir = await getTemporaryDirectory();
    final outPath =
        '${outDir.path}/export_${DateTime.now().millisecondsSinceEpoch}.mp4';

    try {
      final cmd = await _buildCommand(
        input: inputPath,
        output: outPath,
        watermark: grant.watermark,
        height: height,
        fps: fps,
      );
      final session = await FFmpegKit.execute(cmd);
      final code = await session.getReturnCode();

      if (!ReturnCode.isSuccess(code) || !File(outPath).existsSync()) {
        throw Exception(await session.getFailStackTrace() ?? 'FFmpeg failed');
      }
      await _quota.completeExport(grant.exportId!, outPath);
      onProgress?.call(1);
      return ExportResult(ExportOutcome.success, outputPath: outPath, grant: grant);
    } catch (e) {
      if (grant.exportId != null) await _quota.refundExport(grant.exportId!);
      return ExportResult(ExportOutcome.failed, message: e.toString());
    }
  }

  Future<String> _buildCommand({
    required String input,
    required String output,
    required bool watermark,
    required int height,
    required int fps,
  }) async {
    final scale = 'scale=-2:$height,fps=$fps';
    final common =
        '-c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart';

    if (!watermark) {
      return '-y -i "$input" -vf "$scale" $common "$output"';
    }

    // Subtle bottom-right watermark: ~3.2% of frame height, 55% opacity,
    // soft shadow for legibility on bright footage, 3% margin from edges.
    final font = await _fontFile();
    final text = AppConfig.watermarkText.replaceAll("'", r"\'");
    final draw = "drawtext=fontfile='$font':text='$text'"
        ':fontsize=h*0.032:fontcolor=white@0.55'
        ':shadowcolor=black@0.45:shadowx=1:shadowy=1'
        ':x=w-tw-w*0.03:y=h-th-h*0.03';
    return '-y -i "$input" -vf "$scale,$draw" $common "$output"';
  }

  Future<String> _fontFile() async {
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/watermark.ttf');
    if (!f.existsSync()) {
      final data = await rootBundle.load('assets/fonts/watermark.ttf');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
    return f.path;
  }
}
