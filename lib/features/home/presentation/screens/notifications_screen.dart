import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/notification_card.dart';
import '../widgets/notification_filter.dart';
import '../models/notification_model.dart';
import '../services/approval_notifications_service.dart';
import 'package:provider/provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'approval_screen.dart';
import 'nusareka_surat_masuk_detail_screen.dart';
import 'nusareka_surat_keluar_detail_screen.dart';
import '../widgets/procurement_history_widget.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';

class NotificationsScreen extends StatefulWidget {
  /// Tab awal: 0 = Perlu Aksi, 1 = Riwayat. Dipakai saat buka dari notifikasi surat masuk/disposisi Nusareka.
  final int initialTabIndex;

  const NotificationsScreen({super.key, this.initialTabIndex = 0});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _showFilter = false;
  Set<String> _selectedModules = {};
  Set<String> _selectedMonths = {};
  Set<String> _selectedStatus = {};
  DateTime _lastUpdateTime = DateTime.now();
  bool _isLoading = false; // NUSAPROC approvals (HPS/PPAB)
  String? _error;
  List<NotificationModel> _notifications = [];
  List<NotificationModel> _historyNotifications = [];
  bool _isHistoryLoading = false;
  String? _historyError;

  // Perlu Aksi: modul selector (NUSAREKA, NUSAPROC, NUSAFINA)
  String _selectedModule = 'NUSAREKA';
  bool _isNusarekaLoading = false;
  String? _nusarekaError;
  List<NotificationModel> _nusarekaNotifications = [];
  bool _isNusafinaLoading = false;
  String? _nusafinaError;
  List<NotificationModel> _nusafinaNotifications = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Default: tab Perlu Aksi dengan modul NUSAREKA → load Nusareka (AeOffice) + history untuk Riwayat.
      _loadNusarekaPerluAksi();
      _loadHistory();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list =
          await ApprovalNotificationsService.fetchApprovalNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = list;
        _isLoading = false;
        _lastUpdateTime = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _loadNusarekaPerluAksi() async {
    setState(() {
      _isNusarekaLoading = true;
      _nusarekaError = null;
    });
    try {
      final list =
          await ApprovalNotificationsService.fetchNusarekaPerluAksiNotifications();
      if (!mounted) return;
      setState(() {
        _nusarekaNotifications = list;
        _isNusarekaLoading = false;
        _lastUpdateTime = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nusarekaError = e.toString().replaceAll('Exception: ', '');
        _isNusarekaLoading = false;
      });
    }
  }

  Future<void> _loadNusafina() async {
    setState(() {
      _isNusafinaLoading = true;
      _nusafinaError = null;
    });
    try {
      final list =
          await ApprovalNotificationsService.fetchNusafinaNotifications();
      if (!mounted) return;
      setState(() {
        _nusafinaNotifications = list;
        _isNusafinaLoading = false;
        _lastUpdateTime = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nusafinaError = e.toString().replaceAll('Exception: ', '');
        _isNusafinaLoading = false;
      });
    }
  }

