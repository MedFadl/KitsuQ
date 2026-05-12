import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../APIServices/manga_service.dart';
import 'manga_reader_page.dart';

/// Manga details page showing chapters from MangaDex.
/// Allows reading and downloading individual chapters.
class MangaDetailsPage extends StatefulWidget {
  final MangaSearchResult manga;

  const MangaDetailsPage({super.key, required this.manga});

  @override
  State<MangaDetailsPage> createState() => _MangaDetailsPageState();
}

class _MangaDetailsPageState extends State<MangaDetailsPage> {
  List<MangaChapter> _chapters = [];
  bool _isLoading = true;
  String? _errorMessage;
  bool _isDescriptionExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadChapters();
  }

  Future<void> _loadChapters() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final chapters = await MangaService.fetchChapterList(widget.manga.id);
      setState(() {
        _chapters = chapters;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load chapters: $e';
      });
    }
  }

  Future<void> _downloadChapter(MangaChapter chapter, int index) async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Downloading ${chapter.displayTitle}...'),
          backgroundColor: const Color(0xFF3498DB),
          duration: const Duration(seconds: 1),
        ),
      );

      final pages = await MangaService.fetchChapterPages(chapter.id);
      final dir = await getApplicationDocumentsDirectory();
      final safeTitle = widget.manga.title.replaceAll(RegExp(r'[^\w\s-]'), '');
      final downloadDir = Directory(
          '${dir.path}/KitsuQ/Manga/$safeTitle/Ch_${chapter.chapter}');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }

      final dio = Dio();
      for (int i = 0; i < pages.length; i++) {
        final ext = pages[i].split('.').last.split('?').first;
        final filePath = '${downloadDir.path}/page_${(i + 1).toString().padLeft(3, '0')}.$ext';
        await dio.download(pages[i], filePath);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded: ${chapter.displayTitle}'),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff151515),
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(),
          _buildInfoSection(),
          _buildChaptersList(),
        ],
      ),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      backgroundColor: const Color(0xff1a1a1a),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.manga.coverUrl != null)
              CachedNetworkImage(
                imageUrl: widget.manga.coverUrl!,
                fit: BoxFit.cover,
              ),
            // Gradient overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withAlpha(180),
                    const Color(0xff151515),
                  ],
                  stops: const [0.0, 0.7, 1.0],
                ),
              ),
            ),
            // Blur overlay
            ClipRRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(color: Colors.black.withAlpha(50)),
              ),
            ),
            // Cover image centered
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: widget.manga.coverUrl != null
                      ? CachedNetworkImage(
                          imageUrl: widget.manga.coverUrl!.replaceAll('.256.jpg', '.512.jpg'),
                          width: 140,
                          height: 210,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 140,
                          height: 210,
                          color: Colors.grey[800],
                          child: const Icon(Icons.book, color: Colors.white38, size: 48),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSection() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            Text(
              widget.manga.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            // Status and year
            Row(
              children: [
                if (widget.manga.status.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(widget.manga.status).withAlpha(40),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _getStatusColor(widget.manga.status).withAlpha(100)),
                    ),
                    child: Text(
                      widget.manga.status.toUpperCase(),
                      style: TextStyle(
                        color: _getStatusColor(widget.manga.status),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                if (widget.manga.year != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${widget.manga.year}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_chapters.length} chapters',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ),
              ],
            ),
            // Tags
            if (widget.manga.tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: widget.manga.tags.map((tag) {
                  return Chip(
                    label: Text(
                      tag,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    backgroundColor: Colors.white.withAlpha(15),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  );
                }).toList(),
              ),
            ],
            // Description
            if (widget.manga.description.isNotEmpty) ...[
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => setState(() => _isDescriptionExpanded = !_isDescriptionExpanded),
                child: AnimatedCrossFade(
                  firstChild: Text(
                    widget.manga.description,
                    style: const TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  secondChild: Text(
                    widget.manga.description,
                    style: const TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
                  ),
                  crossFadeState: _isDescriptionExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 200),
                ),
              ),
            ],
            const SizedBox(height: 24),
            // Chapters header
            Row(
              children: [
                const Icon(Icons.library_books, color: Color(0xFFFF6B9D), size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Chapters',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildChaptersList() {
    if (_isLoading) {
      return const SliverFillRemaining(
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFFF6B9D)),
        ),
      );
    }

    if (_errorMessage != null) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 48),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.white54),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadChapters,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF6B9D),
                ),
                child: const Text('Retry', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (_chapters.isEmpty) {
      return const SliverFillRemaining(
        child: Center(
          child: Text(
            'No English chapters available',
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final chapter = _chapters[index];
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withAlpha(10)),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: Text(
                chapter.displayTitle.isNotEmpty ? chapter.displayTitle : 'Chapter ${index + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: chapter.scanlationGroup.isNotEmpty
                  ? Text(
                      chapter.scanlationGroup,
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
                    )
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (chapter.pages > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        '${chapter.pages}p',
                        style: const TextStyle(color: Colors.white30, fontSize: 11),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.download_rounded, color: Colors.white30, size: 20),
                    onPressed: () => _downloadChapter(chapter, index),
                    tooltip: 'Download',
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white24, size: 20),
                ],
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MangaReaderPage(
                      chapter: chapter,
                      allChapters: _chapters,
                      mangaTitle: widget.manga.title,
                      chapterIndex: index,
                    ),
                  ),
                );
              },
            ),
          );
        },
        childCount: _chapters.length,
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'ongoing':
        return const Color(0xFF2ECC71);
      case 'completed':
        return const Color(0xFF3498DB);
      case 'hiatus':
        return const Color(0xFFF39C12);
      case 'cancelled':
        return Colors.redAccent;
      default:
        return Colors.grey;
    }
  }
}
