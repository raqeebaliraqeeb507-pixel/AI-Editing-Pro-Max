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
