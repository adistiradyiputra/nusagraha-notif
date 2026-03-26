import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../data/repositories/hps_approval_repository_impl.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../data/repositories/voucher_approval_repository_impl.dart';
import '../models/notification_model.dart';
import '../models/surat_masuk_timeline_model.dart';
import '../models/surat_masuk_detail_model.dart';
import '../models/surat_keluar_timeline_model.dart';
import '../models/disposisi_list_model.dart';
import '../models/surat_keluar_model.dart';

class ApprovalNotificationsService {
  static const prefsKeySeenIds = 'approval_notifications_seen_ids_v2';
  // ... existing code ...

  static Future<Set<String>> getSeenIds() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(prefsKeySeenIds) ?? const <String>[];
    return list.toSet();
  }

  static Future<void> _setSeenIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefsKeySeenIds, ids.toList());
  }

  /// Menentukan submodul Nusareka dari judul/body notifikasi.
  /// Mengembalikan null jika bukan notifikasi Nusareka (surat/disposisi).
  static String? _deriveNusarekaSubModule(String title, String body) {
    final t = title.toLowerCase();
    final b = body.toLowerCase();
    final combined = '$t $b';

    if (!combined.contains('disposisi') &&
        !combined.contains('surat masuk') &&
        !combined.contains('surat keluar') &&
        !combined.contains('surat dikirim') &&
        !combined.contains('dikembalikan') &&
        !combined.contains('koreksi surat') &&
        !combined.contains('filing') &&
        !combined.contains('pengarsipan')) {
      return null;
    }

    // Urutan: spesifik dulu. "Anda menerima surat" = penerima surat → Surat Masuk (bukan Surat Keluar)
    // Ini menangani notif lama yang dikirim dengan title "Surat Keluar" tapi body "Anda menerima surat"
    if (combined.contains('anda menerima surat')) {
      return 'Surat Masuk';
    }
    if (combined.contains('surat masuk') || combined.contains('disposisi surat masuk')) {
      return 'Surat Masuk';
    }
    if (combined.contains('surat keluar') || combined.contains('surat dikirim')) {
      return 'Surat Keluar';
    }
    if (combined.contains('dikembalikan') && combined.contains('pemeriksa')) {
      return 'Koreksi Surat';
    }
    if (combined.contains('koreksi surat')) {
      return 'Koreksi Surat';
    }
    if (combined.contains('disposisi dikembalikan') || combined.contains('dikembalikan')) {
      return 'Disposisi';
    }
    if (combined.contains('disposisi')) {
      return 'Disposisi';
    }
    if (combined.contains('filing') || combined.contains('pengarsipan')) {
      return 'Filing';
    }

    return 'Disposisi'; // fallback
  }

  /// Coba ekstrak sm_id atau sk_id dari body (fallback bila payload kosong).
  static String? _extractIdFromBody(String title, String body) {
    final combined = '$title $body';
    final smMatch = RegExp(r'sm_id[=:]\s*(\d+)', caseSensitive: false).firstMatch(combined);
    if (smMatch != null) return smMatch.group(1);
    final skMatch = RegExp(r'sk_id[=:]\s*(\d+)', caseSensitive: false).firstMatch(combined);
    if (skMatch != null) return skMatch.group(1);
    final urlSm = RegExp(r'/surat-masuk/(\d+)').firstMatch(combined);
    if (urlSm != null) return urlSm.group(1);
    final urlSk = RegExp(r'/surat-keluar[^/]*/(\d+)').firstMatch(combined);
    if (urlSk != null) return urlSk.group(1);
    return null;
  }

  /// Ekstrak document ID (sm_id, sk_id) dari payload data notifikasi Nusareka.
  static String? _extractNusarekaDocumentId(Map<String, dynamic> data) {
    final keys = ['id', 'sm_id', 'sk_id', 'document_id', 'smId', 'skId', 'sd_id'];
    for (final k in keys) {
      final v = data[k]?.toString().trim();
      if (v != null && v.isNotEmpty && v != '0') return v;
    }
    return null;
  }

  /// Mengekstrak nama pengirim dari payload data notifikasi.
  /// Field yang didukung: from_name, fromName, sender, sender_name, pendispo_nama, pengirim_nama, dari.
  static String? _extractSenderName(Map<String, dynamic>? itemData) {
    if (itemData == null) return null;
    final keys = ['from_name', 'fromName', 'sender', 'sender_name', 'pendispo_nama', 'pengirim_nama', 'dari', 'nama_pengirim'];
    for (final k in keys) {
      final v = itemData[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  /// Membuat pesan notifikasi Nusareka dengan nama pengirim.
  /// Format: baris baru sebelum nama agar tampil rapih (nama di-bold di UI).
  static String _buildNusarekaMessage(String body, String? sender, String title) {
    if (sender == null || sender.isEmpty) return body;
    final lower = body.toLowerCase();
    if (lower.contains('dari $sender'.toLowerCase())) return body;
    if (lower.contains('oleh $sender'.toLowerCase())) return body;
    if (RegExp(r'dari\s+[\w\s.,]+', caseSensitive: false).hasMatch(body)) return body;
    if (RegExp(r'oleh\s+pemeriksa\s+[\w\s.,]+', caseSensitive: false).hasMatch(body)) return body;
    final colonIdx = body.indexOf(':');
    // "Surat anda dikembalikan oleh pemeriksa" → baris baru + nama
    if (lower.contains('dikembalikan') && lower.contains('pemeriksa')) {
      final idx = body.toLowerCase().indexOf('oleh pemeriksa');
      if (idx >= 0) {
        final insertAt = idx + 'oleh pemeriksa'.length;
        return '${body.substring(0, insertAt).trim()}\n$sender${body.substring(insertAt)}';
      }
    }
    // "Anda menerima disposisi/surat" → baris baru + "Dari: [nama]" sebelum ":"
    if (colonIdx > 0) {
      return '${body.substring(0, colonIdx).trim()}\nDari: $sender${body.substring(colonIdx)}';
    }
    return '$body\nDari: $sender';
  }

  /// Tipe notifikasi untuk menentukan field mana yang di-fetch dari API.
  static String _getSenderContext(String title, String body, String subModule) {
    final t = title.toLowerCase();
    final b = body.toLowerCase();
    final combined = '$t $b';
    if (combined.contains('dikembalikan') && combined.contains('pemeriksa')) return 'pemeriksa';
    if (combined.contains('menerima disposisi')) return 'pendispo';
    if (combined.contains('surat masuk') && !combined.contains('disposisi')) return 'asal';
    if (combined.contains('menerima surat')) return 'asal';
    if (subModule == 'Surat Masuk' && !combined.contains('disposisi')) return 'asal';
    // Koreksi Surat: konseptor kirim ke pemeriksa → pengirim = konseptor
    if (subModule == 'Koreksi Surat') return 'konseptor';
    if (subModule == 'Surat Keluar') return 'pemeriksa';
    if (subModule == 'Disposisi') return 'pendispo';
    return 'pendispo';
  }

  /// Fetch nama pengirim dari list API bila documentId tidak ada (fallback).
  /// [bodyHint] untuk match disposisi by perihal (hal) agar lebih akurat.
  static Future<String?> _fetchSenderFromList(
    String subModuleName, {
    String? bodyHint,
  }) async {
    try {
      if (subModuleName == 'Surat Masuk' || subModuleName == 'Disposisi') {
        final response = await ApiService.getNusareka(
          '${ApiConstants.nusarekaSuratMasukDisposisiEndpoint}?page=1&limit=30',
        );
        final data = _parseDisposisiListResponse(response);
        if (bodyHint != null && bodyHint.trim().isNotEmpty) {
          final hint = bodyHint.toLowerCase();
          final hintWords = hint.split(RegExp(r'\s+')).where((w) => w.length >= 3).toList();
          for (final item in data) {
            final hal = item.hal.toLowerCase();
            final noSurat = item.noSurat.toLowerCase();
            final match = hal.contains(hint) || noSurat.contains(hint) ||
                hintWords.any((w) => hal.contains(w) || noSurat.contains(w));
            if (match) {
              final nama = item.pendispoNama?.trim();
              if (nama != null && nama.isNotEmpty) return nama;
            }
          }
        }
        for (final item in data) {
          final nama = item.pendispoNama?.trim();
          if (nama != null && nama.isNotEmpty) return nama;
        }
      } else if (subModuleName == 'Surat Keluar' || subModuleName == 'Koreksi Surat') {
        final response = await ApiService.getNusareka(
          '${ApiConstants.nusarekaSuratKeluarEndpoint}?page=1&limit=10',
        );
        final data = _parseSuratKeluarListResponse(response);
        for (final item in data) {
          final nama = item.konseptor?.trim();
          if (nama != null && nama.isNotEmpty) return nama;
        }
      }
    } catch (_) {}
    return null;
  }

  static List<DisposisiListItem> _parseDisposisiListResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return [];
    final result = response['result'];
    if (result is! Map<String, dynamic>) return [];
    final data = result['data'];
    if (data is! List) return [];
    return data.whereType<Map<String, dynamic>>().map(DisposisiListItem.fromJson).toList();
  }

  static List<SuratKeluarItem> _parseSuratKeluarListResponse(dynamic response) {
    if (response is! Map<String, dynamic>) return [];
    final result = response['result'];
    if (result is Map<String, dynamic>) {
      final data = result['data'];
      if (data is List) {
        return data.whereType<Map<String, dynamic>>().map(SuratKeluarItem.fromJson).toList();
      }
    }
    return [];
  }

  /// Fetch nama pengirim dari API Nusareka (timeline/disposisi/surat keluar).
  static Future<String?> _fetchNusarekaSenderFromApi(
    String subModuleName,
    String? documentId,
    String title,
    String body,
  ) async {
    if (documentId == null || documentId.trim().isEmpty) {
      final hint = _extractPerihalHint(body);
      return _fetchSenderFromList(subModuleName, bodyHint: hint);
    }
    final ctx = _getSenderContext(title, body, subModuleName);
    try {
      if (subModuleName == 'Surat Keluar' || subModuleName == 'Koreksi Surat') {
        final endpoint = '${ApiConstants.nusarekaSuratKeluarViewPath}/$documentId';
        final response = await ApiService.getNusareka(endpoint);
        final result = response['result'];
        dynamic detail;
        if (result is Map<String, dynamic>) {
          detail = result['detail'] ?? result;
          if (detail is Map<String, dynamic>) {
            if (ctx == 'konseptor') {
              final konseptor = detail['konseptor']?.toString().trim() ??
                  detail['sk_konseptor']?.toString().trim();
              if (konseptor != null && konseptor.isNotEmpty) return konseptor;
            }
            if (ctx == 'pemeriksa') {
              final pm = detail['sk_pemeriksa'];
              if (pm is List && pm.isNotEmpty) {
                for (final p in pm) {
                  if (p is Map<String, dynamic>) {
                    final nama = p['nama']?.toString().trim();
                    if (nama != null && nama.isNotEmpty) return nama;
                  }
                }
              }
            }
            final konseptor = detail['konseptor']?.toString().trim() ??
                detail['sk_konseptor']?.toString().trim();
            if (konseptor != null && konseptor.isNotEmpty) return konseptor;
          }
        }
        if (ctx == 'pemeriksa') {
          try {
            final timelineEndpoint =
                '${ApiConstants.nusarekaSuratKeluarEndpoint}/timeline/$documentId';
            final timelineResp = await ApiService.getNusareka(timelineEndpoint);
            final items = SuratKeluarTimelineItem.fromApiResponse(timelineResp);
            if (items.isNotEmpty) {
              for (int i = items.length - 1; i >= 0; i--) {
                final nama = items[i].nama.trim();
                if (nama.isNotEmpty) return nama;
              }
            }
          } catch (_) {}
        }
      } else if (subModuleName == 'Surat Masuk' || subModuleName == 'Disposisi') {
        if (ctx == 'asal') {
          final endpoint = '${ApiConstants.nusarekaSuratMasukEndpoint}/$documentId';
          try {
            final response = await ApiService.getNusareka(endpoint);
            final detail = SuratMasukDetail.fromApiResponse(response);
            final asal = detail?.asal?.trim();
            if (asal != null && asal.isNotEmpty) return asal;
          } catch (_) {}
        }
        final endpoint = '${ApiConstants.nusarekaSuratMasukEndpoint}/timeline/$documentId';
        final response = await ApiService.getNusareka(endpoint);
        final items = SuratMasukTimelineItem.fromApiResponse(response);
        if (items.isNotEmpty) {
          for (int i = items.length - 1; i >= 0; i--) {
            final nama = items[i].namaPendispo?.trim();
            if (nama != null && nama.isNotEmpty) return nama;
            final n = items[i].nama.trim();
            if (n.isNotEmpty) return n;
          }
        }
      }
    } catch (_) {}
    return _fetchSenderFromList(subModuleName, bodyHint: _extractPerihalHint(body));
  }

  /// Ekstrak perihal/hal dari body untuk matching disposisi (teks setelah :).
  static String? _extractPerihalHint(String body) {
    if (body.isEmpty) return null;
    final colonIdx = body.indexOf(':');
    if (colonIdx >= 0 && colonIdx < body.length - 1) {
      final after = body.substring(colonIdx + 1).trim();
      if (after.length >= 3) return after;
    }
    return body.length >= 3 ? body : null;
  }

  static String _fmtDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final yyyy = d.year.toString();
    final hh = d.hour.toString().padLeft(2, '0');
    final mi = d.minute.toString().padLeft(2, '0');
    final ss = d.second.toString().padLeft(2, '0');
    return '$dd/$mm/$yyyy $hh:$mi:$ss';
  }

  static Future<List<NotificationModel>> fetchApprovalNotifications() async {
    final seen = await getSeenIds();

    final hpsRepo = HpsApprovalRepositoryImpl();
    final ppabRepo = PpabApprovalRepositoryImpl();

    // Perlu Aksi di halaman notifikasi hanya untuk NUSAPROC (HPS + PPAB)
    // untuk menghindari loading sangat lama karena modul lain (SPP, Voucher).
    final hps = await hpsRepo.getNeedApprovalList();
    final ppab = await ppabRepo.getNeedApprovalList();

    final List<NotificationModel> res = [];

    for (final x in hps) {
      final id = 'hps:${x.id}';
      final title = (x.documentNum ?? '').trim().isNotEmpty
          ? x.documentNum!.trim()
          : 'HPS #${x.id}';
      final firstItem = x.items.isNotEmpty ? x.items.first.deskripsi : '';
      final msg = x.description.isNotEmpty
          ? x.description
          : (firstItem.isNotEmpty ? firstItem : '-');
      final t = x.dispoTime ?? x.createdAt;
      res.add(
        NotificationModel(
          id: id,
          title: title,
          message: msg,
          time: _fmtDate(t),
          isRead: seen.contains(id),
          moduleName: 'NUSAPROC',
          subModuleName: 'HPS',
          documentId: x.id.toString(), // Add document ID
        ),
      );
    }

    for (final x in ppab) {
      final id = 'ppab:${x.id}';
      final title = (x.documentNum ?? '').trim().isNotEmpty
          ? x.documentNum!.trim()
          : 'PPAB #${x.id}';
      final firstItem = x.items.isNotEmpty ? x.items.first.deskripsi : '';
      final msg = x.description.isNotEmpty
          ? x.description
          : (firstItem.isNotEmpty ? firstItem : '-');
      final t = x.dispoTime ?? x.createdAt;
      res.add(
        NotificationModel(
          id: id,
          title: title,
          message: msg,
          time: _fmtDate(t),
          isRead: seen.contains(id),
          moduleName: 'NUSAPROC',
          subModuleName: 'PR & PPAB',
          documentId: x.id.toString(),
        ),
      );
    }

    // newest first
    res.sort((a, b) => b.time.compareTo(a.time));
    return res;
  }

  /// Perlu Aksi Nusafina (SPP + Voucher) untuk tab NUSAFINA di halaman notifikasi.
  /// Dipanggil hanya ketika tab NUSAFINA dipilih agar tidak memperlambat tab lain.
  static Future<List<NotificationModel>> fetchNusafinaNotifications() async {
    final seen = await getSeenIds();

    final sppRepo = SppApprovalRepositoryImpl();
    final voucherRepo = VoucherApprovalRepositoryImpl();

    final spp = await sppRepo.getNeedApprovalList();
    final voucher = await voucherRepo.getNeedActionList();

    final List<NotificationModel> res = [];

    for (final x in spp) {
      final id = 'spp:${x.id}';
      final title = (x.documentNum ?? '').trim().isNotEmpty
          ? x.documentNum!.trim()
          : 'SPP #${x.id}';
      final firstItem = x.items.isNotEmpty ? x.items.first.deskripsi : '';
      final msg = x.description.isNotEmpty
          ? x.description
          : (firstItem.isNotEmpty ? firstItem : '-');
      final t = x.dispoTime ?? x.createdAt;
      res.add(
        NotificationModel(
          id: id,
          title: title,
          message: msg,
          time: _fmtDate(t),
          isRead: seen.contains(id),
          moduleName: 'NUSAFINA',
          subModuleName: 'SPP',
          documentId: x.id.toString(),
        ),
      );
    }

    for (final x in voucher) {
      final id = 'voucher:${x.id}';
      final title = 'Voucher #${x.id}';
      final msg = x.description.isNotEmpty ? x.description : '-';
      final t = x.createdAt;
      res.add(
        NotificationModel(
          id: id,
          title: title,
          message: msg,
          time: _fmtDate(t),
          isRead: seen.contains(id),
          moduleName: 'NUSAFINA',
          subModuleName: 'Voucher',
          documentId: x.id.toString(),
        ),
      );
    }

    res.sort((a, b) => b.time.compareTo(a.time));
    return res;
  }

  /// Perlu Aksi Nusareka (surat masuk, surat keluar, disposisi, koreksi, dll)
  /// di tab NUSAREKA pada halaman notifikasi.
  /// Sumber data: AeOffice API `/api/notifikasi/list` (bukan device history).
  static Future<List<NotificationModel>> fetchNusarekaPerluAksiNotifications() async {
    final seen = await getSeenIds();
    final response = await ApiService.getNusareka(
      '${ApiConstants.nusarekaNotificationListEndpoint}?limit=50&offset=0',
    );

    // Backend response format bisa berbeda-beda tergantung versi:
    // 1) { "result": { "items": [ {...}, ... ] } }
    // 2) { "result": [ {...}, ... ] }
    // 3) { "items": [ {...}, ... ] }
    // 4) { "data": [ {...}, ... ] }
    // 5) [ {...}, ... ]
    dynamic itemsDynamic;
    if (response is List) {
      itemsDynamic = response;
    } else {
      // Assume default response type Map<String, dynamic>
      final respMap = response;
      final result = respMap['result'];
      if (result is List) {
        itemsDynamic = result;
      } else if (result is Map<String, dynamic>) {
        if (result['items'] is List) {
          itemsDynamic = result['items'];
        } else if (result['data'] is List) {
          itemsDynamic = result['data'];
        }
      } else {
        if (respMap['items'] is List) {
          itemsDynamic = respMap['items'];
        } else if (respMap['data'] is List) {
          itemsDynamic = respMap['data'];
        }
      }
    }

    if (itemsDynamic == null) return [];
    final List items = itemsDynamic as List;

    final List<NotificationModel> res = [];

    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;

      final notifId = (raw['notif_id'] ?? raw['id'] ?? '').toString();

      // created_at / time field
      String? createdAtStr = raw['created_at']?.toString();
      createdAtStr ??= raw['time']?.toString();
      DateTime? createdAt;
      if (createdAtStr != null && createdAtStr.isNotEmpty) {
        try {
          createdAt = DateTime.parse(createdAtStr);
        } catch (_) {}
      }
      final timeStr = createdAt != null ? _fmtDate(createdAt) : '';

      Map<String, dynamic>? data;
      final dataRaw = raw['data'];
      if (dataRaw is Map<String, dynamic>) {
        data = dataRaw;
      } else if (dataRaw is String && dataRaw.isNotEmpty) {
        try {
          final decoded = json.decode(dataRaw);
          if (decoded is Map<String, dynamic>) {
            data = decoded;
          }
        } catch (_) {}
      }

      final content = raw['content'];
      String body = '';
      if (content is Map<String, dynamic>) {
        body = content['body']?.toString() ?? '';
      } else if (content is String && content.isNotEmpty) {
        // Backend kadang mengirim "content" sebagai JSON string,
        // kadang sebagai plain text. Tangani keduanya.
        try {
          final decoded = json.decode(content);
          if (decoded is Map<String, dynamic>) {
            body = decoded['body']?.toString() ??
                decoded['message']?.toString() ??
                decoded['content']?.toString() ??
                '';
          } else if (decoded is String) {
            body = decoded;
          }
        } catch (_) {
          body = content;
        }
      }
      // Fallback: gunakan field lain jika body masih kosong
      if (body.isEmpty) {
        body = data?['body']?.toString() ??
            data?['message']?.toString() ??
            raw['body']?.toString() ??
            '';
      }

      String title = data?['title']?.toString() ?? '';
      if (title.isEmpty) {
        title = raw['title']?.toString() ?? '';
      }

      // Tentukan modul/submodul Nusareka.
      String moduleName = 'NUSAREKA';
      String subModuleName = 'Disposisi';

      final type = data?['type']?.toString().toLowerCase();
      final screen = data?['screen']?.toString().toLowerCase() ?? '';
      if (type == 'disposisi' || screen.contains('surat_masuk')) {
        subModuleName = 'Surat Masuk';
      } else if (type == 'kirim_surat' || screen.contains('surat_keluar')) {
        subModuleName = 'Surat Keluar';
      } else {
        final derived = _deriveNusarekaSubModule(title, body);
        if (derived != null) {
          subModuleName = derived;
        }
      }

      final documentId = data != null ? _extractNusarekaDocumentId(data) : null;

      // Status read: gabungan flag dari backend + lokal (seen IDs).
      final backendRead = raw['read'] == true;
      final isReadFromSeen = seen.contains(notifId) ||
          (documentId != null &&
              documentId.trim().isNotEmpty &&
              seen.contains('nusareka:$subModuleName:${documentId.trim()}'));
      final isRead = backendRead || isReadFromSeen;

      res.add(
        NotificationModel(
          id: notifId,
          title: title,
          message: body,
          time: timeStr,
          isRead: isRead,
          moduleName: moduleName,
          subModuleName: subModuleName,
          documentId: documentId,
        ),
      );
    }

    // newest first
    res.sort((a, b) => b.time.compareTo(a.time));
    return res;
  }

  static Future<List<NotificationModel>> fetchHistoryNotifications(
    String idKar,
  ) async {
    // Get seen IDs to determine read status
    final seen = await getSeenIds();

    try {
      final url = Uri.parse(
        '${ApiConstants.deviceBaseUrl}${ApiConstants.notificationHistoryEndpoint}/$idKar?api_key=9f3c1a8d2b764e1f9a4c7e3b5d6082f1c9a7d4b3e6f1a2c8d9b4e7f3c1a8d2b',
      );
      print('Fetching history from: $url');

      final response = await http.get(url);

      if (response.statusCode == 200) {
        final body = response.body.trim();
        if (body.isEmpty) {
          print('Notification history API returned empty body');
          return [];
        }
        // Backend kadang return HTML (error/warning) bukan JSON.
        // Untuk menghindari error di UI (khususnya tab NUSAREKA),
        // kalau respons bukan JSON kita log saja dan kembalikan list kosong.
        if (!body.startsWith('{') && !body.startsWith('[')) {
          print('Notification history API returned non-JSON (e.g. HTML): ${body.length > 80 ? "${body.substring(0, 80)}..." : body}');
          return [];
        }
        Map<String, dynamic> jsonResponse;
        try {
          jsonResponse = json.decode(body) as Map<String, dynamic>;
        } catch (e) {
          print('Failed to parse notification history JSON: $e');
          return [];
        }
        if (jsonResponse['success'] == true) {
          final dynamic rawData = jsonResponse['data'];
          final List<dynamic> data =
              rawData is List ? rawData : (rawData == null ? const [] : [rawData]);
          final List<NotificationModel> res = [];
          final Set<String> uniqueKeys = {};

          for (final item in data) {
            // Parsing params to determine module and extract document ID
            String moduleName = 'General';
            String subModuleName = 'General';
            String? documentId;
            Map<String, dynamic>? itemData;

            if (item['data'] != null) {
              try {
                // Backend kadang mengirim "data" sebagai JSON string,
                // kadang sudah berupa objek Map. Tangani keduanya.
                Map<String, dynamic>? decoded;
                final rawData = item['data'];
                if (rawData is String) {
                  decoded = json.decode(rawData) as Map<String, dynamic>?;
                } else if (rawData is Map<String, dynamic>) {
                  decoded = rawData;
                }

                if (decoded != null) {
                  itemData = decoded;
                  final svc = decoded['serviceType']?.toString().toLowerCase();
                  final typ = decoded['type']?.toString().toLowerCase();
                  if (svc == 'ppab') {
                    moduleName = 'NUSAPROC';
                    subModuleName = 'PR & PPAB';
                    documentId = decoded['id']?.toString();
                  } else if (svc == 'hps') {
                    moduleName = 'NUSAPROC';
                    subModuleName = 'HPS';
                    documentId = decoded['id']?.toString();
                  } else if (svc == 'spp') {
                    moduleName = 'NUSAFINA';
                    subModuleName = 'SPP';
                    documentId = decoded['id']?.toString();
                  } else if (svc == 'nusareka' ||
                      typ == 'nusareka' ||
                      typ == 'disposisi' ||
                      typ == 'surat_masuk' ||
                      typ == 'surat_keluar' ||
                      typ == 'koreksi_surat') {
                    moduleName = 'NUSAREKA';
                    // type dari payload → submodul sesuai alur
                    if (typ == 'surat_masuk') {
                      subModuleName = 'Surat Masuk';
                    } else if (typ == 'koreksi_surat') {
                      subModuleName = 'Koreksi Surat';
                    } else {
                      subModuleName = _deriveNusarekaSubModule(
                        item['title']?.toString() ?? '',
                        item['body']?.toString() ?? '',
                      ) ?? 'Disposisi';
                    }
                    documentId = _extractNusarekaDocumentId(decoded);
                  }
                }
              } catch (_) {}
            }

            // Fallback: jika masih General, cek title/body untuk Nusareka (surat, disposisi)
            if (moduleName == 'General') {
              final title = item['title']?.toString() ?? '';
              final body = item['body']?.toString() ?? '';
              final subMod = _deriveNusarekaSubModule(title, body);
              if (subMod != null) {
                moduleName = 'NUSAREKA';
                subModuleName = subMod;
                if (documentId == null && itemData != null) {
                  documentId = _extractNusarekaDocumentId(itemData);
                }
                if (documentId == null) {
                  documentId = _extractIdFromBody(
                    item['title']?.toString() ?? '',
                    item['body']?.toString() ?? '',
                  );
                }
              }
            }

            // Fallback: jika masih General tapi title/body berisi "SPP #" → NUSAFINA/SPP
            if (moduleName == 'General' && documentId == null) {
              final titleBody = '${item['title']?.toString() ?? ''} ${item['body']?.toString() ?? ''}';
              final sppMatch = RegExp(r'SPP\s*#?\s*(\d+)').firstMatch(titleBody);
              if (sppMatch != null) {
                moduleName = 'NUSAFINA';
                subModuleName = 'SPP';
                documentId = sppMatch.group(1);
              }
            }

            // Format time if available
            String timeStr = '';
            String rawTime = ''; // For accurate deduplication down to seconds
            if (item['created_at'] != null) {
              try {
                final dt = DateTime.parse(item['created_at']);
                timeStr = _fmtDate(dt);
                rawTime =
                    item['created_at']; // Use original string which usually includes seconds
              } catch (_) {}
            }

            final title = item['title']?.toString() ?? '';
            final body = item['body']?.toString() ?? '';
            // Untuk Nusareka: tambahkan "dari [nama]" jika ada di payload
            final senderFromPayload = _extractSenderName(itemData);
            final displayMessage = moduleName == 'NUSAREKA'
                ? _buildNusarekaMessage(body, senderFromPayload, title)
                : body;
            // Nusareka: tampilkan semua (Surat Masuk, Disposisi, Surat Keluar, Koreksi Surat)
            // termasuk: konseptor kirim ke pemeriksa, pemeriksa terima, konseptor terima balik,
            // penerima surat dari pemeriksa, disposisi dari orang lain.

            // Include rawTime (with seconds) in uniqueness check
            final uniqueKey = '${title}_${body}_$rawTime';

            if (!uniqueKeys.contains(uniqueKey)) {
              uniqueKeys.add(uniqueKey);

              final id = item['id']?.toString() ?? '';
              // Nusareka: juga cek nusareka:SubModule:documentId (dari push notification tap)
              final isReadNusareka = moduleName == 'NUSAREKA' &&
                  documentId != null &&
                  documentId.trim().isNotEmpty &&
                  seen.contains('nusareka:$subModuleName:${documentId.trim()}');
              final isRead = seen.contains(id) || isReadNusareka;
              res.add(
                NotificationModel(
                  id: id,
                  title: title,
                  message: displayMessage,
                  time: timeStr,
                  isRead: isRead,
                  moduleName: moduleName,
                  subModuleName: subModuleName,
                  documentId: documentId,
                ),
              );
            }
          }
          // Enrich NUSAREKA notifications: fetch sender dari API jika belum ada di payload
          final needsEnrichment = (NotificationModel n) {
            if (n.moduleName != 'NUSAREKA') return false;
            final m = n.message.toLowerCase();
            if (m.contains('dikembalikan') && m.contains('pemeriksa')) {
              return !RegExp(r'oleh\s+pemeriksa\s+[\w\s.,]+', caseSensitive: false).hasMatch(n.message);
            }
            return !RegExp(r'dari\s+[\w\s.,]+', caseSensitive: false).hasMatch(n.message);
          };
          final toEnrich = res.where(needsEnrichment);
          final senders = await Future.wait(
            toEnrich.map((n) => _fetchNusarekaSenderFromApi(
              n.subModuleName, n.documentId, n.title, n.message,
            )),
          );
          final senderMap = <int, String>{};
          for (var i = 0; i < toEnrich.length; i++) {
            final s = senders[i];
            if (s != null && s.isNotEmpty) senderMap[i] = s;
          }
          final enriched = <NotificationModel>[];
          var toEnrichIdx = 0;
          for (final n in res) {
            if (needsEnrichment(n)) {
              final sender = senderMap[toEnrichIdx];
              toEnrichIdx++;
              if (sender != null) {
                enriched.add(n.copyWith(
                  message: _buildNusarekaMessage(n.message, sender, n.title),
                ));
              } else {
                enriched.add(n);
              }
            } else {
              enriched.add(n);
            }
          }
          return enriched;
        }
      }
      return [];
    } catch (e) {
      print('Error fetching history: $e');
      rethrow;
    }
  }

  static Future<void> markAllSeen(List<NotificationModel> notifications) async {
    final seen = await getSeenIds();
    for (final n in notifications) {
      seen.add(n.id);
    }
    await _setSeenIds(seen);
  }

  static Future<void> markSeen(String notificationId) async {
    final seen = await getSeenIds();
    seen.add(notificationId);
    await _setSeenIds(seen);
  }

  /// Jumlah notifikasi Nusareka yang belum dibaca (untuk badge).
  static Future<int> getNusarekaUnreadCount(String idKar) async {
    try {
      // Gunakan sumber data yang SAMA dengan tab NUSAREKA Perlu Aksi,
      // supaya angka badge dan angka di tab selalu konsisten.
      final list = await fetchNusarekaPerluAksiNotifications();
      return list.where((n) => !n.isRead).length;
    } catch (_) {
      return 0;
    }
  }
}
