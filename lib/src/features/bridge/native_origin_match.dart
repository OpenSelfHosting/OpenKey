/// Pure URL / origin matching for autofill and native-messaging fill.
///
/// Port-aware: `https://example.com:8443` never matches `:443`.
/// Hostname relatedness allows `app.example.com` ↔ `example.com`.
/// When title / notes / tags extractors are provided, logins with no URL
/// can still match if those fields name the site, and typed usernames
/// rank the right account first.
library;

const _genericSiteTokens = {
  'www',
  'app',
  'mail',
  'login',
  'account',
  'accounts',
  'home',
  'user',
  'auth',
  'secure',
  'portal',
  'admin',
  'web',
  'online',
  'signin',
  'signup',
  'live',
  'cloud',
};

final _hostTokenRe = RegExp(
  r'(?:https?:\/\/)?(?:www\.)?([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+)(?::(\d{2,5}))?',
  caseSensitive: false,
);

/// Returns true when [pageHost] is the same as [entryHost] or a subdomain of it.
bool hostnamesRelated(String pageHost, String entryHost) {
  final page = pageHost.toLowerCase();
  final entry = entryHost.toLowerCase();
  if (page == entry) return true;
  return page.endsWith('.$entry');
}

/// Default port when the URI omits it (Dart [Uri.host] never includes port).
int effectiveUriPort(Uri uri) {
  if (uri.hasPort) return uri.port;
  if (uri.scheme == 'http') return 80;
  if (uri.scheme == 'https') return 443;
  return 0;
}

Uri? tryParseUri(String raw) {
  try {
    final value = raw.startsWith('http') ? raw : 'https://$raw';
    return Uri.parse(value);
  } catch (_) {
    return null;
  }
}

String _stripWww(String host) =>
    host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');

String _siteLabel(String host) {
  final parts = _stripWww(host).split('.').where((p) => p.isNotEmpty).toList();
  if (parts.length >= 2) return parts[parts.length - 2];
  return parts.isEmpty ? '' : parts.first;
}

bool _isIpHost(String host) =>
    RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(host) || host.contains(':');

bool hostMentioned(String text, String host, int port) {
  if (text.isEmpty || host.isEmpty) return false;
  final hay = text.toLowerCase();
  final needle = _stripWww(host);
  if (needle.isEmpty) return false;

  var sawHost = false;
  for (final match in _hostTokenRe.allMatches(hay)) {
    final found = _stripWww(match.group(1) ?? '');
    if (found != needle &&
        !found.endsWith('.$needle') &&
        !needle.endsWith('.$found')) {
      continue;
    }
    sawHost = true;
    final mentionedPort =
        match.group(2) == null ? null : int.tryParse(match.group(2)!);
    if (mentionedPort != null && mentionedPort != port) {
      return false;
    }
    return true;
  }
  if (sawHost) return false;

  final bounded = RegExp(
    '(^|[^a-z0-9.-])${RegExp.escape(needle)}([^a-z0-9.-]|\$)',
    caseSensitive: false,
  );
  return bounded.hasMatch(hay);
}

bool titleHasSiteToken(String title, String host) {
  final label = _siteLabel(host);
  if (label.length < 4 ||
      _genericSiteTokens.contains(label) ||
      _isIpHost(host)) {
    return false;
  }
  final re = RegExp(
    '(^|[^a-z0-9])${RegExp.escape(label)}([^a-z0-9]|\$)',
    caseSensitive: false,
  );
  return re.hasMatch(title);
}

int _pageTitleBoost(String entryTitle, String? pageTitle) {
  final a = entryTitle.trim().toLowerCase();
  final b = (pageTitle ?? '').trim().toLowerCase();
  if (a.isEmpty || b.isEmpty || a.length < 3 || b.length < 3) return 0;
  if (a == b) return 8;
  if (b.contains(a) || a.contains(b)) return 4;
  return 0;
}

int _usernameBoost(String? entryUser, String? pageUser) {
  final a = (entryUser ?? '').trim().toLowerCase();
  final b = (pageUser ?? '').trim().toLowerCase();
  if (a.isEmpty || b.isEmpty) return 0;
  if (a == b) return 40;
  if (a.startsWith(b) || b.startsWith(a)) return 12;
  return 0;
}

