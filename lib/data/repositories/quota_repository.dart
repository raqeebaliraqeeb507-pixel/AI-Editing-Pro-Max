import '../models/export_grant.dart';
class QuotaRepository {
  final dynamic client;
  QuotaRepository([this.client]);
  Future<QuotaState> fetchQuota() async => const QuotaState();
}
