import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ServerConnection {
  final bool isOnline;
  final String message;
  const ServerConnection({required this.isOnline, required this.message});
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? code;
  final Map<String, dynamic>? details;
  const ApiException(this.statusCode, this.message, {this.code, this.details});
  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = String.fromEnvironment('API_URL', defaultValue: 'https://ginata-backend.onrender.com/api/v1');
  static const _secureStorage = FlutterSecureStorage();
  static http.Client client = http.Client();
  static String orgId = 'org-ginata-prime';
  static String? authToken;
  static String hostName = 'Host';
  static final profileAvatar = ValueNotifier<String>('');
  static Future<void> Function()? onUnauthorized;
  static bool _handlingUnauthorized = false;
  static Map<String, String> get _headers => {'Content-Type': 'application/json', if (authToken?.isNotEmpty == true) 'Authorization': 'Bearer $authToken'};

  static Future<void> init() => loadSession();
  static Future<void> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    orgId = prefs.getString('host_org_id') ?? 'org-ginata-prime';
    final token = await _secureStorage.read(key: 'auth_token');
    if (token != authToken || token == null) profileAvatar.value = '';
    authToken = token;
    hostName = await _secureStorage.read(key: 'host_name') ?? 'Host';
  }
  static Future<ServerConnection> checkServerConnection() async {
    try {
      final response = await client.get(Uri.parse(baseUrl).replace(path: '/')).timeout(const Duration(seconds: 45));
      return ServerConnection(isOnline: response.statusCode == 200, message: response.statusCode == 200 ? 'Connected to Ginata.' : 'Server unavailable (HTTP ${response.statusCode}). Please retry.');
    } catch (_) {
      return const ServerConnection(isOnline: false, message: 'Could not connect to Ginata. Check your connection and retry.');
    }
  }
  static Future<void> _checkResponse(http.Response response) async {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    var message = 'Request failed (HTTP ${response.statusCode}).';
    String? code;
    Map<String, dynamic>? details;
    try {
      final detail = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['detail'];
      if (detail is String) message = detail;
      if (detail is Map) {
        details = Map<String, dynamic>.from(detail);
        message = detail['message']?.toString() ?? message;
        code = detail['code']?.toString();
      }
      if (detail is List && detail.isNotEmpty) message = detail.first['msg'].toString();
    } catch (_) {}
    if (response.statusCode == 401 && !_handlingUnauthorized && onUnauthorized != null) {
      _handlingUnauthorized = true;
      try { await onUnauthorized!(); } finally { _handlingUnauthorized = false; }
    }
    if (response.statusCode == 404 && message == 'Not Found') {
      message = 'This feature is not available on the server yet. Please update the Ginata backend.';
    }
    throw ApiException(response.statusCode, message, code: code, details: details);
  }
  static Future<http.Response> _send(http.BaseRequest request) {
    return client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 60));
  }

  static Future<http.Response> _response(String method, Uri uri, {Object? body, String? idempotencyKey}) async {
    if (uri.origin != Uri.parse(baseUrl).origin) throw const ApiException(0, 'Untrusted download address');
    final http.Response response;
    try {
      final req = http.Request(method, uri)..headers.addAll(_headers)..followRedirects = false;
      if (idempotencyKey != null) req.headers['Idempotency-Key'] = idempotencyKey;
      if (body != null) req.body = jsonEncode(body);
      response = await _send(req);
    } on TimeoutException {
      throw const ApiException(0, 'The server took too long to respond. Check whether the change was saved before trying again.');
    } on http.ClientException {
      throw const ApiException(0, 'Could not reach Ginata. Check your connection. No local-only changes were saved.');
    }
    await _checkResponse(response);
    return response;
  }
  static Future<dynamic> request(String method, String path, {Object? body, Map<String, String>? query, String? idempotencyKey}) async {
    final response = await _response(method, Uri.parse('$baseUrl$path').replace(queryParameters: query), body: body, idempotencyKey: idempotencyKey);
    return response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
  }
  static Future<Map<String, dynamic>> _map(String method, String path, {Object? body, Map<String, String>? query}) async => Map<String, dynamic>.from(await request(method, path, body: body, query: query) as Map);
  static Future<List<dynamic>> _list(String path, {Map<String, String>? query}) async => await request('GET', path, query: query) as List<dynamic>;

  static Future<List<dynamic>> fetchProperties() => _list('/properties');
  static Future<Map<String, dynamic>> fetchProperty(String id) => _map('GET', '/properties/$id');
  static Future<Map<String, dynamic>> fetchPropertyCalendar(String id) => _map('GET', '/properties/$id/calendar');
  static Future<Map<String, dynamic>> createProperty(Map<String, dynamic> data) => _map('POST', '/properties', body: data);
  static Future<Map<String, dynamic>> updateProperty(String id, Map<String, dynamic> data) => _map('PATCH', '/properties/$id', body: data);
  static Future<void> deleteProperty(String id) async { await request('DELETE', '/properties/$id'); }
  static Future<Map<String, dynamic>> syncPropertyChannels(String id) => _map('POST', '/properties/$id/sync-channels');
  static Future<List<dynamic>> fetchPropertyInventory(String id) => _list('/properties/$id/inventory');
  static Future<Map<String, dynamic>> createInventoryItem(String id, Map<String, dynamic> data) => _map('POST', '/properties/$id/inventory', body: data);
  static Future<void> deleteInventoryItem(String id, String itemId) async { await request('DELETE', '/properties/$id/inventory/$itemId'); }
  static Future<List<dynamic>> fetchExpenses({String? propertyId, String? category}) => _list('/finances/expenses', query: {'property_id': ?propertyId, if (category != null && category != 'All') 'category': category});
  static Future<Map<String, dynamic>> createExpense(Map<String, dynamic> data) => _map('POST', '/finances/expenses', body: data);
  static Future<void> deleteExpense(String id) async { await request('DELETE', '/finances/expenses/$id'); }
  static Future<Map<String, dynamic>> fetchFinancialSummary({String? propertyId}) => _map('GET', '/finances/summary', query: {'property_id': ?propertyId});
  static Future<List<dynamic>> fetchMessageThreads() => _list('/messages/threads');
  static Future<Map<String, dynamic>> createMessageThread(Map<String, dynamic> data) => _map('POST', '/messages/threads', body: data);
  static Future<List<dynamic>> fetchThreadMessages(String id) => _list('/messages/threads/$id/messages');
  static Future<Map<String, dynamic>> sendThreadMessage(String id, String content, {String senderType = 'host', String senderName = 'Host'}) => _map('POST', '/messages/threads/$id/messages', body: {'content': content, 'sender_type': senderType, 'sender_name': senderName});
  static Future<List<dynamic>> fetchMessageTemplates({bool seedIfEmpty = true}) async {
    final list = await _list('/messages/templates');
    return list.isEmpty && seedIfEmpty ? await request('POST', '/messages/templates/seed') as List<dynamic> : list;
  }
  static Future<Map<String, dynamic>> createMessageTemplate(Map<String, dynamic> data) => _map('POST', '/messages/templates', body: data);
  static Future<Map<String, dynamic>> updateMessageTemplate(String id, Map<String, dynamic> data) => _map('PUT', '/messages/templates/$id', body: data);
  static Future<bool> deleteMessageTemplate(String id) async { await request('DELETE', '/messages/templates/$id'); return true; }
  static Future<void> markMessageTemplateUsed(String id) async { await request('POST', '/messages/templates/$id/use'); }
  static Future<Map<String, dynamic>> upload(String path, List<int> bytes, String filename) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))..followRedirects = false;
    if (authToken?.isNotEmpty == true) req.headers['Authorization'] = 'Bearer $authToken';
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final http.Response response;
    try { response = await _send(req); }
    on TimeoutException { throw const ApiException(0, 'Image upload timed out. Check for the photo before trying again.'); }
    on http.ClientException { throw const ApiException(0, 'Image upload failed. Check your connection.'); }
    await _checkResponse(response);
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(response.bodyBytes)) as Map);
  }
  static Future<String> uploadImage(List<int> bytes, String filename) async {
    final data = await upload('/uploads/image', bytes, filename);
    return Uri.parse(baseUrl).resolve(data['url'] as String).toString();
  }
  static Future<Map<String, dynamic>?> fetchOrganization() => _map('GET', '/organization');
  static Future<Map<String, dynamic>> updateOrganization(Map<String, dynamic> data) => _map('PATCH', '/organization', body: data);
  static Future<List<dynamic>> fetchReservations({String? propertyId, String? statusFilter}) => _list('/reservations', query: {if (propertyId != null && propertyId != 'all') 'property_id': propertyId, if (statusFilter != null && statusFilter != 'all') 'status_filter': statusFilter});
  static Future<Map<String, dynamic>?> fetchReservation(String id) => _map('GET', '/reservations/$id');
  static Future<Map<String, dynamic>> createReservation(Map<String, dynamic> data) {
    final payload = Map<String, dynamic>.from(data);
    if (payload['primary_guest'] is Map) {
      final guest = payload['primary_guest'] as Map;
      payload.addAll({'guest_first_name': guest['first_name'] ?? 'Guest', 'guest_last_name': guest['last_name'] ?? '', 'guest_email': guest['email'], 'guest_phone': guest['phone']});
    }
    return _map('POST', '/reservations', body: payload);
  }
  static Future<Map<String, dynamic>> checkConflicts(Map<String, dynamic> data) => _map('POST', '/reservations/check-conflicts', body: data);
  static Future<Map<String, dynamic>> updateReservation(String id, Map<String, dynamic> data) => _map('PATCH', '/reservations/$id', body: data);
  static Future<Map<String, dynamic>> confirmReservation(String id) => _map('POST', '/reservations/$id/confirm');
  static Future<Map<String, dynamic>> cancelReservation(String id, {String? reason}) => _map('POST', '/reservations/$id/cancel', query: {'reason': ?reason});
  static Future<Map<String, dynamic>> checkIn(String id) => _map('POST', '/reservations/$id/check-in');
  static Future<Map<String, dynamic>> checkOut(String id) => _map('POST', '/reservations/$id/check-out');
  static Future<Map<String, dynamic>?> fetchFinancialTimeline(String id) => _map('GET', '/reservations/$id/financial-timeline');
  static Future<Map<String, dynamic>> generateGuestForm(String id) => _map('POST', '/reservations/$id/guest-form');
  static Future<List<dynamic>> fetchGuestSubmissions({String? statusFilter}) => _list('/guest-forms/submissions', query: {'status_filter': ?statusFilter});
  static Future<Map<String, dynamic>> reviewGuestSubmission(String id, String action, {String? notes}) => _map('POST', '/guest-form-submissions/$id/review', body: {'action': action, 'review_notes': notes, 'update_guest_profile': true});
  static Future<void> revokeToken(String token) async { await request('POST', '/guest-forms/tokens/$token/revoke'); }
  static Future<Map<String, dynamic>> fetchGoogleAccountStatus() => _map('GET', '/integrations/google/status');
  static Future<String> getGoogleAuthorizationUrl() async => (await _map('GET', '/integrations/google/authorize'))['authorization_url'] as String;
  static Future<void> disconnectGoogleAccount() async { await request('DELETE', '/integrations/google/connection'); }
  static Future<Map<String, dynamic>> fetchGoogleFormsStatus() => _map('GET', '/guest-forms/google/status');
  static Future<Map<String, dynamic>> linkGoogleForm(String form, {String? propertyId}) => _map('PUT', '/guest-forms/google/config', body: {'form': form, 'property_id': ?propertyId});
  static Future<void> unlinkGoogleForm() async { await request('DELETE', '/guest-forms/google/config'); }
  static Future<Map<String, dynamic>> syncGoogleForms() => _map('POST', '/guest-forms/google/sync');
  static Future<List<dynamic>> fetchGoogleFormResponses({String? syncStatus, String? matchStatus, int limit = 100}) => _list('/guest-forms/google/responses', query: {'sync_status': ?syncStatus, 'match_status': ?matchStatus, 'limit': '$limit'});
  static Future<Map<String, dynamic>> fetchGoogleFormResponse(String id) => _map('GET', '/guest-forms/google/responses/$id');
  static Future<Map<String, dynamic>> assignGoogleFormResponse(String id, String reservationId) => _map('POST', '/guest-forms/google/responses/$id/assign', body: {'reservation_id': reservationId});
  static Future<Map<String, dynamic>> fetchNotificationSummary() => _map('GET', '/notifications/summary');
  static Future<List<dynamic>> fetchNotifications({bool unreadOnly = false, int limit = 30}) => _list('/notifications', query: {'unread_only': '$unreadOnly', 'limit': '$limit'});
  static Future<void> markNotificationRead(String id) async { await request('POST', '/notifications/$id/read'); }
  static Future<void> markAllNotificationsRead() async { await request('POST', '/notifications/read-all'); }
  static Future<List<dynamic>> fetchInvoices({String? statusFilter}) => _list('/invoices', query: {'status_filter': ?statusFilter});
  static Future<Map<String, dynamic>?> fetchInvoice(String id) => _map('GET', '/invoices/$id');
  static Future<Map<String, dynamic>> createInvoice(String id, Map<String, dynamic> data) => _map('POST', '/reservations/$id/invoices', body: data);
  static Future<Map<String, dynamic>> updateInvoice(String id, Map<String, dynamic> data) => _map('PATCH', '/invoices/$id', body: {...data, 'force_edit': true});
  static Future<Map<String, dynamic>> issueInvoice(String id) => _map('POST', '/invoices/$id/issue');
  static Future<Map<String, dynamic>> exportInvoice(String id, String format, {String? layoutStyle}) =>
      _map('POST', '/invoices/$id/export', body: {'format': format, 'layout_style': ?layoutStyle});
  static Future<Map<String, dynamic>> sendInvoice(String id, String channel, String recipient, {String? message, String? layoutStyle}) => _map('POST', '/invoices/$id/send', body: {'channel': channel, 'recipient': recipient, 'custom_message': message, 'layout_style': ?layoutStyle});
  static Future<List<dynamic>> fetchPayments({String? reservationId}) => _list('/payments', query: {'reservation_id': ?reservationId});
  static Future<Map<String, dynamic>> recordPayment(Map<String, dynamic> data) => _map('POST', '/payments', body: data);
  static Future<List<dynamic>> fetchReceipts({String? reservationId}) => _list('/payments/receipts', query: {'reservation_id': ?reservationId});
  static Future<Map<String, dynamic>> updateReceipt(String id, Map<String, dynamic> data) => _map('PATCH', '/payments/receipts/$id', body: data);
  static Future<Map<String, dynamic>> exportReceipt(String id, {String format = 'pdf', String? layoutStyle}) =>
      _map('POST', '/payments/receipts/$id/export', body: {'format': format, 'layout_style': ?layoutStyle});
  static Future<Uint8List> downloadBytes(String apiPath) async => (await _response('GET', apiPath.startsWith('http') ? Uri.parse(apiPath) : Uri.parse('$baseUrl$apiPath'))).bodyBytes;
  static Future<String> propertyShareLink(String propertyId) async {
    final response = await _map('GET', '/properties/$propertyId/share-link');
    return response['url'] as String;
  }
  static Future<Uint8List> downloadExpensesCsv({String? propertyId, String? category}) async => (await _response('GET', Uri.parse('$baseUrl/finances/expenses/export').replace(queryParameters: {'property_id': ?propertyId, if (category != null && category != 'All') 'category': category}))).bodyBytes;
  static Future<List<dynamic>> fetchTemplates() => _list('/templates');
  static Future<Map<String, dynamic>> updateTemplate(String id, Map<String, dynamic> data) => _map('PATCH', '/templates/$id', body: data);
  static Future<Map<String, dynamic>> createTemplate(Map<String, dynamic> data) => _map('POST', '/templates', body: data);
  static Future<Uint8List> previewDocumentTemplate(
    Map<String, dynamic> design, {
    String kind = 'invoice',
  }) async => (await _response(
    'POST',
    Uri.parse('$baseUrl/templates/preview').replace(queryParameters: {'kind': kind}),
    body: design,
  )).bodyBytes;
  static Future<Map<String, dynamic>> applyTemplateToDocuments(String id) => _map('POST', '/templates/$id/apply');
  static Future<List<dynamic>> fetchDocuments({String? reservationId, String? docType}) => _list('/documents', query: {'reservation_id': ?reservationId, 'document_type': ?docType});
  static Future<List<dynamic>> fetchAuditLogs() => _list('/audit-logs');
  static Future<Map<String, dynamic>> fetchProfile() => _map('GET', '/auth/me');
  static Future<void> uploadProfileAvatar(List<int> bytes, String filename) async {
    final session = authToken;
    final profile = await upload('/auth/avatar', bytes, filename);
    if (authToken == session) {
      profileAvatar.value = mediaUrl(profile['avatar_url']);
    }
  }

  static Future<void> removeProfileAvatar() async {
    final session = authToken;
    final profile = await _map('DELETE', '/auth/avatar');
    if (authToken == session) {
      profileAvatar.value = mediaUrl(profile['avatar_url']);
    }
  }

  static Future<Map<String, dynamic>> fetchSubscription() => _map('GET', '/subscription');
  static Future<List<dynamic>> fetchTasks({String? status, String? kind, String? propertyId}) => _list('/tasks', query: {'status': ?status, 'kind': ?kind, 'property_id': ?propertyId});
  static Future<Map<String, dynamic>> fetchToday() => _map('GET', '/tasks/today');
  static Future<Map<String, dynamic>> createTask(Map<String, dynamic> data) => _map('POST', '/tasks', body: data);
  static Future<Map<String, dynamic>> updateTask(String id, Map<String, dynamic> data) => _map('PATCH', '/tasks/$id', body: data);
  static Future<Uint8List> taskPhoto(String task, String message) async {
    final response = await _response('GET', Uri.parse('$baseUrl/tasks/$task/photos/$message'));
    if (response.statusCode != 200 || response.headers['content-type'] != 'image/jpeg') {
      throw const ApiException(0, 'Unable to open this photo.');
    }
    return response.bodyBytes;
  }

  static Future<List<dynamic>> fetchTaskMessages(String id) => _list('/tasks/$id/messages');
  static Future<Map<String, dynamic>> sendTaskMessage(String id, String message) =>
      _map('POST', '/tasks/$id/messages', body: {'body': message});
  static Future<void> deleteTask(String id) async { await request('DELETE', '/tasks/$id'); }
  static Future<List<dynamic>> fetchGuests({String search = ''}) => _list('/guests', query: {'search': search});
  static Future<Map<String, dynamic>> fetchGuest(String id) => _map('GET', '/guests/$id');
  static Future<Map<String, dynamic>> updateGuest(String id, Map<String, dynamic> data) => _map('PATCH', '/guests/$id', body: data);
  static Future<List<dynamic>> fetchExternalBlocks({String? start, String? end}) => _list('/properties/external-blocks', query: {'start': ?start, 'end': ?end});
  static Future<Map<String, dynamic>> requestClosure(String password) =>
      _map('POST', '/auth/account/closure-request',
          body: {'confirm': 'REQUEST DELETION', 'password': password});
  static Future<Map<String, dynamic>> withdrawClosure() =>
      _map('POST', '/auth/account/closure-withdraw');
  static Future<Map<String, dynamic>> deleteAccount({String? password}) => _map('POST', '/auth/account/delete', body: {'confirm': 'DELETE', 'password': ?password});
  static Future<Map<String, dynamic>> logoutAllDevices() => _map('POST', '/auth/logout-all');
  static String mediaUrl(dynamic value) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return '';
    final uri = Uri.tryParse(text);
    if (uri != null && uri.hasScheme) return text;
    return Uri.parse(baseUrl).resolve(text).toString();
  }

  /// Shareable iCal export link. The backend requires the per-property token,
  /// so links copied for Airbnb/Booking.com/WhatsApp must include it.
  static String propertyFeedUrl(dynamic property) {
    final id = property is Map ? property['id']?.toString() ?? '' : '';
    final token = property is Map
        ? property['ical_feed_token']?.toString() ?? ''
        : '';
    final uri = Uri.parse('$baseUrl/properties/$id/feed.ics');
    if (token.isEmpty) return uri.toString();
    return uri.replace(queryParameters: {'token': token}).toString();
  }

  // --- Subscription & billing (DB-driven plans; prices are never hardcoded) ---
  static Future<Map<String, dynamic>> fetchSubscriptionDetails() => _map('GET', '/subscription');
  static Future<List<dynamic>> fetchSubscriptionPlans() => _list('/subscription/plans');
  static Future<Map<String, dynamic>> startProTrial() => _map('POST', '/subscription/trial');
  static Future<Map<String, dynamic>> getPlanChangeQuote({required String plan, required String billingPeriod}) => _map('POST', '/subscription/change', body: {'plan': plan, 'billing_period': billingPeriod});
  static Future<Map<String, dynamic>> downgradeToStarter() => _map('POST', '/subscription/downgrade');
  static Future<Map<String, dynamic>> selectActiveProperties(List<String> keepPropertyIds) => _map('POST', '/subscription/properties/select-active', body: {'keep_property_ids': keepPropertyIds});
  static Future<Map<String, dynamic>> cancelSubscriptionAutoRenew() => _map('POST', '/subscription/cancel');
  static Future<Map<String, dynamic>> submitManualSubscriptionPayment({required String plan, required String billingPeriod, required String phoneNumber, required String receiptReference}) => _map('POST', '/subscription/manual-payment', body: {'plan': plan, 'billing_period': billingPeriod, 'phone_number': phoneNumber, 'receipt_reference': receiptReference});
  static Future<List<dynamic>> fetchSubscriptionPayments() => _list('/subscription/payments');
