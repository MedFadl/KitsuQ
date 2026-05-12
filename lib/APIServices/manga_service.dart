import 'dart:convert';
import 'package:http/http.dart' as http;

/// MangaDex API service for searching, fetching chapters, and reading manga.
/// Uses the free, public MangaDex API v5.
class MangaService {
  static const String _apiBase = 'https://api.mangadex.org';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/121.0';

  /// Search for manga on MangaDex
  static Future<List<MangaSearchResult>> searchManga(String query) async {
    final uri = Uri.parse('$_apiBase/manga').replace(queryParameters: {
      'title': query,
      'limit': '20',
      'includes[]': 'cover_art',
      'contentRating[]': 'safe,suggestive',
      'order[relevance]': 'desc',
    });

    final response = await http.get(uri, headers: {
      'User-Agent': _userAgent,
    });

    if (response.statusCode != 200) {
      throw Exception('MangaDex search failed: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final results = data['data'] as List? ?? [];

    return results.map((manga) {
      final attributes = manga['attributes'] ?? {};
      final title = attributes['title'] ?? {};
      final name = title['en'] ?? title['ja-ro'] ?? title[title.keys.first] ?? 'Unknown';

      // Get cover image
      String? coverFileName;
      final relationships = manga['relationships'] as List? ?? [];
      for (final rel in relationships) {
        if (rel['type'] == 'cover_art') {
          coverFileName = rel['attributes']?['fileName'];
          break;
        }
      }

      final coverUrl = coverFileName != null
          ? 'https://uploads.mangadex.org/covers/${manga['id']}/$coverFileName.256.jpg'
          : null;

      final description = attributes['description']?['en'] ?? '';
      final status = attributes['status'] ?? '';
      final year = attributes['year'];
      final tags = (attributes['tags'] as List? ?? [])
          .map((t) => t['attributes']?['name']?['en'] ?? '')
          .where((t) => t.isNotEmpty)
          .take(5)
          .toList();

      return MangaSearchResult(
        id: manga['id'] ?? '',
        title: name,
        description: description,
        coverUrl: coverUrl,
        status: status,
        year: year,
        tags: tags.cast<String>(),
      );
    }).where((r) => r.id.isNotEmpty).toList();
  }

  /// Fetch chapter list for a manga, sorted by chapter number
  static Future<List<MangaChapter>> fetchChapterList(String mangaId) async {
    final List<MangaChapter> allChapters = [];
    int offset = 0;
    const int limit = 100;
    bool hasMore = true;

    while (hasMore) {
      final uri = Uri.parse('$_apiBase/manga/$mangaId/feed').replace(queryParameters: {
        'translatedLanguage[]': 'en',
        'order[chapter]': 'asc',
        'limit': limit.toString(),
        'offset': offset.toString(),
        'includes[]': 'scanlation_group',
      });

      final response = await http.get(uri, headers: {
        'User-Agent': _userAgent,
      });

      if (response.statusCode != 200) break;

      final data = jsonDecode(response.body);
      final chapters = data['data'] as List? ?? [];
      final total = data['total'] as int? ?? 0;

      for (final ch in chapters) {
        final attributes = ch['attributes'] ?? {};
        final chapterNum = attributes['chapter'] ?? '';
        final title = attributes['title'] ?? '';
        final pages = attributes['pages'] ?? 0;

        // Get scanlation group name
        String groupName = '';
        final relationships = ch['relationships'] as List? ?? [];
        for (final rel in relationships) {
          if (rel['type'] == 'scanlation_group') {
            groupName = rel['attributes']?['name'] ?? '';
            break;
          }
        }

        allChapters.add(MangaChapter(
          id: ch['id'] ?? '',
          chapter: chapterNum.toString(),
          title: title.toString(),
          pages: pages is int ? pages : int.tryParse(pages.toString()) ?? 0,
          scanlationGroup: groupName,
        ));
      }

      offset += limit;
      hasMore = offset < total;
    }

    return allChapters;
  }

  /// Fetch page image URLs for a specific chapter
  static Future<List<String>> fetchChapterPages(String chapterId) async {
    final uri = Uri.parse('$_apiBase/at-home/server/$chapterId');

    final response = await http.get(uri, headers: {
      'User-Agent': _userAgent,
    });

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch chapter pages: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final baseUrl = data['baseUrl'] as String? ?? '';
    final chapterHash = data['chapter']?['hash'] as String? ?? '';
    final pageFiles = data['chapter']?['data'] as List? ?? [];

    return pageFiles
        .map((file) => '$baseUrl/data/$chapterHash/$file')
        .toList()
        .cast<String>();
  }

  /// Fetch data-saver quality page URLs (smaller files for preview/mobile)
  static Future<List<String>> fetchChapterPagesDataSaver(String chapterId) async {
    final uri = Uri.parse('$_apiBase/at-home/server/$chapterId');

    final response = await http.get(uri, headers: {
      'User-Agent': _userAgent,
    });

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch chapter pages: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final baseUrl = data['baseUrl'] as String? ?? '';
    final chapterHash = data['chapter']?['hash'] as String? ?? '';
    final pageFiles = data['chapter']?['dataSaver'] as List? ?? [];

    return pageFiles
        .map((file) => '$baseUrl/data-saver/$chapterHash/$file')
        .toList()
        .cast<String>();
  }
}

/// Search result from MangaDex
class MangaSearchResult {
  final String id;
  final String title;
  final String description;
  final String? coverUrl;
  final String status;
  final int? year;
  final List<String> tags;

  MangaSearchResult({
    required this.id,
    required this.title,
    this.description = '',
    this.coverUrl,
    this.status = '',
    this.year,
    this.tags = const [],
  });
}

/// Manga chapter info
class MangaChapter {
  final String id;
  final String chapter;
  final String title;
  final int pages;
  final String scanlationGroup;

  MangaChapter({
    required this.id,
    required this.chapter,
    this.title = '',
    this.pages = 0,
    this.scanlationGroup = '',
  });

  String get displayTitle {
    final chStr = chapter.isNotEmpty ? 'Ch. $chapter' : '';
    final tStr = title.isNotEmpty ? ' - $title' : '';
    return '$chStr$tStr'.trim();
  }
}
