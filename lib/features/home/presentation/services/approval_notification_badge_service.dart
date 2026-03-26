import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/api_service.dart';
import '../../data/repositories/hps_approval_repository_impl.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import 'approval_notifications_service.dart';

class ApprovalNotificationBadgeService {
  /// ValueNotifier for real-time badge count updates
  static final ValueNotifier<int> badgeCountNotifier = ValueNotifier<int>(0);

  /// Badge rule:
  /// - badge count = HPS+PPAB unread + Nusareka unread (surat masuk, surat keluar, disposisi)
  /// - decreases only when user clicks a notification (markSeen)
  static Future<int> getBadgeCount() async {
    try {
      // If user isn't logged in / token missing, don't show badge.
      if (ApiService.sppToken == null || ApiService.sppToken!.isEmpty) {
        badgeCountNotifier.value = 0;
        return 0;
      }

      final seen = await ApprovalNotificationsService.getSeenIds();

      final hpsRepo = HpsApprovalRepositoryImpl();
      final ppabRepo = PpabApprovalRepositoryImpl();

      final hps = await hpsRepo.getNeedApprovalList();
      final ppab = await ppabRepo.getNeedApprovalList();

      final approvalIds = <String>{
        ...hps.map((e) => 'hps:${e.id}'),
        ...ppab.map((e) => 'ppab:${e.id}'),
      };
      final approvalUnread = approvalIds.difference(seen).length;

      // Nusareka (surat masuk, surat keluar, disposisi, koreksi surat) dari history
      int nusarekaUnread = 0;
      final idKar = await _getIdKarFromPrefs();
      if (idKar != null && idKar.isNotEmpty) {
        nusarekaUnread = await ApprovalNotificationsService.getNusarekaUnreadCount(idKar);
      }

      final count = approvalUnread + nusarekaUnread;
      badgeCountNotifier.value = count;
      return count;
    } catch (_) {
      // If API fails, don't block UI.
      badgeCountNotifier.value = 0;
      return 0;
    }
  }

  static Future<String?> _getIdKarFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userData = prefs.getString('user_data');
      if (userData == null) return null;
      final json = jsonDecode(userData) as Map<String, dynamic>;
      return json['idKar']?.toString().trim();
    } catch (_) {
      return null;
    }
  }

  /// Refresh badge count and notify listeners
  static Future<void> refreshBadgeCount() async {
    await getBadgeCount();
  }
}


