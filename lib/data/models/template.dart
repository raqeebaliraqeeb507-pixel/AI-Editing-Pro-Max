class VideoTemplate {
  final String id, title, author, thumbUrl;
  final int uses;
  const VideoTemplate({required this.id, required this.title, required this.author, required this.thumbUrl, this.uses = 0});
}
