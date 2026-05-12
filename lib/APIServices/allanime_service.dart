import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart';

/// AllAnime API service for searching, fetching episodes, and resolving video links.
/// Mirrors the logic from ani-cli's shell script.
class AllAnimeService {
  static const String _apiBase = 'https://api.allanime.day/api';
  static const String _frontendBase = 'https://allanime.day';
  static const String _referer = 'https://allmanga.to';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/121.0';
  static const String _decryptionSecret = 'Xot36i3lK3:v1';

  /// The hex-substitution cipher used by ani-cli's provider_init to decode provider IDs
  static const Map<String, String> _hexCipher = {
    '79': 'A', '7a': 'B', '7b': 'C', '7c': 'D', '7d': 'E', '7e': 'F',
    '7f': 'G', '70': 'H', '71': 'I', '72': 'J', '73': 'K', '74': 'L',
    '75': 'M', '76': 'N', '77': 'O', '68': 'P', '69': 'Q', '6a': 'R',
    '6b': 'S', '6c': 'T', '6d': 'U', '6e': 'V', '6f': 'W', '60': 'X',
    '61': 'Y', '62': 'Z', '59': 'a', '5a': 'b', '5b': 'c', '5c': 'd',
    '5d': 'e', '5e': 'f', '5f': 'g', '50': 'h', '51': 'i', '52': 'j',
    '53': 'k', '54': 'l', '55': 'm', '56': 'n', '57': 'o', '48': 'p',
    '49': 'q', '4a': 'r', '4b': 's', '4c': 't', '4d': 'u', '4e': 'v',
    '4f': 'w', '40': 'x', '41': 'y', '42': 'z', '08': '0', '09': '1',
    '0a': '2', '0b': '3', '0c': '4', '0d': '5', '0e': '6', '0f': '7',
    '00': '8', '01': '9', '15': '-', '16': '.', '67': '_', '46': '~',
    '02': ':', '17': '/', '07': '?', '1b': '#', '63': '[', '65': ']',
    '78': '@', '19': '!', '1c': '\$', '1e': '&', '10': '(', '11': ')',
    '12': '*', '13': '+', '14': ',', '03': ';', '05': '=', '1d': '%',
  };

