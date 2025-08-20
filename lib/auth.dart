import 'dart:convert';
import 'package:eticket/constants.dart' as constants;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';

// Models
class NextAuthUser {
  final String id;
  final String? name;
  final String? email;
  final String? image;

  NextAuthUser({required this.id, this.name, this.email, this.image});

  factory NextAuthUser.fromJson(Map<String, dynamic> json) {
    return NextAuthUser(
      id: json['id'] ?? json['sub'] ?? '',
      name: json['name'],
      email: json['email'],
      image: json['image'],
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name, 'email': email, 'image': image};
  }
}

class NextAuthSession {
  final NextAuthUser user;
  final String accessToken;
  final String? refreshToken;
  final DateTime expires;

  NextAuthSession({
    required this.user,
    required this.accessToken,
    this.refreshToken,
    required this.expires,
  });

  bool get isExpired => DateTime.now().isAfter(expires);

  factory NextAuthSession.fromJson(Map<String, dynamic> json) {
    return NextAuthSession(
      user: NextAuthUser.fromJson(json['user']),
      accessToken: json['accessToken'],
      refreshToken: json['refreshToken'],
      expires: DateTime.parse(json['expires']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user': user.toJson(),
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'expires': expires.toIso8601String(),
    };
  }
}

// NextAuth Flutter Client
class NextAuthClient {
  final String baseUrl;
  final http.Client _client = http.Client();
  static const String _sessionKey = 'nextauth_session';
  static const String _csrfTokenKey = 'nextauth_csrf_token';
  static const String _cookiesKey = 'cookies';

  NextAuthClient({this.baseUrl = constants.baseUrl});

  // ---------------- Cookie management ----------------
  /// Extrait les cookies de la réponse et les stocke
  Future<void> _extractCookies(http.Response response) async {
    final cookieHeader = response.headers['set-cookie'];
    if (cookieHeader != null) {
      // Parse correctement plusieurs cookies dans un seul header, en gérant Expires=Wed, ...
      for (final cookie in _splitSetCookie(cookieHeader)) {
        final firstPart = cookie.split(';').first;
        final eq = firstPart.indexOf('=');
        if (eq > 0) {
          final name = firstPart.substring(0, eq).trim();
          final value = firstPart.substring(eq + 1).trim();
          await _storeCookies({name: value});
        }
      }
    }
  }

  /// Sépare un header Set-Cookie combiné en cookies individuels, sans casser Expires=...
  List<String> _splitSetCookie(String header) {
    final List<String> result = [];
    final StringBuffer current = StringBuffer();
    int i = 0;
    while (i < header.length) {
      final char = header[i];
      if (char == ',') {
        // Regardons si ce comma sépare 2 cookies (prochain token ressemble à name=...)
        // ou s'il fait partie d'un attribut Expires.
        final lookahead = header.substring(i + 1).trimLeft();
        final semiIdx = lookahead.indexOf(';');
        final eqIdx = lookahead.indexOf('=');
        final isNewCookie = eqIdx != -1 && (semiIdx == -1 || eqIdx < semiIdx);
        if (isNewCookie) {
          result.add(current.toString().trim());
          current.clear();
          i++; // skip comma
          continue;
        }
      }
      current.write(char);
      i++;
    }
    final last = current.toString().trim();
    if (last.isNotEmpty) result.add(last);
    return result.where((e) => e.isNotEmpty).toList();
  }

