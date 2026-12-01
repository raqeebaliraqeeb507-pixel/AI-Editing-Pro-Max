import '../models/export_grant.dart';
class QuotaRepository {
  final dynamic client;
  QuotaRepository([this.client]);
  Future<QuotaState> fetchQuota() async => const QuotaState();
  Future<ExportGrant> requestExport({String? projectId, String? kind}) async => const ExportGrant();
  Future<void> completeExport(String? exportId, [String? path]) async {}
  Future<void> refundExport(String? exportId) async {}
}