/// 0 = no match. Higher is better. Different ports never match.
int scoreUrlMatch(String candidate, Uri page) {
  final entry = tryParseUri(candidate);
  if (entry == null || entry.host.isEmpty || page.host.isEmpty) return 0;

  if (effectiveUriPort(page) != effectiveUriPort(entry)) return 0;

  final pageHost = page.host.toLowerCase();
  final entryHost = entry.host.toLowerCase();
  if (pageHost.isEmpty || entryHost.isEmpty) return 0;
  if (!hostnamesRelated(pageHost, entryHost)) return 0;

  final pageOrigin =
      '${page.scheme}://${page.host}:${effectiveUriPort(page)}';
  final entryOrigin =
      '${entry.scheme}://${entry.host}:${effectiveUriPort(entry)}';

  if (pageOrigin == entryOrigin) {
    if (page.path == entry.path ||
        page.path.startsWith(entry.path) ||
        entry.path == '/' ||
        entry.path.isEmpty) {
      return page.path == entry.path ? 4 : 3;
    }
    return 3;
  }

  if (pageHost == entryHost) return 2;
  if (pageHost.endsWith('.$entryHost')) return 1;
  return 0;
}

int scoreLoginMatch({
  required List<String> urls,
  required Uri page,
  String title = '',
  String notes = '',
  List<String> tags = const [],
  List<String> extras = const [],
  String username = '',
  String? pageTitle,
  String? usernameHint,
}) {
  var urlScore = 0;
  for (final u in urls) {
    final score = scoreUrlMatch(u, page);
    if (score > urlScore) urlScore = score;
  }

  final host = page.host;
  final port = effectiveUriPort(page);
  final tagText = tags.join(' ');
  final extraText = extras.join(' ');

  var textScore = 0;
  if (hostMentioned(title, host, port) || titleHasSiteToken(title, host)) {
    textScore = 3;
  }
  if (textScore < 2 &&
      (hostMentioned(tagText, host, port) || titleHasSiteToken(tagText, host))) {
    textScore = 2;
  }
  if (textScore < 2 &&
      (hostMentioned(notes, host, port) || hostMentioned(extraText, host, port))) {
    textScore = 2;
  }

  if (urlScore == 0 && textScore == 0) return 0;

  var score = urlScore * 100 + textScore * 10;
  if (urlScore > 0) {
    if (hostMentioned(title, host, port) || titleHasSiteToken(title, host)) {
      score += 6;
    }
    if (hostMentioned(notes, host, port)) score += 3;
  }
  score += _pageTitleBoost(title, pageTitle);
  score += _usernameBoost(username, usernameHint);
  return score;
}

/// Rank [candidates] by URL match quality against [origin]; drop non-matches.
///
/// [urlsOf] extracts the URL list for each candidate. Results are unique by
/// [idOf] and sorted best-first.
///
/// Optional vault-field extractors recover logins that have no URL and rank
/// the account whose username is already typed on the page.
List<T> matchByOrigin<T>({
  required List<T> candidates,
  required String origin,
  required List<String> Function(T item) urlsOf,
  required String Function(T item) idOf,
  String Function(T item)? titleOf,
  String Function(T item)? notesOf,
  List<String> Function(T item)? tagsOf,
  List<String> Function(T item)? extrasOf,
  String Function(T item)? usernameOf,
  String? pageTitle,
  String? usernameHint,
}) {
  final page = tryParseUri(origin);
  if (page == null || page.host.isEmpty) return const [];

  final useVaultFields = titleOf != null ||
      notesOf != null ||
      tagsOf != null ||
      extrasOf != null ||
      usernameOf != null;

  final scored = <({T item, int score})>[];
  for (final item in candidates) {
    var best = 0;
    if (!useVaultFields) {
      for (final u in urlsOf(item)) {
        final score = scoreUrlMatch(u, page);
        if (score > best) best = score;
      }
    } else {
      best = scoreLoginMatch(
        urls: urlsOf(item),
        page: page,
        title: titleOf?.call(item) ?? '',
        notes: notesOf?.call(item) ?? '',
        tags: tagsOf?.call(item) ?? const [],
        extras: extrasOf?.call(item) ?? const [],
        username: usernameOf?.call(item) ?? '',
        pageTitle: pageTitle,
        usernameHint: usernameHint,
      );
    }
    if (best > 0) scored.add((item: item, score: best));
  }
  scored.sort((a, b) => b.score.compareTo(a.score));
  final seen = <String>{};
  return [
    for (final s in scored)
      if (seen.add(idOf(s.item))) s.item,
  ];
}