  Future<void> _storeCookies(Map<String, String> newCookies) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, String> cookieMap = {};
    final existing = prefs.getString(_cookiesKey);
    if (existing != null) {
      try {
        final decoded = jsonDecode(existing);
        if (decoded is Map) {
          cookieMap = decoded.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          );
        }
      } catch (_) {}
    }
    cookieMap.addAll(newCookies);
    await prefs.setString(_cookiesKey, jsonEncode(cookieMap));
  }

  /// Stocke ou met à jour les cookies (méthode publique)
  Future<void> storeCookies(Map<String, String> newCookies) async {
    await _storeCookies(newCookies);
  }

  Future<Map<String, String>> _getCookies() async {
    final prefs = await SharedPreferences.getInstance();
    final cookies = prefs.getString(_cookiesKey);
    if (cookies != null) {
      try {
        final decoded = jsonDecode(cookies);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (_) {}
    }
    return {};
  }

  Future<String> _buildCookieHeader() async {
    final cookies = await _getCookies();
    if (cookies.isEmpty) return '';
    return cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  String? _findCookieValue(Map<String, String> cookies, List<String> names) {
    for (final n in names) {
      if (cookies.containsKey(n)) return cookies[n];
    }
    return null;
  }

  // Generate CSRF token for security
  String _generateCSRFToken() {
    final random = Random.secure();
    final values = List<int>.generate(32, (i) => random.nextInt(256));
    return base64Url.encode(values);
  }

  // Get CSRF token
  Future<String> _getCSRFToken() async {
    try {
      final cookieHeader = await _buildCookieHeader();
      final response = await _client.get(
        Uri.parse('$baseUrl/api/auth/csrf'),
        headers: {
          'Content-Type': 'application/json',
          if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        },
      );

      if (response.statusCode == 200) {
        await _extractCookies(response);
        final data = jsonDecode(response.body);
        final csrfToken = data['csrfToken'];

        // Store CSRF token
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_csrfTokenKey, csrfToken);

        return csrfToken;
      }
    } catch (e) {
      print('Error getting CSRF token: $e');
    }

    // Fallback to generated token
    final token = _generateCSRFToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_csrfTokenKey, token);
    return token;
  }

  // Sign in with credentials
  Future<NextAuthSession?> signInWithCredentials({
    required String email,
    required String password,
    String? callbackUrl,
  }) async {
    try {
      final csrfToken = await _getCSRFToken();

      final cookieHeader = await _buildCookieHeader();
      final response = await _client.post(
        Uri.parse('$baseUrl/api/auth/callback/credentials'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        },
        body: {
          'csrfToken': csrfToken,
          'email': email,
          'password': password,
          'callbackUrl': callbackUrl ?? '$baseUrl/',
          'json': 'true',
        },
      );

      // Stocker immédiatement les cookies renvoyés par le serveur après la tentative de login
      await _extractCookies(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        final prefs = await SharedPreferences.getInstance();

        // Extraire les tokens depuis les cookies
        final cookies = await _getCookies();
        final csrfFromCookie = _findCookieValue(cookies, [
          'next-auth.csrf-token',
          '__Host-next-auth.csrf-token',
          '__Secure-next-auth.csrf-token',
        ]);
        if (csrfFromCookie != null && csrfFromCookie.isNotEmpty) {
          // next-auth.csrf-token peut être encodé et contenir un pipe: token%7Chash
          final decoded = Uri.decodeComponent(csrfFromCookie);
          final tokenOnly = decoded.split('|').first;
          await prefs.setString(_csrfTokenKey, tokenOnly);
        } else if (data is Map && data['csrfToken'] != null) {
          // fallback si le serveur renvoie le csrf dans le corps
          await prefs.setString(_csrfTokenKey, data['csrfToken']);
        }

        final hasSessionCookie =
            _findCookieValue(cookies, [
              'next-auth.session-token',
              '__Secure-next-auth.session-token',
            ]) !=
            null;

        // Si un cookie de session est présent, on peut récupérer la session serveur directement
        if (hasSessionCookie) {
          final session = await _getSession();
          if (session != null) return session;
        }

        // Si le serveur renvoie déjà la session complète, la stocker immédiatement (fallback)
        if (data is Map && data['session'] is Map) {
          try {
            final session = NextAuthSession.fromJson(
              Map<String, dynamic>.from(data['session']),
            );
            await _storeSession(session);
            return session;
          } catch (_) {}
        }

        if (data is Map && data['url'] != null) {
          // Dernier fallback: tenter de récupérer la session
          return await _getSession();
        } else {
          throw Exception(
            data is Map ? (data['error'] ?? 'Login failed') : 'Login failed',
          );
        }
      } else {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      print('Sign in error: $e');
      return null;
    }
  }

  // Get current session
  Future<NextAuthSession?> _getSession() async {
    try {
      final cookieHeader = await _buildCookieHeader();
      final response = await _client.get(
        Uri.parse('$baseUrl/api/auth/session'),
        headers: {
          'Content-Type': 'application/json',
          if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        },
      );

      print("Pauloooo>>>> $cookieHeader");

      if (response.statusCode == 200) {
        await _extractCookies(response);
        final data = jsonDecode(response.body);

        if (data != null && data.isNotEmpty) {
          final session = NextAuthSession(
            user: NextAuthUser.fromJson(data['user']),
            accessToken: data['accessToken'] ?? '',
            refreshToken: data['refreshToken'],
            expires: DateTime.parse(data['expires']),
          );

          // Store session locally
          await _storeSession(session);
          return session;
        }
      }
    } catch (e) {
      print('Get session error: $e');
    }
    return null;
  }

  // Store session locally
  Future<void> _storeSession(NextAuthSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  // Get stored session
  Future<NextAuthSession?> getStoredSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sessionData = prefs.getString(_sessionKey);

      if (sessionData != null) {
        final session = NextAuthSession.fromJson(jsonDecode(sessionData));

        // Check if session is expired
        if (!session.isExpired) {
          return session;
        } else {
          // Try to refresh if possible
          return await _refreshSession(session);
        }
      }
    } catch (e) {
      print('Get stored session error: $e');
    }
    return null;
  }

  // Refresh session
  Future<NextAuthSession?> _refreshSession(NextAuthSession oldSession) async {
    if (oldSession.refreshToken == null) return null;

    try {
      final cookieHeader = await _buildCookieHeader();
      final response = await _client.post(
        Uri.parse('$baseUrl/api/auth/refresh'),
        headers: {
          'Content-Type': 'application/json',
          if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        },
        body: jsonEncode({'refreshToken': oldSession.refreshToken}),
      );

      if (response.statusCode == 200) {
        await _extractCookies(response);
        final data = jsonDecode(response.body);

        final newSession = NextAuthSession(
          user: oldSession.user,
          accessToken: data['accessToken'],
          refreshToken: data['refreshToken'] ?? oldSession.refreshToken,
          expires: DateTime.parse(data['expires']),
        );

        await _storeSession(newSession);
        return newSession;
      }
    } catch (e) {
      print('Refresh session error: $e');
    }

    return null;
  }

  // Sign out
  Future<bool> signOut() async {
    try {
      final csrfToken = await _getCSRFToken();

      final cookieHeader = await _buildCookieHeader();
      final response = await _client.post(
        Uri.parse('$baseUrl/api/auth/signout'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        },
        body: {'csrfToken': csrfToken, 'json': 'true'},
      );

      // Clear local session regardless of server response
      await _clearStoredSession();

      final ok = response.statusCode == 200;
      if (ok) {
        await _extractCookies(response);
      }
      return ok;
    } catch (e) {
      print('Sign out error: $e');
      await _clearStoredSession();
      return false;
    }
  }

  // Clear stored session
  Future<void> _clearStoredSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await prefs.remove(_csrfTokenKey);
  }

  // Make authenticated request
  Future<http.Response> authenticatedRequest({
    required String method,
    required String endpoint,
    Map<String, String>? headers,
    dynamic body,
  }) async {
    final session = await getStoredSession();
    if (session == null) {
      throw Exception('No valid session found');
    }

    final cookieHeader = await _buildCookieHeader();
    final requestHeaders = <String, String>{
      'Authorization': 'Bearer ${session.accessToken}',
      'Content-Type': 'application/json',
      if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
      ...?headers,
    };

    final url = Uri.parse('$baseUrl$endpoint');

    http.Response resp;
    switch (method.toUpperCase()) {
      case 'GET':
        resp = await _client.get(url, headers: requestHeaders);
        break;
      case 'POST':
        resp = await _client.post(
          url,
          headers: requestHeaders,
          body: body != null ? jsonEncode(body) : null,
        );
        break;
      case 'PUT':
        resp = await _client.put(
          url,
          headers: requestHeaders,
          body: body != null ? jsonEncode(body) : null,
        );
        break;
      case 'DELETE':
        resp = await _client.delete(url, headers: requestHeaders);
        break;
      default:
        throw Exception('Unsupported HTTP method: $method');
    }
    await _extractCookies(resp);
    return resp;
  }

  // Check if user is authenticated
  Future<bool> isAuthenticated() async {
    final session = await getStoredSession();
    return session != null && !session.isExpired;
  }

  // Dispose resources
  void dispose() {
    _client.close();
  }
}

// Auth Service (Singleton)
class NextAuthService {
  static NextAuthService? _instance;
  // Auto-initialize client with default baseUrl (constants.baseUrl)
  NextAuthClient _client = NextAuthClient();

  NextAuthService._internal();

  static NextAuthService getInstance() {
    _instance ??= NextAuthService._internal();
    return _instance!;
  }

  void initialize(String baseUrl) {
    _client = NextAuthClient(baseUrl: baseUrl);
  }

  NextAuthClient get client => _client;

  // Convenience methods
  Future<NextAuthSession?> signIn({
    required String email,
    required String password,
  }) => _client.signInWithCredentials(email: email, password: password);

  Future<bool> signOut() => _client.signOut();

  Future<NextAuthSession?> getCurrentSession() => _client.getStoredSession();

  Future<bool> isAuthenticated() => _client.isAuthenticated();

  Future<http.Response> authenticatedGet(String endpoint) =>
      _client.authenticatedRequest(method: 'GET', endpoint: endpoint);

  Future<http.Response> authenticatedPost(String endpoint, {dynamic body}) =>
      _client.authenticatedRequest(
        method: 'POST',
        endpoint: endpoint,
        body: body,
      );
}
