import '../models/template.dart';
class TemplateRepository {
  final dynamic client;
  static const int pageSize = 10;
  TemplateRepository([this.client]);
  Future<List<VideoTemplate>> fetchFeed({int page = 0, dynamic sort, String? query, String? tag}) async => [];
}
