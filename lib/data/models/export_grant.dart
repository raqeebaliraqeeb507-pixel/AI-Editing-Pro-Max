class ExportGrant {
  final bool allowed;
  final String reason;
  final String? exportId;
  const ExportGrant({this.allowed = true, this.reason = '', this.exportId = 'local_grant'});
}
class QuotaState {
  final int remaining;
  final bool isPro;
  const QuotaState({this.remaining = 2, this.isPro = false});
  bool get isVip => isPro;
  int get totalRemaining => remaining;
  bool get canExport => isPro || remaining > 0;
}