  /// Search for anime on AllAnime
  static Future<List<AllAnimeSearchResult>> searchAnime(
    String query, {
    String translationType = 'sub',
  }) async {
    const String searchGql = '''
      query(\$search: SearchInput \$limit: Int \$page: Int \$translationType: VaildTranslationTypeEnumType \$countryOrigin: VaildCountryOriginEnumType) {
        shows(search: \$search limit: \$limit page: \$page translationType: \$translationType countryOrigin: \$countryOrigin) {
          edges {
            _id
            name
            availableEpisodes
            __typename
          }
        }
      }
    ''';

    final body = jsonEncode({
      'variables': {
        'search': {
          'allowAdult': false,
          'allowUnknown': false,
          'query': query,
        },
        'limit': 40,
        'page': 1,
        'translationType': translationType,
        'countryOrigin': 'ALL',
      },
      'query': searchGql,
    });

    final response = await http.post(
      Uri.parse(_apiBase),
      headers: {
        'Content-Type': 'application/json',
        'Referer': _referer,
        'User-Agent': _userAgent,
      },
      body: body,
    );

    if (response.statusCode != 200) {
      throw Exception('AllAnime search failed: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final edges = data['data']?['shows']?['edges'] as List? ?? [];

    return edges.map((e) {
      final availableEpisodes = e['availableEpisodes'] ?? {};
      final episodeCount = availableEpisodes[translationType] ?? 0;
      return AllAnimeSearchResult(
        id: e['_id'] ?? '',
        name: e['name'] ?? 'Unknown',
        episodeCount: episodeCount is int ? episodeCount : int.tryParse(episodeCount.toString()) ?? 0,
      );
    }).where((r) => r.id.isNotEmpty).toList();
  }

  /// Fetch available episodes for an anime
  static Future<List<String>> fetchEpisodeList(
    String showId, {
    String translationType = 'sub',
  }) async {
    const String episodesGql = '''
      query(\$showId: String!) {
        show(_id: \$showId) {
          _id
          availableEpisodesDetail
        }
      }
    ''';

    final body = jsonEncode({
      'variables': {'showId': showId},
      'query': episodesGql,
    });

    final response = await http.post(
      Uri.parse(_apiBase),
      headers: {
        'Content-Type': 'application/json',
        'Referer': _referer,
        'User-Agent': _userAgent,
      },
      body: body,
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch episodes: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final detail = data['data']?['show']?['availableEpisodesDetail'] ?? {};
    final episodes = detail[translationType] as List? ?? [];

    final result = episodes.map((e) => e.toString()).toList();
    result.sort((a, b) {
      final na = double.tryParse(a) ?? 0;
      final nb = double.tryParse(b) ?? 0;
      return na.compareTo(nb);
    });
    return result;
  }

  /// Fetch and decrypt episode video source URLs
  static Future<List<VideoSource>> fetchEpisodeSources(
    String showId,
    String episodeString, {
    String translationType = 'sub',
  }) async {
    const String episodeGql = '''
      query(\$showId: String!, \$translationType: VaildTranslationTypeEnumType!, \$episodeString: String!) {
        episode(showId: \$showId translationType: \$translationType episodeString: \$episodeString) {
          episodeString
          sourceUrls
        }
      }
    ''';

    final body = jsonEncode({
      'variables': {
        'showId': showId,
        'translationType': translationType,
        'episodeString': episodeString,
      },
      'query': episodeGql,
    });

    final response = await http.post(
      Uri.parse(_apiBase),
      headers: {
        'Content-Type': 'application/json',
        'Referer': _referer,
        'User-Agent': _userAgent,
      },
      body: body,
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch episode sources: ${response.statusCode}');
    }

    final data = jsonDecode(response.body);
    final sourceUrls = data['data']?['episode']?['sourceUrls'] as List? ?? [];

    final List<VideoSource> sources = [];

    for (final source in sourceUrls) {
      final sourceUrl = source['sourceUrl'] as String? ?? '';
      final sourceName = source['sourceName'] as String? ?? '';
      final type = source['type'] as String? ?? '';

      if (type == 'tobeparsed' || sourceUrl.isEmpty) {
        // Try to decrypt tobeparsed content
        final tobeparsed = source['tobeparsed'] as String?;
        if (tobeparsed != null && tobeparsed.isNotEmpty) {
          try {
            final decrypted = _decryptTobeparsed(tobeparsed);
            sources.addAll(decrypted);
          } catch (e) {
            // Skip failed decryption
          }
        }
      } else if (sourceUrl.startsWith('--')) {
        // Encoded source URL (remove leading --)
        final decodedUrl = sourceUrl.substring(2);
        sources.add(VideoSource(
          sourceName: sourceName,
          sourceUrl: decodedUrl,
          type: type,
        ));
      } else {
        sources.add(VideoSource(
          sourceName: sourceName,
          sourceUrl: sourceUrl,
          type: type,
        ));
      }
    }

    return sources;
  }

  /// Resolve a source URL to get the actual playable video link
  static Future<List<ResolvedLink>> resolveSourceUrl(String sourcePath) async {
    final url = '$_frontendBase$sourcePath';

    final response = await http.get(
      Uri.parse(url),
      headers: {
        'Referer': _referer,
        'User-Agent': _userAgent,
      },
    );

    if (response.statusCode != 200) {
      return [];
    }

    final body = response.body;
    final List<ResolvedLink> links = [];

    // Try to extract links from JSON response
    try {
      final data = jsonDecode(body);
      if (data is Map) {
        _extractLinksFromJson(data, links);
      }
    } catch (_) {
      // Not JSON, try regex parsing
      _extractLinksFromHtml(body, links);
    }

    return links;
  }

  /// Decrypt AES-256-CTR encrypted "tobeparsed" payload
  static List<VideoSource> _decryptTobeparsed(String tobeparsed) {
    // Derive key from secret
    final keyBytes = sha256.convert(utf8.encode(_decryptionSecret)).bytes;

    // Decode base64 payload
    final payload = base64Decode(tobeparsed);

    if (payload.length < 29) return []; // Need at least 1 + 12 (IV) + 16 (tag minimum)

    // Extract IV: bytes 1-12, convert to hex, append 00000002
    final ivBytes = payload.sublist(1, 13);
    final ivHex = ivBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join('');
    final fullIvHex = '${ivHex}00000002';
    final iv = Uint8List.fromList(
      List.generate(16, (i) => int.parse(fullIvHex.substring(i * 2, i * 2 + 2), radix: 16)),
    );

    // Ciphertext starts at byte 13, ends 16 bytes before the end (MAC tag)
    final ctLen = payload.length - 13 - 16;
    if (ctLen <= 0) return [];
    final ciphertext = Uint8List.fromList(payload.sublist(13, 13 + ctLen));

    // Decrypt with AES-256-CTR
    final key = KeyParameter(Uint8List.fromList(keyBytes));
    final params = ParametersWithIV<KeyParameter>(key, iv);
    final cipher = CTRStreamCipher(AESEngine())..init(false, params);

    final plaintext = cipher.process(ciphertext);
    final plainStr = utf8.decode(plaintext, allowMalformed: true);

    // Parse the decrypted JSON to extract source URLs
    final List<VideoSource> sources = [];
    final regex = RegExp(r'"sourceUrl"\s*:\s*"--([^"]*)".*?"sourceName"\s*:\s*"([^"]*)"');
    for (final match in regex.allMatches(plainStr)) {
      sources.add(VideoSource(
        sourceUrl: match.group(1) ?? '',
        sourceName: match.group(2) ?? '',
        type: 'decrypted',
      ));
    }

    return sources;
  }

  /// Decode provider ID using the hex-substitution cipher from ani-cli
  static String decodeProviderId(String encodedId) {
    final buffer = StringBuffer();
    for (int i = 0; i < encodedId.length - 1; i += 2) {
      final hex = encodedId.substring(i, i + 2).toLowerCase();
      buffer.write(_hexCipher[hex] ?? '');
    }
    return buffer.toString();
  }

  /// Extract video links from JSON response body
  static void _extractLinksFromJson(Map data, List<ResolvedLink> links) {
    // Look for 'links' array with 'link' and 'resolutionStr' fields
    if (data.containsKey('links')) {
      final linksList = data['links'] as List? ?? [];
      for (final l in linksList) {
        final link = l['link'] as String? ?? '';
        final resolution = l['resolutionStr'] as String? ?? '';
        if (link.isNotEmpty) {
          links.add(ResolvedLink(url: link, quality: resolution));
        }
      }
    }
    // Look for hls URL
    if (data.containsKey('hls') && data['hls'] is Map) {
      final hlsUrl = data['hls']['url'] as String? ?? '';
      if (hlsUrl.isNotEmpty) {
        links.add(ResolvedLink(url: hlsUrl, quality: 'auto'));
      }
    }
  }

  /// Extract video links from HTML response body
  static void _extractLinksFromHtml(String body, List<ResolvedLink> links) {
    // Match mp4 URLs
    final mp4Regex = RegExp(r'https?://[^\s"<>]+\.mp4[^\s"<>]*');
    for (final match in mp4Regex.allMatches(body)) {
      links.add(ResolvedLink(url: match.group(0)!, quality: 'mp4'));
    }

    // Match m3u8 URLs
    final m3u8Regex = RegExp(r'https?://[^\s"<>]+\.m3u8[^\s"<>]*');
    for (final match in m3u8Regex.allMatches(body)) {
      links.add(ResolvedLink(url: match.group(0)!, quality: 'm3u8'));
    }
  }

  /// Full pipeline: get playable links for an episode
  static Future<List<ResolvedLink>> getPlayableLinks(
    String showId,
    String episodeString, {
    String translationType = 'sub',
  }) async {
    final sources = await fetchEpisodeSources(
      showId,
      episodeString,
      translationType: translationType,
    );

    final List<ResolvedLink> allLinks = [];

    for (final source in sources) {
      if (source.sourceUrl.isEmpty) continue;

      try {
        // If the sourceUrl starts with '/', it's a relative path to allanime.day
        if (source.sourceUrl.startsWith('/')) {
          final resolved = await resolveSourceUrl(source.sourceUrl);
          for (final link in resolved) {
            allLinks.add(ResolvedLink(
              url: link.url,
              quality: link.quality.isNotEmpty ? link.quality : source.sourceName,
              provider: source.sourceName,
            ));
          }
        } else if (source.sourceUrl.startsWith('http')) {
          allLinks.add(ResolvedLink(
            url: source.sourceUrl,
            quality: 'direct',
            provider: source.sourceName,
          ));
        }
      } catch (e) {
        // Skip failed source resolution
      }
    }

    return allLinks;
  }
}

/// Search result from AllAnime
class AllAnimeSearchResult {
  final String id;
  final String name;
  final int episodeCount;

  AllAnimeSearchResult({
    required this.id,
    required this.name,
    required this.episodeCount,
  });
}

/// Video source URL from the episode query
class VideoSource {
  final String sourceName;
  final String sourceUrl;
  final String type;

  VideoSource({
    required this.sourceName,
    required this.sourceUrl,
    required this.type,
  });
}

/// A resolved, playable video link
class ResolvedLink {
  final String url;
  final String quality;
  final String provider;

  ResolvedLink({
    required this.url,
    this.quality = '',
    this.provider = '',
  });

  @override
  String toString() => '[$provider] $quality: $url';
}
