import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:chewie/chewie.dart';
import 'package:video_player/video_player.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../APIServices/allanime_service.dart';

/// Video player page for streaming anime episodes.
/// Supports M3U8 and MP4 playback via Chewie + video_player.
class VideoPlayerPage extends StatefulWidget {
  final String animeTitle;
  final String episodeNumber;
  final String allAnimeId;
  final String translationType;

  const VideoPlayerPage({
    super.key,
    required this.animeTitle,
    required this.episodeNumber,
    required this.allAnimeId,
    this.translationType = 'sub',
  });

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _isLoading = true;
  String _statusMessage = 'Fetching sources...';
  String? _errorMessage;
  List<ResolvedLink> _availableLinks = [];
  int _currentLinkIndex = 0;
  bool _isDownloading = false;
  double _downloadProgress = 0;

  @override
  void initState() {
    super.initState();
    _loadVideoSources();
  }

  Future<void> _loadVideoSources() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _statusMessage = 'Searching on AllAnime...';
    });

    try {
      // Search for the anime on AllAnime to get its ID
      final searchResults = await AllAnimeService.searchAnime(
        widget.animeTitle,
        translationType: widget.translationType,
      );

      String? allAnimeShowId;
      if (widget.allAnimeId.isNotEmpty) {
        allAnimeShowId = widget.allAnimeId;
      } else if (searchResults.isNotEmpty) {
        // Try to find the best match
        allAnimeShowId = searchResults.first.id;
        for (final result in searchResults) {
          if (result.name.toLowerCase().contains(widget.animeTitle.toLowerCase())) {
            allAnimeShowId = result.id;
            break;
          }
        }
      }

      if (allAnimeShowId == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Could not find this anime on AllAnime';
        });
        return;
      }

      setState(() => _statusMessage = 'Fetching episode sources...');

      // Get playable links
      final links = await AllAnimeService.getPlayableLinks(
        allAnimeShowId,
        widget.episodeNumber,
        translationType: widget.translationType,
      );

      if (links.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No playable sources found for this episode';
        });
        return;
      }

      _availableLinks = links;
      await _initializePlayer(links.first.url);
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error: $e';
      });
    }
  }

  Future<void> _initializePlayer(String url) async {
    setState(() => _statusMessage = 'Loading video...');

    // Dispose old controllers
    _videoController?.dispose();
    _chewieController?.dispose();

    try {
      _videoController = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: {
          'Referer': 'https://allmanga.to',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/121.0',
        },
      );

      await _videoController!.initialize();

      _chewieController = ChewieController(
        videoPlayerController: _videoController!,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        allowMuting: true,
        showControlsOnInitialize: true,
        materialProgressColors: ChewieProgressColors(
          playedColor: const Color(0xFFFF6B9D),
          handleColor: const Color(0xFFFF6B9D),
          bufferedColor: Colors.white24,
          backgroundColor: Colors.white10,
        ),
        errorBuilder: (context, errorMessage) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.redAccent, size: 42),
                const SizedBox(height: 16),
                Text(
                  'Video playback error',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  errorMessage,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try Next Source'),
                  onPressed: _tryNextSource,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF6B9D),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          );
        },
      );

      setState(() => _isLoading = false);
    } catch (e) {
      // Try next source on failure
      if (_currentLinkIndex < _availableLinks.length - 1) {
        _currentLinkIndex++;
        await _initializePlayer(_availableLinks[_currentLinkIndex].url);
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load video: $e';
        });
      }
    }
  }

  void _tryNextSource() {
    if (_currentLinkIndex < _availableLinks.length - 1) {
      _currentLinkIndex++;
      _initializePlayer(_availableLinks[_currentLinkIndex].url);
    }
  }

  Future<void> _downloadEpisode() async {
    if (_availableLinks.isEmpty) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
    });

    try {
      final dir = await getApplicationDocumentsDirectory();
      final downloadDir = Directory('${dir.path}/KitsuQ/Downloads');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }

      final safeTitle = widget.animeTitle.replaceAll(RegExp(r'[^\w\s-]'), '');
      final fileName = '${safeTitle}_EP${widget.episodeNumber}.mp4';
      final filePath = '${downloadDir.path}/$fileName';

      final dio = Dio();
      await dio.download(
        _availableLinks[_currentLinkIndex].url,
        filePath,
        options: Options(
          headers: {
            'Referer': 'https://allmanga.to',
          },
        ),
        onReceiveProgress: (received, total) {
          if (total > 0) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded: $fileName'),
            backgroundColor: const Color(0xFF2ECC71),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      setState(() => _isDownloading = false);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _chewieController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff151515),
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
            child: AppBar(
              backgroundColor: Colors.black.withAlpha(80),
              elevation: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.animeTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Episode ${widget.episodeNumber}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
              actions: [
                if (_availableLinks.isNotEmpty)
                  IconButton(
                    icon: _isDownloading
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              value: _downloadProgress > 0 ? _downloadProgress : null,
                              strokeWidth: 2,
                              color: const Color(0xFFFF6B9D),
                            ),
                          )
                        : const Icon(Icons.download_rounded, color: Colors.white),
                    onPressed: _isDownloading ? null : _downloadEpisode,
                    tooltip: 'Download Episode',
                  ),
                if (_availableLinks.length > 1)
                  PopupMenuButton<int>(
                    icon: const Icon(Icons.source_rounded, color: Colors.white),
                    color: const Color(0xff2a2a2a),
                    onSelected: (index) {
                      _currentLinkIndex = index;
                      _initializePlayer(_availableLinks[index].url);
                    },
                    itemBuilder: (context) {
                      return List.generate(_availableLinks.length, (index) {
                        final link = _availableLinks[index];
                        return PopupMenuItem(
                          value: index,
                          child: Text(
                            '${link.provider} (${link.quality})',
                            style: TextStyle(
                              color: index == _currentLinkIndex
                                  ? const Color(0xFFFF6B9D)
                                  : Colors.white70,
                              fontWeight: index == _currentLinkIndex
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        );
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 60,
              height: 60,
              child: CircularProgressIndicator(
                color: Color(0xFFFF6B9D),
                strokeWidth: 3,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _statusMessage,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.animeTitle} - EP ${widget.episodeNumber}',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 64),
              const SizedBox(height: 20),
              Text(
                'Failed to Load Episode',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.white54, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
                onPressed: _loadVideoSources,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF6B9D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_chewieController != null) {
      return SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: _videoController!.value.aspectRatio,
                  child: Chewie(controller: _chewieController!),
                ),
              ),
            ),
            // Source info bar
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(10),
                border: Border(top: BorderSide(color: Colors.white10)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.play_circle_fill, color: Color(0xFFFF6B9D), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Source: ${_availableLinks[_currentLinkIndex].provider} (${_availableLinks[_currentLinkIndex].quality})',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_isDownloading)
                    Text(
                      '${(_downloadProgress * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(
                        color: Color(0xFFFF6B9D),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
