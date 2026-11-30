import '../models/template.dart';
class TemplateRepository {
  final dynamic client;
  static const int pageSize = 10;
  TemplateRepository([this.client]);
  Future<List<VideoTemplate>> fetchFeed({int offset = 0, String? category, String? query}) async => [];
}
