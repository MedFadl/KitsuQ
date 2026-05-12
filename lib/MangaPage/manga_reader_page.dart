import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../APIServices/manga_service.dart';

/// Manga reader page for viewing chapter pages.
/// Supports vertical scroll and horizontal page-flip reading modes.
class MangaReaderPage extends StatefulWidget {
  final MangaChapter chapter;
  final List<MangaChapter> allChapters;
  final String mangaTitle;
  final int chapterIndex;

  const MangaReaderPage({
    super.key,
    required this.chapter,
    required this.allChapters,
    required this.mangaTitle,
    required this.chapterIndex,
  });

  @override
  State<MangaReaderPage> createState() => _MangaReaderPageState();
}

class _MangaReaderPageState extends State<MangaReaderPage> {
  List<String> _pageUrls = [];
  bool _isLoading = true;
  String? _errorMessage;
  bool _showControls = true;
  bool _isVerticalMode = true;
  int _currentPage = 0;
  final PageController _pageController = PageController();
  final ScrollController _scrollController = ScrollController();
  bool _isDownloading = false;
  double _downloadProgress = 0;
  late MangaChapter _currentChapter;
  late int _currentChapterIndex;

  @override
  void initState() {
    super.initState();
    _currentChapter = widget.chapter;
    _currentChapterIndex = widget.chapterIndex;
    _loadChapterPages();
  }

  Future<void> _loadChapterPages() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 0;
    });

    try {
      final pages = await MangaService.fetchChapterPages(_currentChapter.id);
      setState(() {
        _pageUrls = pages;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load pages: $e';
      });
    }
  }

  void _goToNextChapter() {
    if (_currentChapterIndex < widget.allChapters.length - 1) {
      setState(() {
        _currentChapterIndex++;
        _currentChapter = widget.allChapters[_currentChapterIndex];
      });
      _loadChapterPages();
    }
  }

  void _goToPreviousChapter() {
    if (_currentChapterIndex > 0) {
      setState(() {
        _currentChapterIndex--;
        _currentChapter = widget.allChapters[_currentChapterIndex];
      });
      _loadChapterPages();
    }
  }

  Future<void> _downloadChapter() async {
    if (_pageUrls.isEmpty) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
    });

    try {
      final dir = await getApplicationDocumentsDirectory();
      final safeTitle = widget.mangaTitle.replaceAll(RegExp(r'[^\w\s-]'), '');
      final downloadDir = Directory(
          '${dir.path}/KitsuQ/Manga/$safeTitle/Ch_${_currentChapter.chapter}');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }

      final dio = Dio();
      for (int i = 0; i < _pageUrls.length; i++) {
        final ext = _pageUrls[i].split('.').last.split('?').first;
        final filePath = '${downloadDir.path}/page_${(i + 1).toString().padLeft(3, '0')}.$ext';

        await dio.download(_pageUrls[i], filePath);

        setState(() {
          _downloadProgress = (i + 1) / _pageUrls.length;
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Downloaded: ${widget.mangaTitle} - Ch. ${_currentChapter.chapter}'),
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
    _pageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          children: [
            _buildReaderBody(),
            // Top bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              top: _showControls ? 0 : -120,
              left: 0,
              right: 0,
              child: _buildTopBar(),
            ),
            // Bottom bar
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              bottom: _showControls ? 0 : -100,
              left: 0,
              right: 0,
              child: _buildBottomBar(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReaderBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFFFF6B9D)),
            SizedBox(height: 16),
            Text(
              'Loading pages...',
              style: TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 64),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.white54),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              onPressed: _loadChapterPages,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF6B9D),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (_pageUrls.isEmpty) {
      return const Center(
        child: Text(
          'No pages found for this chapter',
          style: TextStyle(color: Colors.white54),
        ),
      );
    }

    if (_isVerticalMode) {
      return _buildVerticalReader();
    } else {
      return _buildHorizontalReader();
    }
  }

  Widget _buildVerticalReader() {
    return ListView.builder(
      controller: _scrollController,
      itemCount: _pageUrls.length,
      itemBuilder: (context, index) {
        return CachedNetworkImage(
          imageUrl: _pageUrls[index],
          width: double.infinity,
          fit: BoxFit.fitWidth,
          placeholder: (context, url) => Container(
            height: 400,
            color: const Color(0xff1a1a1a),
            child: const Center(
              child: CircularProgressIndicator(
                color: Color(0xFFFF6B9D),
                strokeWidth: 2,
              ),
            ),
          ),
          errorWidget: (context, url, error) => Container(
            height: 400,
            color: const Color(0xff1a1a1a),
            child: const Center(
              child: Icon(Icons.broken_image, color: Colors.white38, size: 48),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHorizontalReader() {
    return PageView.builder(
      controller: _pageController,
      itemCount: _pageUrls.length,
      onPageChanged: (page) => setState(() => _currentPage = page),
      itemBuilder: (context, index) {
        return InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: Center(
            child: CachedNetworkImage(
              imageUrl: _pageUrls[index],
              fit: BoxFit.contain,
              placeholder: (context, url) => const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFFFF6B9D),
                  strokeWidth: 2,
                ),
              ),
              errorWidget: (context, url, error) => const Center(
                child: Icon(Icons.broken_image, color: Colors.white38, size: 48),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 8,
            right: 8,
            bottom: 8,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(150),
            border: const Border(bottom: BorderSide(color: Colors.white10)),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.mangaTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _currentChapter.displayTitle,
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
              // Reading mode toggle
              IconButton(
                icon: Icon(
                  _isVerticalMode ? Icons.swap_horiz : Icons.swap_vert,
                  color: Colors.white70,
                  size: 22,
                ),
                onPressed: () => setState(() => _isVerticalMode = !_isVerticalMode),
                tooltip: _isVerticalMode ? 'Horizontal mode' : 'Vertical mode',
              ),
              // Download
              IconButton(
                icon: _isDownloading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          value: _downloadProgress > 0 ? _downloadProgress : null,
                          strokeWidth: 2,
                          color: const Color(0xFFFF6B9D),
                        ),
                      )
                    : const Icon(Icons.download_rounded, color: Colors.white70, size: 22),
                onPressed: _isDownloading ? null : _downloadChapter,
                tooltip: 'Download chapter',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).padding.bottom + 8,
            left: 16,
            right: 16,
            top: 12,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(150),
            border: const Border(top: BorderSide(color: Colors.white10)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Previous chapter
              TextButton.icon(
                icon: const Icon(Icons.skip_previous_rounded, size: 20),
                label: const Text('Prev'),
                onPressed: _currentChapterIndex > 0 ? _goToPreviousChapter : null,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  disabledForegroundColor: Colors.white24,
                ),
              ),
              // Page indicator
              if (!_isVerticalMode && _pageUrls.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(20),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_currentPage + 1} / ${_pageUrls.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              if (_isVerticalMode && _pageUrls.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(20),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_pageUrls.length} pages',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                ),
              // Next chapter
              TextButton.icon(
                icon: const Text('Next'),
                label: const Icon(Icons.skip_next_rounded, size: 20),
                onPressed: _currentChapterIndex < widget.allChapters.length - 1
                    ? _goToNextChapter
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  disabledForegroundColor: Colors.white24,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
