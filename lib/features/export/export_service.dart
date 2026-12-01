import 'dart:io';
import '../../data/repositories/quota_repository.dart';

enum ExportOutcome { success, failed, paywall }

class ExportResult {
  final ExportOutcome outcome;
  final String? filePath;
  final String? message;
  const ExportResult(this.outcome, {this.filePath, this.message});
}

Future<String> ensureFontFile() async {
  return '';
}

class ExportService {
  final QuotaRepository quotaRepo;
  ExportService(this.quotaRepo);

  Future<ExportResult> run({
    dynamic project,
    dynamic settings,
    String? watermarkFontPath,
    void Function(double progress, String status)? onProgress,
  }) async {
    onProgress?.call(1.0, 'Done');
    return const ExportResult(ExportOutcome.success, filePath: '');
  }
}
