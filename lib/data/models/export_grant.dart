class ExportGrant {
  final bool allowed;
  final String reason;
  const ExportGrant({this.allowed = true, this.reason = ''});
}
class QuotaState {
  final int remaining;
  final bool isPro;
  const QuotaState({this.remaining = 2, this.isPro = false});
}
