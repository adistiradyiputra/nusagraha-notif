import 'package:flutter/material.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/services/api_service.dart';
import '../screens/notifications_screen.dart';
import '../services/approval_notification_badge_service.dart';

class SimpleNotificationDropdown extends StatefulWidget {
  const SimpleNotificationDropdown({super.key});

  @override
  State<SimpleNotificationDropdown> createState() => _SimpleNotificationDropdownState();
}

class _SimpleNotificationDropdownState extends State<SimpleNotificationDropdown> {
  String? _lastSppToken;

  @override
  void initState() {
    super.initState();
    _lastSppToken = ApiService.sppToken;
    // Initialize badge count
    ApprovalNotificationBadgeService.getBadgeCount();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // If token becomes available/changes after first build, refresh the badge.
    final currentToken = ApiService.sppToken;
    if (currentToken != _lastSppToken) {
      _lastSppToken = currentToken;
      ApprovalNotificationBadgeService.refreshBadgeCount();
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const NotificationsScreen(),
      ),
    );
    if (!mounted) return;
    // Refresh badge count after returning from notifications screen
    ApprovalNotificationBadgeService.refreshBadgeCount();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openNotifications,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.amber,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            children: [
              Center(
                child: Icon(
                  Icons.notifications,
                  color: Colors.white,
                  size: AppSizes.iconSm,
                ),
              ),
              // Unread count badge (real-time updates via ValueListenableBuilder)
              ValueListenableBuilder<int>(
                valueListenable: ApprovalNotificationBadgeService.badgeCountNotifier,
                builder: (context, count, child) {
                  if (count <= 0) return const SizedBox.shrink();
                  return Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