static Future<Uint8List> downloadSubscriptionReceipt(String paymentId) => downloadBytes('/subscription/payments/$paymentId/receipt');
  static Future<Map<String, dynamic>> initiateSubscriptionStkPush({required String plan, required String billingPeriod, required String phoneNumber}) => _map('POST', '/daraja/stk-push/initiate', body: {'plan': plan, 'billing_period': billingPeriod, 'phone_number': phoneNumber});
  static Future<Map<String, dynamic>> fetchDarajaStatus() => _map('GET', '/daraja/status');

  // --- Property gallery ---
  static Future<Map<String, dynamic>> uploadPropertyGalleryImage(String propertyId, List<int> bytes, String filename) => upload('/properties/$propertyId/gallery', bytes, filename);
  static Future<Map<String, dynamic>> deletePropertyGalleryImage(String propertyId, String imageUrl) => _map('DELETE', '/properties/$propertyId/gallery', query: {'image_url': imageUrl});
  static Future<Map<String, dynamic>> reorderPropertyGallery(String propertyId, List<String> imageUrls) => _map('POST', '/properties/$propertyId/gallery/reorder', body: {'image_urls': imageUrls});
  static Future<Map<String, dynamic>> setPropertyCoverImage(String propertyId, String imageUrl) => _map('POST', '/properties/$propertyId/gallery/cover', body: {'image_url': imageUrl});

  // --- Organization branding & staff ---
  static Future<Map<String, dynamic>> fetchBranding() => _map('GET', '/organization/branding');
  static Future<Map<String, dynamic>> uploadOrganizationLogo(List<int> bytes, String filename) => upload('/organization/logo', bytes, filename);
  static Future<void> removeOrganizationLogo() async { await request('DELETE', '/organization/logo'); }
  static Future<Map<String, dynamic>> fetchStaff() => _map('GET', '/organization/staff');
  static Future<Map<String, dynamic>> inviteStaffMember({required String email, required String fullName, required String role, required List<String> permissions}) => _map('POST', '/organization/staff/invite', body: {'email': email, 'full_name': fullName, 'role': role, 'permissions': permissions});
  static Future<Map<String, dynamic>> updateStaffMember(String hostId, Map<String, dynamic> data) => _map('PATCH', '/organization/staff/$hostId', body: data);
  static Future<void> deactivateStaffMember(String hostId) async { await request('DELETE', '/organization/staff/$hostId'); }
  static Future<void> revokeStaffInvite(String inviteId) async { await request('DELETE', '/organization/staff/invites/$inviteId'); }

  // --- Financial reports ---
  static Future<Map<String, dynamic>> fetchFinancialReport({String period = 'monthly', String? startDate, String? endDate, String? propertyId}) => _map('GET', '/finances/reports', query: {'period': period, 'start_date': ?startDate, 'end_date': ?endDate, 'property_id': ?propertyId});
  static Future<Uint8List> downloadFinancialReport({String format = 'csv', String period = 'monthly', String? startDate, String? endDate, String? propertyId}) async {
    final uri = Uri.parse('$baseUrl/finances/reports/export').replace(queryParameters: {'format': format, 'period': period, 'start_date': ?startDate, 'end_date': ?endDate, 'property_id': ?propertyId});
    return (await _response('GET', uri)).bodyBytes;
  }

  // --- Super Admin dashboard ---
  static Future<Map<String, dynamic>> fetchAdminDashboard() => _map('GET', '/admin/dashboard');
