class VideoTemplate {
  final String id, title, authorName, thumbUrl;
  final int useCount, slotCount;
  const VideoTemplate({
    required this.id,
    required this.title,
    this.authorName = 'Creator',
    this.thumbUrl = '',
    this.useCount = 0,
    this.slotCount = 1,
  });
}
class TemplateRepository {
  static const int pageSize = 10;
  Future<List<VideoTemplate>> fetchPage({int page = 0, String? category, String? query}) async => [];
}