  Future<void> _loadHistory() async {
    final authProvider = context.read<AuthProvider>();
    final idKar = authProvider.user?.idKar;

    if (idKar == null) {
      setState(() {
        _historyError = 'User data not found';
      });
      return;
    }

    setState(() {
      _isHistoryLoading = true;
      _historyError = null;
    });

    try {
      final list = await ApprovalNotificationsService.fetchHistoryNotifications(
        idKar,
      );

      if (!mounted) return;
      setState(() {
        _historyNotifications = list;
        _isHistoryLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyError = e.toString().replaceAll('Exception: ', '');
        _isHistoryLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.gradientBlue, AppColors.navyBlue],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifikasi',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              final currentTab = _tabController.index;
              if (currentTab == 0) {
                // Tab Perlu Aksi: refresh sesuai modul aktif saja
                if (_selectedModule == 'NUSAREKA') {
                  _loadNusarekaPerluAksi();
                } else if (_selectedModule == 'NUSAPROC') {
                  _load();
                } else if (_selectedModule == 'NUSAFINA') {
                  _loadNusafina();
                }
              } else {
                // Tab Riwayat: cukup refresh history
                _loadHistory();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.filter_list, color: Colors.white),
            onPressed: () {
              setState(() {
                _showFilter = !_showFilter;
              });
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Perlu Aksi'),
            Tab(text: 'Riwayat'),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Notifications Content — Perlu Aksi: belum terbaca; Riwayat: sudah terbaca
          TabBarView(
            controller: _tabController,
              children: [
                // Tab 1: Perlu Aksi — hanya notifikasi belum terbaca
                _buildPerluAksiContent(),

                // Tab 2: Riwayat — hanya notifikasi sudah terbaca
                _isHistoryLoading
                    ? Center(
                        child: Lottie.asset(
                          'assets/lottie/icon-loading.json',
                          width: 140,
                          height: 140,
                        ),
                      )
                    : (_historyError != null)
                    ? _buildErrorState(_historyError!, _loadHistory)
                    : _buildRiwayatContent(),
            ],
          ),

          // Filter Overlay
          if (_showFilter)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.5),
                  child: Column(
                    children: [
                      const Spacer(),
                      Container(
                        height: MediaQuery.of(context).size.height * 0.7,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(20),
                            topRight: Radius.circular(20),
                          ),
                        ),
                        child: NotificationFilter(
                          selectedModules: _selectedModules,
                          selectedMonths: _selectedMonths,
                          selectedStatus: _selectedStatus,
                          onFilterChanged: _onFilterChanged,
                          onApplyFilter: _onApplyFilter,
                          onCloseFilter: _onCloseFilter,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  void _onFilterChanged(String value, String type) {
    setState(() {
      switch (type) {
        case 'notifikasi':
          if (_selectedStatus.contains(value)) {
            _selectedStatus.remove(value);
          } else {
            _selectedStatus.add(value);
          }
          break;
        case 'month':
          if (_selectedMonths.contains(value)) {
            _selectedMonths.remove(value);
          } else {
            _selectedMonths.add(value);
          }
          break;
        case 'module':
          if (_selectedModules.contains(value)) {
            _selectedModules.remove(value);
          } else {
            _selectedModules.add(value);
          }
          break;
      }
    });
  }

  void _onApplyFilter() {
    setState(() {
      _showFilter = false;
    });
  }

  void _onCloseFilter() {
    setState(() {
      _showFilter = false;
    });
  }

  /// Tab Perlu Aksi: tampilkan hanya notifikasi yang belum terbaca,
  /// dipisah per modul: NUSAREKA, NUSAPROC, NUSAFINA.
  Widget _buildPerluAksiContent() {
    // Hitung unread per modul
    final nusarekaUnreadCount = _nusarekaNotifications
        .where((n) => n.moduleName == 'NUSAREKA' && !n.isRead)
        .length;
    final nusaprocUnreadCount = _notifications
        .where((n) => n.moduleName == 'NUSAPROC' && !n.isRead)
        .length;
    final nusafinaUnreadCount = _nusafinaNotifications
        .where((n) => n.moduleName == 'NUSAFINA' && !n.isRead)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.md,
            AppSizes.sm,
            AppSizes.md,
            AppSizes.xs,
          ),
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.gradientBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _buildModuleSegment(
                  key: 'NUSAREKA',
                  label: 'NUSAREKA',
                  count: nusarekaUnreadCount,
                  isFirst: true,
                  isLast: false,
                ),
                _buildVerticalDivider(),
                _buildModuleSegment(
                  key: 'NUSAPROC',
                  label: 'NUSAPROC',
                  count: nusaprocUnreadCount,
                  isFirst: false,
                  isLast: false,
                ),
                _buildVerticalDivider(),
                _buildModuleSegment(
                  key: 'NUSAFINA',
                  label: 'NUSAFINA',
                  count: nusafinaUnreadCount,
                  isFirst: false,
                  isLast: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSizes.xs),
        Expanded(child: _buildPerluAksiBodyForSelectedModule()),
      ],
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
      width: 1,
      height: 28,
      color: Colors.white.withValues(alpha: 0.3),
    );
  }

  Widget _buildModuleSegment({
    required String key,
    required String label,
    required int count,
    required bool isFirst,
    required bool isLast,
  }) {
    final isSelected = _selectedModule == key;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            if (_selectedModule == key) return;
            setState(() => _selectedModule = key);
            if (key == 'NUSAPROC' && _notifications.isEmpty && !_isLoading) {
              _load();
            } else if (key == 'NUSAFINA' &&
                _nusafinaNotifications.isEmpty &&
                !_isNusafinaLoading) {
              _loadNusafina();
            }
          },
          borderRadius: BorderRadius.horizontal(
            left: isFirst ? const Radius.circular(12) : Radius.zero,
            right: isLast ? const Radius.circular(12) : Radius.zero,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 4,
              horizontal: 4,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.sm,
                vertical: AppSizes.sm - 2,
              ),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.horizontal(
                  left: isFirst ? const Radius.circular(12) : Radius.zero,
                  right: isLast ? const Radius.circular(12) : Radius.zero,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.bodySmall.copyWith(
                      color:
                          isSelected ? AppColors.gradientBlue : Colors.white,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.gradientBlue.withValues(alpha: 0.12)
                          : Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$count',
                      style: AppTextStyles.bodySmall.copyWith(
                        color:
                            isSelected ? AppColors.gradientBlue : Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPerluAksiBodyForSelectedModule() {
    if (_selectedModule == 'NUSAREKA') {
      final unread = _nusarekaNotifications
          .where((n) => n.moduleName == 'NUSAREKA' && !n.isRead)
          .toList()
        ..sort((a, b) => b.time.compareTo(a.time));
      if (_isNusarekaLoading && _nusarekaNotifications.isEmpty) {
        return Center(
          child: Lottie.asset(
            'assets/lottie/icon-loading.json',
            width: 140,
            height: 140,
          ),
        );
      }
      if (_nusarekaError != null && unread.isEmpty) {
        return _buildErrorState(_nusarekaError!, _loadNusarekaPerluAksi);
      }
      if (unread.isEmpty) return _buildEmptyState();
      return _buildNotificationsList(unread);
    }

    if (_selectedModule == 'NUSAPROC') {
      final unread = _notifications
          .where((n) => n.moduleName == 'NUSAPROC' && !n.isRead)
          .toList()
        ..sort((a, b) => b.time.compareTo(a.time));
      if (_isLoading && _notifications.isEmpty) {
        return Center(
          child: Lottie.asset(
            'assets/lottie/icon-loading.json',
            width: 140,
            height: 140,
          ),
        );
      }
      if (_error != null && unread.isEmpty) {
        return _buildErrorState(_error!, _load);
      }
      if (unread.isEmpty) return _buildEmptyState();
      return _buildNotificationsList(unread);
    }

    // NUSAFINA
    final unread = _nusafinaNotifications
        .where((n) => n.moduleName == 'NUSAFINA' && !n.isRead)
        .toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    if (_isNusafinaLoading && _nusafinaNotifications.isEmpty) {
      return Center(
        child: Lottie.asset(
          'assets/lottie/icon-loading.json',
          width: 140,
          height: 140,
        ),
      );
    }
    if (_nusafinaError != null && unread.isEmpty) {
      return _buildErrorState(_nusafinaError!, _loadNusafina);
    }
    if (unread.isEmpty) return _buildEmptyState();
    return _buildNotificationsList(unread);
  }

  /// Tab Riwayat: tampilkan notifikasi yang sudah terbaca dari SEMUA sumber
  /// (history API + approval list: HPS, PPAB, SPP, Voucher + Nusareka list — agar item yang dibaca di Perlu Aksi masuk ke Riwayat)
  Widget _buildRiwayatContent() {
    final fromHistory = _historyNotifications.where((n) => n.isRead).toList();
    final fromApproval = _notifications.where((n) => n.isRead).toList();
    final fromNusareka = _nusarekaNotifications.where((n) => n.isRead).toList();
    final seenIds = <String>{};
    final read = <NotificationModel>[];
    for (final n in fromHistory) {
      if (!seenIds.contains(n.id)) {
        seenIds.add(n.id);
        read.add(n);
      }
    }
    for (final n in fromApproval) {
      if (!seenIds.contains(n.id)) {
        seenIds.add(n.id);
        read.add(n);
      }
    }
    for (final n in fromNusareka) {
      if (!seenIds.contains(n.id)) {
        seenIds.add(n.id);
        read.add(n);
      }
    }
    read.sort((a, b) => b.time.compareTo(a.time));
    if (read.isEmpty) return _buildEmptyState();
    return _buildNotificationsList(read, isHistory: true);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_none,
                size: 60,
                color: Colors.blue.shade300,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Tidak ada notifikasi',
              style: AppTextStyles.h2.copyWith(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Notifikasi Anda akan muncul di sini\nsetelah Anda menerimanya.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.filter_list_off,
                size: 56,
                color: Colors.amber.shade400,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Tidak ada notifikasi yang sesuai',
              style: AppTextStyles.h2.copyWith(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Tidak ada notifikasi yang cocok dengan filter yang Anda pilih.\nCoba ubah atau hapus filter untuk melihat notifikasi lainnya.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _selectedModules = {};
                  _selectedMonths = {};
                  _selectedStatus = {};
                  _showFilter = false;
                });
              },
              icon: const Icon(Icons.clear_all, size: 20),
              label: const Text('Hapus Filter'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// isHistory: true untuk Riwayat (sudah terbaca); false untuk Perlu Aksi (belum terbaca).
  /// Untuk Perlu Aksi merged list: deteksi per-item dari id (hps:/ppab: = approval, lain = history).
  Widget _buildNotificationsList(
    List<NotificationModel> notifications, {
    bool isHistory = false,
  }) {
    // Use _lastUpdateTime to ensure rebuild when notifications are updated
    final _ = _lastUpdateTime;

    var filtered = [...notifications];
    if (_selectedModules.isNotEmpty) {
      filtered = filtered
          .where((n) => _selectedModules.contains(n.moduleName))
          .toList();
    }
    if (_selectedStatus.contains('unread')) {
      filtered = filtered.where((n) => !n.isRead).toList();
    }

    // Group notifications by month/year and build list with date separators
    final monthNames = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    final monthValues = [
      'januari',
      'februari',
      'maret',
      'april',
      'mei',
      'juni',
      'juli',
      'agustus',
      'september',
      'oktober',
      'november',
      'desember',
    ];

    // Parse date from time string (format: "dd/mm/yyyy hh:mi")
    DateTime? parseNotificationDate(String timeStr) {
      try {
        // Extract date part (before space)
        final datePart = timeStr.split(' ').first;
        final parts = datePart.split('/');
        if (parts.length == 3) {
          final day = int.parse(parts[0]);
          final month = int.parse(parts[1]);
          final year = int.parse(parts[2]);
          return DateTime(year, month, day);
        }
      } catch (e) {
        // If parsing fails, return null
      }
      return null;
    }

    // Apply month filter if any month is selected
    if (_selectedMonths.isNotEmpty) {
      filtered = filtered.where((notification) {
        final date = parseNotificationDate(notification.time);
        if (date != null) {
          // Get month name in lowercase (e.g., 'januari', 'desember')
          final monthValue = monthValues[date.month - 1];
          // Check if this month is in selected months
          return _selectedMonths.contains(monthValue);
        }
        // If date parsing fails, exclude from filtered results
        return false;
      }).toList();
    }

    // Jika filter aktif tapi tidak ada hasil, tampilkan pesan informatif
    final hasActiveFilter = _selectedModules.isNotEmpty ||
        _selectedMonths.isNotEmpty ||
        _selectedStatus.isNotEmpty;
    if (hasActiveFilter && filtered.isEmpty) {
      return _buildFilterEmptyState();
    }

    // Group notifications by month/year
    final Map<String, List<NotificationModel>> groupedNotifications = {};

    for (final notification in filtered) {
      final date = parseNotificationDate(notification.time);
      if (date != null) {
        final monthYear = '${monthNames[date.month - 1]} ${date.year}';
        if (!groupedNotifications.containsKey(monthYear)) {
          groupedNotifications[monthYear] = [];
        }
        groupedNotifications[monthYear]!.add(notification);
      } else {
        // If date parsing fails, use current month/year as fallback
        final now = DateTime.now();
        final fallbackMonthYear = '${monthNames[now.month - 1]} ${now.year}';
        if (!groupedNotifications.containsKey(fallbackMonthYear)) {
          groupedNotifications[fallbackMonthYear] = [];
        }
        groupedNotifications[fallbackMonthYear]!.add(notification);
      }
    }

    // Build list items: date separator + notifications for each month/year
    final List<Widget> listItems = [];
    final sortedMonthYears = groupedNotifications.keys.toList()
      ..sort((a, b) {
        // Parse month/year for sorting (newest first)
        try {
          final aParts = a.split(' ');
          final bParts = b.split(' ');
          if (aParts.length == 2 && bParts.length == 2) {
            final aMonth = monthNames.indexOf(aParts[0]);
            final aYear = int.parse(aParts[1]);
            final bMonth = monthNames.indexOf(bParts[0]);
            final bYear = int.parse(bParts[1]);

            if (aYear != bYear) {
              return bYear.compareTo(aYear); // Newer year first
            }
            return bMonth.compareTo(aMonth); // Newer month first
          }
        } catch (e) {
          // If parsing fails, keep original order
        }
        return 0;
      });

    for (final monthYear in sortedMonthYears) {
      listItems.add(_buildDateSeparator(monthYear));
      for (final notification in groupedNotifications[monthYear]!) {
        listItems.add(
          NotificationCard(
            notification: notification.toMap(),
            onTap: () {
              // Perlu Aksi: item dari history jika bukan hps:/ppab:
              final fromHistory = !notification.id.startsWith('hps:') &&
                  !notification.id.startsWith('ppab:');
              _handleNotificationTap(
                notification,
                isHistory: isHistory || fromHistory,
              );
            },
          ),
        );
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: listItems.length,
      itemBuilder: (context, index) {
        return listItems[index];
      },
    );
  }

  Widget _buildDateSeparator(String date) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        date,
        style: AppTextStyles.bodyMedium.copyWith(
          color: Colors.grey.shade600,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Future<void> _handleNotificationTap(
    NotificationModel notification, {
    bool isHistory = false,
  }) async {
    // Mark as read (local) — update both lists agar item yang dibaca muncul di Riwayat
    setState(() {
      _notifications = _notifications
          .map((n) => n.id == notification.id ? n.copyWith(isRead: true) : n)
          .toList();
      _historyNotifications = _historyNotifications
          .map((n) => n.id == notification.id ? n.copyWith(isRead: true) : n)
          .toList();
      _nusarekaNotifications = _nusarekaNotifications
          .map((n) => n.id == notification.id ? n.copyWith(isRead: true) : n)
          .toList();
      _lastUpdateTime = DateTime.now();
    });

    // Persist seen status (seperti trigger klik card — status langsung dibaca)
    ApprovalNotificationsService.markSeen(notification.id);
    // Nusareka: juga tandai nusareka:SubModule:documentId agar konsisten dengan push notification
    if (notification.moduleName == 'NUSAREKA' &&
        notification.documentId != null &&
        notification.documentId!.trim().isNotEmpty) {
      ApprovalNotificationsService.markSeen(
          'nusareka:${notification.subModuleName}:${notification.documentId!.trim()}');
    }

    // NUSAREKA: Surat Masuk, Disposisi, Surat Keluar, Koreksi Surat → detail Nusareka
    if (notification.moduleName == 'NUSAREKA' &&
        notification.documentId != null &&
        notification.documentId!.trim().isNotEmpty) {
      final docId = notification.documentId!.trim();
      final isSuratKeluar = notification.subModuleName == 'Surat Keluar' ||
          notification.subModuleName == 'Koreksi Surat';
      if (isSuratKeluar) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NusarekaSuratKeluarDetailScreen(
              skIdOrKodeUnik: docId,
              appBarTitle: notification.subModuleName == 'Koreksi Surat'
                  ? 'Detail Koreksi Surat'
                  : null,
            ),
          ),
        );
      } else {
        // Surat Masuk / Disposisi: buka detail. Disposisi → fromDisposisiList agar tampil Detail Surat Disposisi.
        final fromDisposisi = notification.subModuleName == 'Disposisi';
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NusarekaSuratMasukDetailScreen(
              smIdOrKodeUnik: docId,
              smIdForTimeline: docId,
              fromDisposisiList: fromDisposisi,
            ),
          ),
        );
      }
      return;
    }

    // NUSAFINA/SPP "Dokumen Dikembalikan" → buka Permohonan Saya (bukan persetujuan)
    final isNusafinaSpp = notification.subModuleName == 'SPP' ||
        notification.moduleName == 'NUSAFINA';
    final isDikembalikan = notification.title.toLowerCase().contains('dikembalikan') ||
        notification.message.toLowerCase().contains('dikembalikan');
    if (isNusafinaSpp && isDikembalikan) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ProcurementHistoryWidget(
            serviceName: 'SPP',
            serviceKey: 'spp',
          ),
        ),
      );
      return;
    }

    // Determine approval ID for navigation
    String? approvalId;

    if (isHistory && notification.documentId != null) {
      // For history: use documentId from the data payload
      approvalId = notification.documentId;
    } else if (notification.id.contains(':')) {
      // For need approval: extract from "serviceType:id" format
      approvalId = notification.id.split(':').last;
    }

    // Navigate to approval detail if we have the ID
    if (approvalId != null && approvalId.isNotEmpty) {
      if (notification.subModuleName == 'HPS') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ApprovalScreen(serviceKey: 'hps', pushId: approvalId),
          ),
        );
        return;
      }
      if (notification.subModuleName == 'Voucher') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ApprovalScreen(serviceKey: 'voucher', pushId: approvalId),
          ),
        );
        return;
      }
      if (notification.subModuleName == 'PR & PPAB') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ApprovalScreen(serviceKey: 'ppab', pushId: approvalId),
          ),
        );
        return;
      }
      if (notification.subModuleName == 'SPP' ||
          notification.moduleName == 'NUSAFINA') {
        // Cek apakah SPP masih di daftar "perlu approval" — kalau sudah di-approve user, tampilkan alert
        bool stillNeedsApproval = true;
        try {
          final repo = SppApprovalRepositoryImpl();
          final needList = await repo.getNeedApprovalList();
          stillNeedsApproval = needList.any((item) => item.id == approvalId);
        } catch (_) {
          // Jika API gagal (mis. token), lanjut ke halaman approval supaya user bisa lihat pesan di sana
        }
        if (!mounted) return;
        if (!stillNeedsApproval) {
          if (mounted) {
            showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(horizontal: 48),
                child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                  ),
                  clipBehavior: Clip.none,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.md,
                      AppSizes.lg,
                      AppSizes.md,
                      AppSizes.sm,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: Lottie.asset(
                            'assets/lottie/icon-done.json',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: AppSizes.md),
                        Text(
                          'Informasi',
                          style: AppTextStyles.h3.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSizes.xs),
                        Text(
                          'Dokumen ini sudah di-approve oleh Anda.',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 15,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSizes.md),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gradientBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                              ),
                            ),
                            child: const Text('OK'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return;
        }
        // SPP masih perlu persetujuan → halaman detail approval (difine-spp-detail)
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ApprovalScreen(serviceKey: 'spp', pushId: approvalId),
          ),
        );
        return;
      }
    }
  }

  Widget _buildErrorState(String msg, VoidCallback onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red.shade400),
            const SizedBox(height: 12),
            Text(
              msg,
              style: AppTextStyles.bodyMedium.copyWith(
                color: Colors.grey.shade700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRetry, child: const Text('Coba Lagi')),
          ],
        ),
      ),
    );
  }
}