static Future<Map<String, dynamic>> fetchAdminSession() => _map('GET', '/admin/session');
  static Future<Map<String, dynamic>> fetchAdminBootstrapStatus() => _map('GET', '/admin/bootstrap');
  static Future<List<dynamic>> fetchAdminOrganizations({String? search, String? status}) => _list('/admin/organizations', query: {'search': ?search, 'status': ?status});
  static Future<Map<String, dynamic>> fetchAdminOrganization(String orgId) => _map('GET', '/admin/organizations/$orgId');
  static Future<List<dynamic>> fetchAdminUsers({String? search, String? orgId}) => _list('/admin/users', query: {'search': ?search, 'org_id': ?orgId});
  static Future<List<dynamic>> fetchAdminSubscriptions() => _list('/admin/subscriptions');
  static Future<Map<String, dynamic>> updateAdminSubscription(Map<String, dynamic> data) => _map('PUT', '/admin/subscriptions', body: data);
  static Future<List<dynamic>> fetchAdminPayments({String? status, String? orgId}) => _list('/admin/payments', query: {'status': ?status, 'org_id': ?orgId});
  static Future<List<dynamic>> fetchAdminAuditLogs({String? orgId, int limit = 200}) => _list('/admin/audit-logs', query: {'org_id': ?orgId, 'limit': '$limit'});
  static Future<Map<String, dynamic>> adminOrganizationAction(String orgId, String action, String reason, {int? days}) => _map('POST', '/admin/organizations/$orgId/action', body: {'organization_id': orgId, 'action': action, 'reason': reason, 'days': ?days});
  static Future<List<dynamic>> fetchAdminProperties({String? orgId, String? status, String? search}) => _list('/admin/properties', query: {'org_id': ?orgId, 'status': ?status, 'search': ?search});
  static Future<Map<String, dynamic>> fetchAdminRevenue({String? startDate, String? endDate}) => _map('GET', '/admin/revenue', query: {'start_date': ?startDate, 'end_date': ?endDate});
  static Future<Uint8List> downloadAdminRevenueCsv({String? startDate, String? endDate}) async {
    final uri = Uri.parse('$baseUrl/admin/revenue/export').replace(queryParameters: {'start_date': ?startDate, 'end_date': ?endDate});
    return (await _response('GET', uri)).bodyBytes;
  }
  static Future<List<dynamic>> fetchAdminPlans() => _list('/admin/plans');
  static Future<Map<String, dynamic>> createAdminPlan(Map<String, dynamic> data) => _map('POST', '/admin/plans', body: data);
  static Future<Map<String, dynamic>> updateAdminPlan(String planId, Map<String, dynamic> data) => _map('PUT', '/admin/plans/$planId', body: data);
  static Future<void> deleteAdminPlan(String planId) async { await request('DELETE', '/admin/plans/$planId'); }
  static Future<List<dynamic>> fetchAdminSettings() => _list('/admin/settings');
  static Future<Map<String, dynamic>> updateAdminSetting(String key, dynamic value, {String? description}) => _map('PUT', '/admin/settings/$key', body: {'value': value, 'description': ?description});
  static Future<void> deleteAdminSetting(String key) async { await request('DELETE', '/admin/settings/$key'); }
  static Future<Map<String, dynamic>> fetchAdminReports() => _map('GET', '/admin/reports');
  static Future<List<dynamic>> fetchAdminManualPayments({String? status}) => _list('/admin/payments/manual', query: {'status': ?status});
  static Future<Map<String, dynamic>> verifyAdminManualPayment(String paymentId, {required String decision, required String reason, num? approvedAmount}) => _map('POST', '/admin/payments/$paymentId/verify', body: {'decision': decision, 'reason': reason, 'approved_amount': ?approvedAmount});
  static Future<Map<String, dynamic>> extendAdminTrial(String orgId, {int days = 7}) => _map('POST', '/admin/subscriptions/$orgId/trial/extend', query: {'days': '$days'});
  static Future<Map<String, dynamic>> revokeAdminTrial(String orgId) => _map('POST', '/admin/subscriptions/$orgId/trial/revoke');
  static Future<Uint8List> downloadAdminOrganizationExport(String orgId) async => (await _response('GET', Uri.parse('$baseUrl/admin/organizations/$orgId/export'))).bodyBytes;
}
