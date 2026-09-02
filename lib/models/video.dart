class Video {
  final String id;
  final String title;
  final String thumbnailUrl;
  final String videoUrl;
  final int views;
  final String createdAt;

  Video({
    required this.id,
    required this.title,
    required this.thumbnailUrl,
    required this.videoUrl,
    required this.views,
    required this.createdAt,
  });

  factory Video.fromJson(Map<String, dynamic> json) {
    return Video(
      id: json['id'],
      title: json['title'],
      thumbnailUrl: json['thumbnailUrl'],
      videoUrl: json['videoUrl'],
      views: json['views'],
      createdAt: json['createdAt'],
    );
  }
}

class VideoResult {
  final List<Video> videos;
  final bool hasMore;

  VideoResult({required this.videos, required this.hasMore});
}
