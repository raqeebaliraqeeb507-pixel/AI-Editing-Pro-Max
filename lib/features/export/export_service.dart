import 'dart:io';
import '../../data/repositories/quota_repository.dart';

enum ExportOutcome { success, failed, paywall }

class ExportGrantInfo {
  final bool watermark;
  const ExportGrantInfo({this.watermark = false});
}

class ExportResult {
  final ExportOutcome outcome;
  final String? filePath;
  final String? outputPath;
  final String? message;
  final ExportGrantInfo? grant;
  const ExportResult(
    this.outcome, {
    this.filePath,
    this.outputPath,
    this.message,
    this.grant = const ExportGrantInfo(),
  });
}

Future<String> ensureFontFile() async {
  return '';
}

class ExportService {
  final QuotaRepository quotaRepo;
  ExportService(this.quotaRepo);

  Future<ExportResult> run({
    String? projectId,
    int? totalMs,
    dynamic project,
    dynamic settings,
    String? watermarkFontPath,
    void Function(double progress)? onProgress,
    dynamic Function(bool watermark, String outputPath)? buildArgs,
  }) async {
    onProgress?.call(1.0);
    return const ExportResult(ExportOutcome.success, filePath: '', outputPath: '');
  }
}
