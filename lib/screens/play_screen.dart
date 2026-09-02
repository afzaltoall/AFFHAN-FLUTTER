import 'package:flutter/material.dart';
import '../models/video.dart';
import '../services/api_service.dart';
import '../theme.dart';
import 'video_player_screen.dart';

class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key});

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  final ApiService _api = ApiService();
  final ScrollController _scrollController = ScrollController();
  
  final List<Video> _videos = [];
  bool _loading = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchVideos();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200 &&
        !_loading &&
        _hasMore) {
      _fetchVideos();
    }
  }

  Future<void> _fetchVideos({bool refresh = false}) async {
    if (_loading) return;
    
    if (refresh) {
      setState(() {
        _page = 1;
        _error = null;
      });
    }

    setState(() { _loading = true; _error = null; });
    try {
      final result = await _api.fetchVideos(page: _page, limit: 12);
      print('DEBUG_UI: Received parsed video count -> ${result.videos.length}');
      if (result.videos.isNotEmpty) {
        print('DEBUG_UI: Model first video id -> ${result.videos.first.id}');
        print('DEBUG_UI: Model first video thumbnailUrl -> ${result.videos.first.thumbnailUrl}');
      }
      setState(() {
        if (refresh) _videos.clear();
        _videos.addAll(result.videos);
        _hasMore = result.hasMore;
        if (result.videos.isNotEmpty) {
          _page++;
        }
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        // If we fail on the first page, we show empty state error. 
        // If we fail on subsequent pages, we show a toast or nothing (handled gracefully).
      });
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        title: const Text('Play', style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: () => _fetchVideos(refresh: true),
        color: AppColors.brandDeep,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_videos.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.brandDeep));
    }
    if (_videos.isEmpty && _error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: AppColors.inkMuted),
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: AppColors.inkMuted)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _fetchVideos(refresh: true),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.brandDeep),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_videos.isEmpty) {
      return const Center(
        child: Text('No videos yet.', style: TextStyle(color: AppColors.inkMuted)),
      );
    }

    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.5625, // 9:16 aspect ratio
      ),
      itemCount: _videos.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _videos.length) {
          return const Center(child: CircularProgressIndicator(color: AppColors.brandDeep));
        }
        final video = _videos[index];
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => VideoPlayerScreen(video: video)),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: AppColors.cardBorder,
                  child: Image.network(
                    video.thumbnailUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (ctx, err, st) {
                      print('DEBUG_IMAGE: Image error for ${video.thumbnailUrl}: $err');
                      return const Icon(Icons.image_not_supported, color: AppColors.inkMuted);
                    },
                  ),
                ),
                // Gradient overlay
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.black.withOpacity(0.7)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.6, 1.0],
                      ),
                    ),
                  ),
                ),
                // Play Icon
                const Center(
                  child: Icon(Icons.play_circle_outline, color: Colors.white70, size: 48),
                ),
                // Title and Views
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.2),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.remove_red_eye, color: Colors.white70, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            '${video.views}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
