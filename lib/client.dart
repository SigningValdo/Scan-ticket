import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:eticket/constants.dart' as constants;
import 'package:shared_preferences/shared_preferences.dart';

class HttpClientWithCookies {
  final String baseUrl;
  final http.Client client = http.Client();

  HttpClientWithCookies({this.baseUrl = constants.baseUrl});

  /// Extrait les cookies de la réponse et les stocke
  Future<void> _extractCookies(http.Response response) async {
    final cookieHeader = response.headers['set-cookie'];
    if (cookieHeader != null) {
      final Map<String, String> newCookies = {};

      // Parse multiple Set-Cookie headers properly
      // Split by comma, but be careful of expires dates that also contain commas
      final cookieParts = _splitCookieHeader(cookieHeader);

      for (var cookiePart in cookieParts) {
        final mainPart = cookiePart.split(';')[0].trim();
        final equalIndex = mainPart.indexOf('=');

        if (equalIndex > 0 && equalIndex < mainPart.length - 1) {
          final name = mainPart.substring(0, equalIndex).trim();
          final value = mainPart.substring(equalIndex + 1).trim();

          if (name.isNotEmpty) {
            newCookies[name] = value;
          }
        }
      }

      if (newCookies.isNotEmpty) {
        await storeCookies(newCookies);
      }
    }
  }

  /// Parse Set-Cookie header more carefully to handle multiple cookies
  List<String> _splitCookieHeader(String cookieHeader) {
    final List<String> cookies = [];
    final parts = cookieHeader.split(',');

    String? currentCookie;

    for (var part in parts) {
      final trimmedPart = part.trim();

      // If the part contains '=' and doesn't look like a date/expires attribute
      if (trimmedPart.contains('=') &&
          !RegExp(
            r'^\s*(expires|max-age|domain|path|secure|httponly|samesite)',
            caseSensitive: false,
          ).hasMatch(trimmedPart)) {
        // Save previous cookie if exists
        if (currentCookie != null) {
          cookies.add(currentCookie);
        }
        currentCookie = trimmedPart;
      } else {
        // This is likely a continuation of the previous cookie (like expires date)
        if (currentCookie != null) {
          currentCookie += ', $trimmedPart';
        }
      }
    }

    // Add the last cookie
    if (currentCookie != null) {
      cookies.add(currentCookie);
    }

    return cookies;
  }

  /// Stocke ou met à jour les cookies
  Future<void> storeCookies(Map<String, String> newCookies) async {
    final prefs = await SharedPreferences.getInstance();

    Map<String, String> cookieMap = {};
    final existing = prefs.getString('cookies');

    if (existing != null) {
      try {
        final decoded = jsonDecode(existing);
        if (decoded is Map<String, dynamic>) {
          cookieMap = decoded.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          );
        }
      } catch (e) {
        // Log error in production
        print('Error decoding existing cookies: $e');
        cookieMap = {};
      }
    }

    // Fusionne avec les nouveaux
    cookieMap.addAll(newCookies);
    await prefs.setString('cookies', jsonEncode(cookieMap));
  }

  /// Efface les cookies
  Future<void> clearCookies() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cookies');
  }

  /// Récupère les cookies sous forme de Map
  Future<Map<String, String>> getCookies() async {
    final prefs = await SharedPreferences.getInstance();
    final cookies = prefs.getString('cookies');

    if (cookies != null) {
      try {
        final decoded = jsonDecode(cookies);
        if (decoded is Map<String, dynamic>) {
          return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (e) {
        // Log error and clean up corrupted data
        print('Error decoding cookies: $e');
        await prefs.remove('cookies');
      }
    }
    return {};
  }

  /// Construit le header "Cookie"
  Future<String> _buildCookieHeader() async {
    final cookies = await getCookies();
    if (cookies.isEmpty) return '';

    return cookies.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  /// Requête GET avec gestion d'erreur améliorée
  Future<http.Response> get(
    String endpoint, {
    Map<String, String>? headers,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final cookieHeader = await _buildCookieHeader();

      final requestHeaders = <String, String>{
        if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        ...?headers,
      };

      final response = await client.get(url, headers: requestHeaders);
      await _extractCookies(response);
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Requête POST avec gestion d'erreur améliorée
  Future<http.Response> post(
    String endpoint, {
    dynamic body,
    bool formData = false,
    Map<String, String>? headers,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final cookieHeader = await _buildCookieHeader();

      final requestHeaders = <String, String>{
        'Content-Type':
            formData ? 'application/x-www-form-urlencoded' : 'application/json',
        if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        ...?headers,
      };

      final requestBody =
          body != null ? (formData ? body.toString() : jsonEncode(body)) : null;

      final response = await client.post(
        url,
        headers: requestHeaders,
        body: requestBody,
      );

      await _extractCookies(response);
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Requête PUT
  Future<http.Response> put(
    String endpoint, {
    dynamic body,
    bool formData = false,
    Map<String, String>? headers,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final cookieHeader = await _buildCookieHeader();

      final requestHeaders = <String, String>{
        'Content-Type':
            formData ? 'application/x-www-form-urlencoded' : 'application/json',
        if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        ...?headers,
      };

      final requestBody =
          body != null ? (formData ? body.toString() : jsonEncode(body)) : null;

      final response = await client.put(
        url,
        headers: requestHeaders,
        body: requestBody,
      );

      await _extractCookies(response);
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Requête DELETE
  Future<http.Response> delete(
    String endpoint, {
    Map<String, String>? headers,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final cookieHeader = await _buildCookieHeader();

      final requestHeaders = <String, String>{
        if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
        ...?headers,
      };

      final response = await client.delete(url, headers: requestHeaders);
      await _extractCookies(response);
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Vérifie si l'utilisateur est authentifié (possède des cookies)
  Future<bool> isAuthenticated() async {
    final cookies = await getCookies();
    return cookies.isNotEmpty;
  }

  /// Ferme le client HTTP
  void close() {
    client.close();
  }
}
