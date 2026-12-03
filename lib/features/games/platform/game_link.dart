import 'room_code.dart';

/// A link to one game room.
///
/// Today the only form is `egymt://game/<gameType>/<CODE>`. HTTPS App Links can
/// be added later by listing the verified host(s) in [httpsHosts] and the path
/// shape `/g/<gameType>/<CODE>`; nothing else in the app needs to change,
/// because every caller goes through [GameLink.parse] and [GameLink.toUri].
class GameLink {
  final String gameType;
  final String code;

  const GameLink({required this.gameType, required this.code});

  /// Verified HTTPS hosts that may carry game links. Empty until EGYMT owns a
  /// domain with an `assetlinks.json` file.
  static List<String> httpsHosts = const <String>[];

  static final RegExp _gameType = RegExp(r'^[a-z][a-z0-9_]{1,23}$');

  Uri toUri() => Uri(scheme: 'egymt', host: 'game', pathSegments: [gameType, code]);

  @override
  String toString() => toUri().toString();

  /// Link used for sharing. Prefers HTTPS when a host is configured.
  String toShareText() {
    if (httpsHosts.isNotEmpty) {
      return Uri(
        scheme: 'https',
        host: httpsHosts.first,
        pathSegments: ['g', gameType, code],
      ).toString();
    }
    return toString();
  }

  /// Returns the link in [raw], or null when it is not a valid game link.
  static GameLink? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();

    if (scheme == 'egymt') {
      if (uri.host.toLowerCase() != 'game' || segments.length != 2) return null;
      return _build(segments[0], segments[1]);
    }
    if (scheme == 'https' && httpsHosts.contains(uri.host.toLowerCase())) {
      if (segments.length != 3 || segments[0] != 'g') return null;
      return _build(segments[1], segments[2]);
    }
    return null;
  }

  static GameLink? _build(String gameType, String rawCode) {
    final type = gameType.toLowerCase();
    final code = RoomCode.normalize(rawCode);
    if (!_gameType.hasMatch(type) || !RoomCode.isValid(code)) return null;
    return GameLink(gameType: type, code: code);
  }

  @override
  bool operator ==(Object other) =>
      other is GameLink && other.gameType == gameType && other.code == code;

  @override
  int get hashCode => gameType.hashCode ^ (code.hashCode * 31);
}
