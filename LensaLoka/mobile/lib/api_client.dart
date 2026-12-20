import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  const ApiException(this.message, this.statusCode, {this.details});

  final String message;
  final int statusCode;
  final String? details;

  @override
  String toString() => message;
}

class _VendorCacheEntry {
  const _VendorCacheEntry(this.createdAt, this.data);

  final DateTime createdAt;
  final List<Map<String, dynamic>> data;
}

class ApiClient {
  ApiClient({
    String? baseUrl,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 30),
  }) : baseUrl = (baseUrl ?? _defaultBaseUrl()).replaceFirst(
         RegExp(r'/+$'),
         '',
       ),
       _client = client ?? http.Client();

  static const _tokenKey = 'lensaloka_api_token';
  static const _userIdKey = 'lensaloka_api_user_id';
  static const _favoritesKeyPrefix = 'lensaloka_favorite_vendors_';
  final String baseUrl;
  final http.Client _client;
  final Duration requestTimeout;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  String? _token;
  int? _userId;
  Future<void>? _restoreFuture;
  final Map<String, _VendorCacheEntry> _vendorCache = {};

  bool get isAuthenticated => _token?.isNotEmpty == true;

  void dispose() => _client.close();

  Uri? resolveMediaUrl(Object? value) {
    final text = value?.toString().trim() ?? '';
    final mediaUri = Uri.tryParse(text);
    if (mediaUri == null || text.isEmpty) return null;
    final apiUri = Uri.parse(baseUrl);
    if (!mediaUri.hasScheme) return apiUri.resolve(text);
    if (const {'localhost', '127.0.0.1', '0.0.0.0'}.contains(mediaUri.host)) {
      return mediaUri.replace(
        scheme: apiUri.scheme,
        host: apiUri.host,
        port: apiUri.hasPort ? apiUri.port : null,
      );
    }
    return mediaUri;
  }

  static String _defaultBaseUrl() {
    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) return configured;
    if (kIsWeb) return 'http://127.0.0.1:8000/api';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api';
    }
    return 'http://127.0.0.1:8000/api';
  }

  Future<void> restoreToken() async {
    _restoreFuture ??= _restoreToken();
    await _restoreFuture;
  }

  Future<void> _restoreToken() async {
    _token = await _secureStorage.read(key: _tokenKey);
    if (_token == null) {
      final preferences = await SharedPreferences.getInstance();
      final legacyToken = preferences.getString(_tokenKey);
      if (legacyToken?.isNotEmpty == true) {
        _token = legacyToken;
        await _secureStorage.write(key: _tokenKey, value: legacyToken);
        await preferences.remove(_tokenKey);
      }
    }
    final userId = await _secureStorage.read(key: _userIdKey);
    _userId = int.tryParse(userId ?? '');
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    final response = await _send(
      'POST',
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password, 'role': role},
    );
    await _saveSession(response);
    return _asMap(response['user']);
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final response = await _send(
      'POST',
      '/auth/login',
      body: {'email': email, 'password': password},
    );
    await _saveSession(response);
    return _asMap(response['user']);
  }

  Future<void> requestPasswordReset({required String email}) async {
    await _send('POST', '/auth/forgot-password', body: {'email': email});
  }

  Future<Map<String, dynamic>> me() async {
    final response = await _send('GET', '/me');
    final user = _asMap(response['user']);
    final userId = user['id'];
    if (userId is int && userId != _userId) {
      _userId = userId;
      await _secureStorage.write(key: _userIdKey, value: '$userId');
    }
    return user;
  }

  Future<Map<String, dynamic>> updateProfile(String name) async {
    final response = await _send('PUT', '/profile', body: {'name': name});
    return _asMap(response['user']);
  }

  Future<Map<String, dynamic>> uploadProfilePhoto(XFile image) async {
    final response = await _upload('/profile/photo', image, 'photo', {});
    return _asMap(response['user']);
  }

  Future<void> logout() async {
    try {
      if (isAuthenticated) await _send('POST', '/auth/logout');
    } finally {
      await clearSession();
    }
  }

  Future<List<Map<String, dynamic>>> vendors({
    String search = '',
    String category = '',
    String city = '',
    String sort = '',
  }) async {
    final cacheKey = [search.trim(), category, city.trim(), sort].join('|');
    final cached = _vendorCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.createdAt) <
            const Duration(seconds: 20)) {
      return cached.data;
    }
    final response = await _send(
      'GET',
      '/vendors',
      query: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (category.isNotEmpty) 'category': category,
        if (city.trim().isNotEmpty) 'city': city.trim(),
        if (sort.isNotEmpty) 'sort': sort,
      },
    );
    final data = _mapList(response['data']);
    _vendorCache[cacheKey] = _VendorCacheEntry(DateTime.now(), data);
    return data;
  }

  Future<Map<String, dynamic>> vendor(int id) async {
    final response = await _send('GET', '/vendors/$id');
    return _asMap(response['data']);
  }

  Future<Map<String, dynamic>> vendorReviews(int id) async {
    return _send('GET', '/vendors/$id/reviews');
  }

  Future<Map<String, dynamic>> chat(int vendorId) async {
    return _send('GET', '/chat/vendors/$vendorId');
  }

  Future<List<Map<String, dynamic>>> chatInbox() async {
    final response = await _send('GET', '/chat');
    return _mapList(response['data']);
  }

  Future<Map<String, dynamic>> chatConversation(int conversationId) async {
    return _send('GET', '/chat/conversations/$conversationId');
  }

  Future<Map<String, dynamic>> sendChatMessage({
    required int vendorId,
    required String body,
  }) async {
    final response = await _send(
      'POST',
      '/chat/vendors/$vendorId/messages',
      body: {'body': body},
    );
    return _asMap(response['data']);
  }

  Future<Map<String, dynamic>> sendConversationMessage({
    required int conversationId,
    required String body,
  }) async {
    final response = await _send(
      'POST',
      '/chat/conversations/$conversationId/messages',
      body: {'body': body},
    );
    return _asMap(response['data']);
  }

  Future<void> reportVendor({
    required int vendorId,
    required String category,
    required String description,
  }) async {
    await _send(
      'POST',
      '/reports',
      body: {
        'reported_user_id': vendorId,
        'category': category,
        'description': description,
      },
    );
  }

  Future<List<Map<String, dynamic>>> calendar(
    int vendorId,
    DateTime month,
  ) async {
    final monthText = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    final response = await _send(
      'GET',
      '/vendors/$vendorId/calendar',
      query: {'month': monthText},
    );
    return _mapList(response['data']);
  }

  Future<Map<String, dynamic>> updateVendorProfile(
    Map<String, dynamic> profile,
  ) async {
    final response = await _send('PUT', '/vendor/profile', body: profile);
    return _asMap(response['user']);
  }

  Future<Map<String, dynamic>> createPackage(
    Map<String, dynamic> package,
  ) async {
    final response = await _send('POST', '/vendor/packages', body: package);
    return _asMap(response['data']);
  }

  Future<Map<String, dynamic>> updatePackage(
    int id,
    Map<String, dynamic> package,
  ) async {
    final response = await _send('PUT', '/vendor/packages/$id', body: package);
    return _asMap(response['data']);
  }

  Future<void> deletePackage(int id) async {
    await _send('DELETE', '/vendor/packages/$id');
  }

  Future<void> uploadPortfolio(
    XFile image,
    String caption,
    String category,
  ) async {
    await _upload('/vendor/portfolio', image, 'image', {
      'caption': caption,
      'category': category,
    });
  }

  Future<void> blockDate(DateTime date) async {
    await _send(
      'POST',
      '/vendor/calendar/blocks',
      body: {'date': _dateText(date)},
    );
  }

  Future<void> unblockDate(DateTime date) async {
    await _send('DELETE', '/vendor/calendar/blocks/${_dateText(date)}');
  }

  Future<Map<String, dynamic>> createBooking({
    required int vendorId,
    required int packageId,
    required DateTime date,
    required String eventLocation,
    required String eventTime,
  }) async {
    final response = await _send(
      'POST',
      '/vendors/$vendorId/bookings',
      body: {
        'package_id': packageId,
        'date': _dateText(date),
        'event_location': eventLocation,
        'event_time': eventTime,
      },
    );
    return _asMap(response['data']);
  }

  Future<List<Map<String, dynamic>>> bookings() async {
    final response = await _send('GET', '/bookings');
    return _mapList(response['data']);
  }

  Future<List<Map<String, dynamic>>> notifications() async {
    final response = await _send('GET', '/notifications');
    return _mapList(response['data']);
  }

  Future<Map<String, dynamic>> notificationInbox() async {
    return _send('GET', '/notifications');
  }

  Future<void> markNotificationRead(int id) async {
    await _send('POST', '/notifications/$id/read');
  }

  Future<void> markAllNotificationsRead() async {
    await _send('POST', '/notifications/read-all');
  }

  Future<Set<int>> favoriteVendorIds() async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList(_favoritesKey) ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
  }

  Future<Set<int>> toggleFavoriteVendor(int vendorId) async {
    final preferences = await SharedPreferences.getInstance();
    final favorites = (preferences.getStringList(_favoritesKey) ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    if (!favorites.add(vendorId)) favorites.remove(vendorId);
    await preferences.setStringList(
      _favoritesKey,
      favorites.map((id) => '$id').toList(),
    );
    return favorites;
  }

  Future<Map<String, dynamic>> booking(int id) async {
    final response = await _send('GET', '/bookings/$id');
    return _asMap(response['data']);
  }

  Future<void> submitPayment({
    required int bookingId,
    required String stage,
    required String method,
    required XFile proof,
  }) {
    return _upload('/bookings/$bookingId/payments', proof, 'proof', {
      'stage': stage,
      'transfer_method': method,
    });
  }

  Future<Map<String, dynamic>> createMidtransPayment({
    required int bookingId,
    required String stage,
  }) async {
    final response = await _send(
      'POST',
      '/bookings/$bookingId/payments/midtrans',
      body: {'stage': stage},
    );
    return _asMap(response['data']);
  }

  Future<Map<String, dynamic>> createPremiumPayment() async {
    final response = await _send('POST', '/vendor/premium-payment');
    return _asMap(response['data']);
  }

  Future<void> syncPremiumPayment() async {
    await _send('POST', '/vendor/premium-payment/sync');
  }

  Future<void> syncMidtransPayment(int bookingId) async {
    await _send('POST', '/bookings/$bookingId/payments/midtrans/sync');
  }

  Future<void> confirmEvent(int bookingId) async {
    await _send('POST', '/bookings/$bookingId/confirm-event');
  }

  Future<void> acceptBooking(int bookingId) async {
    await _send('POST', '/bookings/$bookingId/accept');
  }

  Future<void> rejectBooking(int bookingId, {String? reason}) async {
    await _send(
      'POST',
      '/bookings/$bookingId/reject',
      body: {'reason': reason},
    );
  }

  Future<void> cancelBooking(int bookingId) async {
    await _send('POST', '/bookings/$bookingId/cancel');
  }

  Future<void> updateEventDetails({
    required int bookingId,
    required String eventLocation,
    required String eventTime,
  }) async {
    await _send(
      'PUT',
      '/bookings/$bookingId/event-details',
      body: {'event_location': eventLocation, 'event_time': eventTime},
    );
  }

  Future<void> submitPreview(
    int bookingId, {
    required String previewUrl,
    required String originalFilesUrl,
  }) async {
    await _send(
      'POST',
      '/bookings/$bookingId/preview',
      body: {'preview_url': previewUrl, 'original_files_url': originalFilesUrl},
    );
  }

  Future<void> approvePreview(int bookingId) async {
    await _send('POST', '/bookings/$bookingId/approve-preview');
  }

  Future<void> requestRevision(int bookingId, String reason) async {
    await _send(
      'POST',
      '/bookings/$bookingId/request-revision',
      body: {'reason': reason},
    );
  }

  Future<void> submitReview(
    int bookingId, {
    required int rating,
    String? comment,
  }) async {
    await _send(
      'POST',
      '/bookings/$bookingId/review',
      body: {'rating': rating, 'comment': comment},
    );
  }

  String get _favoritesKey => '$_favoritesKeyPrefix${_userId ?? 'guest'}';

  Future<void> _saveSession(Map<String, dynamic> response) async {
    final token = response['token'];
    final user = response['user'];
    if (token is! String || token.trim().isEmpty || user is! Map) {
      throw const ApiException('Respons autentikasi tidak valid.', 200);
    }
    final userId = user['id'];
    if (userId is! int) {
      throw const ApiException('Data pengguna tidak valid.', 200);
    }
    _token = token;
    _userId = userId;
    await _secureStorage.write(key: _tokenKey, value: token);
    await _secureStorage.write(key: _userIdKey, value: '$userId');
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: query?.isEmpty == true ? null : query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
      if (body != null) 'Content-Type': 'application/json',
    };
    final request = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) request.body = jsonEncode(body);
    late final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(requestTimeout),
      );
    } on TimeoutException {
      throw const ApiException(
        'Permintaan terlalu lama. Periksa koneksi internet Anda.',
        408,
      );
    } on http.ClientException {
      throw const ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
        0,
      );
    }
    if (response.statusCode == 401 && isAuthenticated) {
      await clearSession();
    }
    return _decode(response);
  }

  Future<Map<String, dynamic>> _upload(
    String path,
    XFile file,
    String fileField,
    Map<String, String> fields,
  ) async {
    final fileSize = await file.length();
    if (fileSize == 0) {
      throw const ApiException('File yang dipilih kosong.', 400);
    }
    if (fileSize > 5 * 1024 * 1024) {
      throw const ApiException('Ukuran file maksimal 5 MB.', 413);
    }
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields);
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    request.files.add(
      http.MultipartFile.fromBytes(
        fileField,
        await file.readAsBytes(),
        filename: file.name,
      ),
    );
    try {
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(requestTimeout),
      );
      if (response.statusCode == 401 && isAuthenticated) {
        await clearSession();
      }
      return _decode(response);
    } on TimeoutException {
      throw const ApiException(
        'Upload terlalu lama. Periksa koneksi internet Anda.',
        408,
      );
    } on http.ClientException {
      throw const ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
        0,
      );
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    final Object? decoded;
    try {
      decoded = response.body.trim().isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        'Server mengembalikan respons yang tidak valid.',
        response.statusCode,
      );
    }
    final data = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errors = data['errors'];
      final details = errors is Map
          ? errors.values
                .expand((value) => value is List ? value : [value])
                .join('\n')
          : null;
      throw ApiException(
        (details?.toString().isNotEmpty ?? false)
            ? details.toString()
            : (data['message']?.toString() ?? 'Permintaan gagal.'),
        response.statusCode,
        details: details?.toString(),
      );
    }
    return data;
  }

  Map<String, dynamic> _asMap(Object? value) =>
      value is Map<String, dynamic> ? value : <String, dynamic>{};

  List<Map<String, dynamic>> _mapList(Object? value) {
    if (value is! List) return [];
    return value.whereType<Map<String, dynamic>>().toList();
  }

  String _dateText(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> clearSession() async {
    _token = null;
    _userId = null;
    await _secureStorage.delete(key: _tokenKey);
    await _secureStorage.delete(key: _userIdKey);
  }
}
