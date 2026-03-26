import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../widgets/approval_list_widget.dart';
import '../widgets/approval_widget.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../domain/usecases/get_spp_need_approval_list_usecase.dart';
import '../../domain/usecases/submit_spp_disposition_usecase.dart';
import '../../domain/usecases/get_spp_detail_usecase.dart';
import 'dart:convert';
import '../../domain/entities/spp_need_approval_item.dart';
import '../../domain/entities/spp_submit_disposition_request.dart';
import '../../domain/entities/ppab_need_approval_item.dart';
import '../../domain/entities/ppab_detail_item.dart';
import '../utils/spp_to_approval_mapper.dart';
import '../utils/ppab_to_approval_mapper.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../data/repositories/hps_approval_repository_impl.dart';
import '../utils/hps_to_approval_mapper.dart';
import '../../data/repositories/hps_detail_repository_impl.dart';
import '../../domain/entities/ppab_submit_disposition_request.dart';
import '../../domain/usecases/submit_ppab_disposition_usecase.dart';
import '../../data/repositories/ppab_disposition_repository_impl.dart';
import '../../data/repositories/hps_disposition_repository_impl.dart';
import '../../domain/usecases/submit_hps_disposition_usecase.dart';
import '../utils/hps_submit_disposition_builder.dart';
import '../../../../core/services/approval_notification_service.dart';
import '../../../../core/routes/app_router.dart';

class ApprovalScreen extends StatefulWidget {
  final String? serviceKey;
  final String? pushId; // ID dari push notification untuk auto-navigate ke detail
  
  const ApprovalScreen({
    super.key,
    this.serviceKey,
    this.pushId,
  });

  @override
  State<ApprovalScreen> createState() => _ApprovalScreenState();
}

class _ApprovalScreenState extends State<ApprovalScreen> {
  List<ApprovalItem> _approvalItems = [];
  List<ApprovalItem> _filteredItems = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _searchQuery = '';
  // Store original SPP items for API calls
  Map<String, SppNeedApprovalItem> _sppItemsMap = {};
  // Store original PPAB items for API calls
  Map<String, PpabNeedApprovalItem> _ppabItemsMap = {};
  // Flag to prevent multiple navigation from pushId
  bool _hasNavigatedFromPushId = false;
  // Flag to track if we're fetching detail from pushId
  bool _isFetchingDetailFromPushId = false;
  // Store approval item for detail view when pushId is provided
  ApprovalItem? _detailItemFromPushId;
  // Flag to track if we've finished with pushId detail (user went back from detail)
  // This allows list to load even if pushId still exists in route
  bool _hasFinishedWithPushId = false;

  @override
  void initState() {
    super.initState();
    // If pushId is provided, fetch detail directly and navigate
    // Otherwise, load approval list as usual
    if (widget.pushId != null && widget.pushId!.isNotEmpty) {
      print('🎯 pushId detected: ${widget.pushId}, serviceKey: ${widget.serviceKey}');
      _isFetchingDetailFromPushId = true;
      _navigateToDetailFromPushId(widget.pushId!).then((_) {
        // If navigation fails, still load list as fallback
        if (!_hasNavigatedFromPushId && mounted) {
          print('⚠️ Navigation to detail failed, loading list as fallback');
          if (mounted) {
            setState(() {
              _isFetchingDetailFromPushId = false;
            });
          }
          _loadApprovalItems();
        } else {
          print('✅ Navigation to detail succeeded, detail should be displayed');
        }
      }).catchError((e) {
        print('❌ Error in _navigateToDetailFromPushId: $e');
        if (mounted) {
          setState(() {
            _isFetchingDetailFromPushId = false;
          });
          _loadApprovalItems();
        }
      });
    } else {
      print('ℹ️ No pushId, loading approval list normally');
      _loadApprovalItems();
    }
  }

  Future<void> _loadApprovalItems() async {
    // JANGAN load list jika detail dari pushId sudah ada atau sedang di-fetch
    // Ini mencegah race condition dan memastikan detail ditampilkan
    // UNLESS we've already finished with pushId detail (user went back from detail)
    if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
      print('⏭️ Skipping _loadApprovalItems - detail from pushId already exists');
      return;
    }
    
    if (_isFetchingDetailFromPushId && !_hasFinishedWithPushId) {
      print('⏭️ Skipping _loadApprovalItems - currently fetching detail from pushId');
      return;
    }
    
    // CRITICAL: Don't reset flag here - let child functions (_loadSppApprovalItems, etc.) handle it
    // This ensures flag is available for checks in child functions before reset
    if (_hasFinishedWithPushId) {
      print('✅ pushId detail finished, proceeding with list load (flag will be reset in child function)');
    }
    
    print('📋 Loading approval items...');
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Jika serviceKey adalah 'spp', gunakan SPP API
      if (widget.serviceKey == 'spp') {
        await _loadSppApprovalItems();
      } else if (widget.serviceKey == 'hps') {
        await _loadHpsApprovalItems();
      } else if (widget.serviceKey == 'pr' || widget.serviceKey == 'ppab') {
        // PPAB & PR menggunakan PPAB API
        await _loadPpabApprovalItems();
      } else {
        // Default behavior untuk service lain
        await Future.delayed(const Duration(seconds: 1));
        final items = _getDummyData();
        if (mounted) {
          setState(() {
            _approvalItems = items;
            _filteredItems = _filterItems(items, _searchQuery);
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadSppApprovalItems() async {
    // CRITICAL: Don't load list if we're already showing detail from pushId
    if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - detail from pushId is already displayed (ID: ${_detailItemFromPushId!.id})');
      return;
    }
    
    // Don't load list if we're currently fetching detail from pushId
    if (_isFetchingDetailFromPushId && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - currently fetching detail from pushId');
      return;
    }
    
    // If we've finished with pushId, clear the flag FIRST before checking
    // This ensures we can proceed with loading list even if pushId still exists in route
    bool wasFinishedWithPushId = _hasFinishedWithPushId;
    if (_hasFinishedWithPushId) {
      print('✅ pushId detail finished, clearing flag and proceeding with list load');
      _hasFinishedWithPushId = false; // Reset flag before proceeding
    }
    
    // Only skip if pushId exists AND we haven't finished with it yet
    if (widget.pushId != null && widget.pushId!.isNotEmpty && !wasFinishedWithPushId) {
      print('⏭️ Skipping list load - pushId exists, waiting for detail fetch');
      return;
    }
    
    print('📋 Loading SPP approval list...');
    try {
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppNeedApprovalListUseCase(repository);
      final sppItems = await useCase.execute();
      
      // DOUBLE CHECK: Don't update state if detail was set during async operation
      // UNLESS we've finished with pushId (user went back from detail)
      if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
        print('⏭️ Skipping state update - detail from pushId was set during async operation');
        return;
      }
      
      // Store original SPP items in map
      _sppItemsMap = {for (var item in sppItems) item.id: item};
      
      final items = sppItems
          .map((item) => SppToApprovalMapper.toApprovalItem(item))
          .toList();
      
      if (mounted) {
        setState(() {
          _approvalItems = items;
          _filteredItems = _filterItems(items, _searchQuery);
          _isLoading = false;
        });
      }
      
      // Note: Auto-navigate is now handled in initState if pushId is provided
      // Don't trigger navigation here if we're already fetching detail from pushId
      // This prevents duplicate navigation attempts and race conditions
      // Only use fallback if pushId exists but detail fetch hasn't been attempted yet
      if (widget.pushId != null && 
          widget.pushId!.isNotEmpty && 
          items.isNotEmpty && 
          !_hasNavigatedFromPushId &&
          !_isFetchingDetailFromPushId) {
        print('🔄 Fallback: Triggering navigation from loaded list');
        _hasNavigatedFromPushId = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigateToDetailFromPushId(widget.pushId!);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Gagal memuat data SPP: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadPpabApprovalItems() async {
    // CRITICAL: Don't load list if we're already showing detail from pushId
    // Check this FIRST before any async operations
    if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - detail from pushId is already displayed (ID: ${_detailItemFromPushId!.id})');
      return;
    }
    
    // Don't load list if we're currently fetching detail from pushId
    // This prevents race conditions and duplicate API calls
    if (_isFetchingDetailFromPushId && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - currently fetching detail from pushId');
      return;
    }
    
    // If we've finished with pushId, clear the flag FIRST before checking
    // This ensures we can proceed with loading list even if pushId still exists in route
    bool wasFinishedWithPushId = _hasFinishedWithPushId;
    if (_hasFinishedWithPushId) {
      print('✅ pushId detail finished, clearing flag and proceeding with list load');
      _hasFinishedWithPushId = false; // Reset flag before proceeding
    }
    
    // Only skip if pushId exists AND we haven't finished with it yet
    if (widget.pushId != null && widget.pushId!.isNotEmpty && !wasFinishedWithPushId) {
      print('⏭️ Skipping list load - pushId exists, waiting for detail fetch');
      return;
    }
    
    print('📋 Loading PPAB approval list...');
    try {
      final repository = PpabApprovalRepositoryImpl();
      final ppabItems = await repository.getNeedApprovalList();
      
      // DOUBLE CHECK: Don't update state if detail was set during async operation
      // UNLESS we've finished with pushId (user went back from detail)
      if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
        print('⏭️ Skipping state update - detail from pushId was set during async operation');
        return;
      }
      
      // Store original PPAB items in map
      _ppabItemsMap = {for (var item in ppabItems) item.id: item};
      
      final items = ppabItems
          .map((item) => PpabToApprovalMapper.toApprovalItem(item))
          .toList();
      
      if (mounted) {
        setState(() {
          _approvalItems = items;
          _filteredItems = _filterItems(items, _searchQuery);
          _isLoading = false;
        });
      }
      
      // Note: Auto-navigate is now handled in initState if pushId is provided
      // Don't trigger navigation here if we're already fetching detail from pushId
      // This prevents duplicate navigation attempts and race conditions
      // Only use fallback if pushId exists but detail fetch hasn't been attempted yet
      if (widget.pushId != null && 
          widget.pushId!.isNotEmpty && 
          items.isNotEmpty && 
          !_hasNavigatedFromPushId &&
          !_isFetchingDetailFromPushId) {
        print('🔄 Fallback: Triggering navigation from loaded list');
        _hasNavigatedFromPushId = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigateToDetailFromPushId(widget.pushId!);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Gagal memuat data PPAB: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadHpsApprovalItems() async {
    // CRITICAL: Don't load list if we're already showing detail from pushId
    if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - detail from pushId is already displayed (ID: ${_detailItemFromPushId!.id})');
      return;
    }
    
    // Don't load list if we're currently fetching detail from pushId
    if (_isFetchingDetailFromPushId && !_hasFinishedWithPushId) {
      print('⏭️ Skipping list load - currently fetching detail from pushId');
      return;
    }
    
    // If we've finished with pushId, clear the flag FIRST before checking
    // This ensures we can proceed with loading list even if pushId still exists in route
    bool wasFinishedWithPushId = _hasFinishedWithPushId;
    if (_hasFinishedWithPushId) {
      print('✅ pushId detail finished, clearing flag and proceeding with list load');
      _hasFinishedWithPushId = false; // Reset flag before proceeding
    }
    
    // Only skip if pushId exists AND we haven't finished with it yet
    if (widget.pushId != null && widget.pushId!.isNotEmpty && !wasFinishedWithPushId) {
      print('⏭️ Skipping list load - pushId exists, waiting for detail fetch');
      return;
    }
    
    print('📋 Loading HPS approval list...');
    try {
      final repository = HpsApprovalRepositoryImpl();
      final hpsItems = await repository.getNeedApprovalList();

      // DOUBLE CHECK: Don't update state if detail was set during async operation
      // UNLESS we've finished with pushId (user went back from detail)
      if (_detailItemFromPushId != null && !_hasFinishedWithPushId) {
        print('⏭️ Skipping state update - detail from pushId was set during async operation');
        return;
      }

      final items = hpsItems.map((e) => HpsToApprovalMapper.toApprovalItem(e)).toList();

      if (mounted) {
        setState(() {
          _approvalItems = items;
          _filteredItems = _filterItems(items, _searchQuery);
          _isLoading = false;
        });
      }
      
      // Note: Auto-navigate is now handled in initState if pushId is provided
      // Don't trigger navigation here if we're already fetching detail from pushId
      // This prevents duplicate navigation attempts and race conditions
      // Only use fallback if pushId exists but detail fetch hasn't been attempted yet
      if (widget.pushId != null && 
          widget.pushId!.isNotEmpty && 
          items.isNotEmpty && 
          !_hasNavigatedFromPushId &&
          !_isFetchingDetailFromPushId) {
        print('🔄 Fallback: Triggering navigation from loaded list');
        _hasNavigatedFromPushId = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigateToDetailFromPushId(widget.pushId!);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Gagal memuat data HPS: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleApprovalAction(String approvalId, bool isApproved, String? remarks) async {
    // If SPP, use real API
    if (widget.serviceKey == 'spp') {
      await _handleSppApprovalAction(approvalId, isApproved, remarks);
    } else if (widget.serviceKey == 'hps') {
      await _handleHpsApprovalAction(approvalId, isApproved, remarks);
    } else if (widget.serviceKey == 'pr' || widget.serviceKey == 'ppab') {
      await _handlePpabApprovalAction(approvalId, isApproved, remarks);
    } else {
      // Simulate API call for other services
      await Future.delayed(const Duration(seconds: 2));
      
      // Remove the item from the list
      if (mounted) {
        setState(() {
          _approvalItems.removeWhere((item) => item.id == approvalId);
          _filteredItems = _filterItems(_approvalItems, _searchQuery);
        });
      }
    }
  }

  Future<void> _handleHpsApprovalAction(String approvalId, bool isApproved, String? remarks) async {
    try {
      // Load HPS detail to get dispo list + workflow (mirror SPP/PPAB flow)
      final detailRepo = HpsDetailRepositoryImpl();
      final detail = await detailRepo.getHpsDetail(approvalId);

      // Build request from workflow+pending dispo
      final request = HpsSubmitDispositionBuilder.build(
        detail: detail,
        isApproved: isApproved,
        remarks: remarks,
      );

      final submitRepo = HpsDispositionRepositoryImpl();
      final submitUseCase = SubmitHpsDispositionUseCase(submitRepo);
      await submitUseCase.execute(request);

      // Send push notification to next approver (if approved) or to maker (if rejected)
      final hpsItem = _approvalItems.firstWhere((item) => item.id == approvalId);
      if (isApproved && request.to.isNotEmpty) {
        // Only send notification if there's a next approver
        final nextNik = request.to;
        final documentNum = hpsItem.title; // Use title as document number
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: nextNik,
            approvalId: approvalId,
            serviceType: 'hps',
            isApproved: true,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      } else if (!isApproved && detail.document.maker.isNotEmpty) {
        // Send notification to maker when rejected
        final makerNik = detail.document.maker;
        final documentNum = hpsItem.title; // Use title as document number
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: makerNik,
            approvalId: approvalId,
            serviceType: 'hps',
            isApproved: false,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      }

      if (mounted) {
        setState(() {
          _approvalItems.removeWhere((item) => item.id == approvalId);
          _filteredItems = _filterItems(_approvalItems, _searchQuery);
        });
      }
    } catch (e) {
      throw Exception(
        'Gagal ${isApproved ? 'menyetujui' : 'mengembalikan'} HPS: ${e.toString().replaceAll('Exception: ', '')}',
      );
    }
  }

  Future<void> _handlePpabApprovalAction(String approvalId, bool isApproved, String? remarks) async {
    try {
      final ppabItem = _ppabItemsMap[approvalId];
      if (ppabItem == null) {
        throw Exception('Data PPAB tidak ditemukan');
      }

      // Load detail to get dispo list (mirror SPP flow)
      final repository = PpabApprovalRepositoryImpl();
      final detail = await repository.getPpabDetail(approvalId);

      // Find pending dispo (status == '1')
      final pendingDispos = detail.dispo.where((d) => d.status == '1').toList();
      if (pendingDispos.isEmpty) {
        throw Exception('Tidak ada dispo yang pending');
      }

      // Sort by effective time (desc) to pick latest pending.
      // Some backends send odd updated_at; use max(createdAt, updatedAt).
      pendingDispos.sort((a, b) {
        DateTime effective(dynamic x) {
          final d = x as PpabDisposition;
          final u = d.updatedAt;
          if (u != null && u.isAfter(d.createdAt)) return u;
          return d.createdAt;
        }

        final aTime = effective(a);
        final bTime = effective(b);
        return bTime.compareTo(aTime);
      });
      final currentDispo = pendingDispos.first;

      String normalizeAuthSign(String sign) {
        final normalized = sign.toLowerCase().trim();
        if (normalized == 'ttd' || normalized == 'tandatangan') return 'tandatangan';
        return normalized;
      }

      // Always derive current urutan from workflow by key: to + authorization + authorization_sign.
      // Do NOT trust currentDispo.urutan because backend often sends 0 for all PPAB steps.
      int? currentUrutan;
      final workflowList = json.decode(ppabItem.workflow) as List<dynamic>;
      final currentKey =
          '${currentDispo.to}_${currentDispo.authorization.toLowerCase()}_${normalizeAuthSign(currentDispo.authorizationSign)}';
      for (final wfStep in workflowList) {
        final wf = wfStep as Map<String, dynamic>;
        final wfTo = wf['to']?.toString() ?? '';
        final wfAuth = wf['authorization']?.toString() ?? '';
        final wfAuthSign = wf['authorization_sign']?.toString() ?? '';
        final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
        if (wfKey == currentKey) {
          final wfUrutan = wf['urutan'];
          currentUrutan = wfUrutan is int ? wfUrutan : int.tryParse(wfUrutan?.toString() ?? '');
          break;
        }
      }

      // Fallbacks if workflow match fails
      currentUrutan ??= currentDispo.urutan ?? int.tryParse(ppabItem.urutan);

      if (currentUrutan == null) {
        throw Exception('Tidak dapat menentukan urutan dari dispo atau workflow');
      }

      // Compute next step for approve
      final nextData = _getNextPpabStepFromWorkflow(
        workflowJson: ppabItem.workflow,
        currentUrutan: currentUrutan,
        isApproved: isApproved,
      );

      final infoForReject = (remarks != null && remarks.trim().isNotEmpty) ? remarks.trim() : '-';
      final nextUrutan = currentUrutan + 1;

      final request = PpabSubmitDispositionRequest(
        documentType: 'ppab',
        documentId: currentDispo.documentId.toString(),
        id: currentDispo.id,
        // IMPORTANT: PPAB submit expects the NEXT step (to/authorization/authorization-sign and urutan) on approve.
        // For reject, keep current urutan and send back to maker.
        urutan: isApproved ? nextUrutan.toString() : currentUrutan.toString(),
        status: isApproved ? '2' : '0',
        info: isApproved ? (remarks?.trim().isNotEmpty == true ? remarks!.trim() : null) : infoForReject,
        to: isApproved ? nextData.to : detail.document.maker,
        authorization: isApproved ? nextData.authorization : 'Menerima kembali',
        authorizationSign: isApproved ? nextData.authorizationSign : '',
      );

      final submitRepo = PpabDispositionRepositoryImpl();
      final submitUseCase = SubmitPpabDispositionUseCase(submitRepo);
      await submitUseCase.execute(request);

      // Send push notification to next approver (if approved) or to maker (if rejected)
      if (isApproved && request.to.isNotEmpty) {
        // Only send notification if there's a next approver
        final nextNik = request.to;
        final documentNum = ppabItem.documentNum;
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: nextNik,
            approvalId: approvalId,
            serviceType: 'ppab',
            isApproved: true,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      } else if (!isApproved && detail.document.maker.isNotEmpty) {
        // Send notification to maker when rejected
        final makerNik = detail.document.maker;
        final documentNum = ppabItem.documentNum;
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: makerNik,
            approvalId: approvalId,
            serviceType: 'ppab',
            isApproved: false,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      }

      if (mounted) {
        setState(() {
          _approvalItems.removeWhere((item) => item.id == approvalId);
          _filteredItems = _filterItems(_approvalItems, _searchQuery);
          _ppabItemsMap.remove(approvalId);
        });
      }
    } catch (e) {
      throw Exception(
        'Gagal ${isApproved ? 'menyetujui' : 'mengembalikan'} PPAB: ${e.toString().replaceAll('Exception: ', '')}',
      );
    }
  }

  _PpabNextStep _getNextPpabStepFromWorkflow({
    required String workflowJson,
    required int currentUrutan,
    required bool isApproved,
  }) {
    if (!isApproved) {
      return const _PpabNextStep(to: '', authorization: '', authorizationSign: '');
    }

    if (workflowJson.isEmpty) {
      throw Exception('Workflow tidak ditemukan');
    }

    final workflowList = json.decode(workflowJson) as List<dynamic>;
    final nextUrutan = currentUrutan + 1;

    Map<String, dynamic>? nextStep;
    for (final step in workflowList) {
      final stepMap = step as Map<String, dynamic>;
      final stepUrutan = stepMap['urutan'];
      final stepUrutanInt = stepUrutan is int ? stepUrutan : int.tryParse(stepUrutan?.toString() ?? '');
      if (stepUrutanInt != null && stepUrutanInt == nextUrutan) {
        nextStep = stepMap;
        break;
      }
    }

    if (nextStep == null) {
      throw Exception('Tidak ada step berikutnya di workflow (urutan: $nextUrutan)');
    }

    final to = nextStep['to']?.toString() ?? '';
    if (to.isEmpty || to == 'null') {
      throw Exception('Step berikutnya (urutan: $nextUrutan) tidak memiliki field "to" yang valid');
    }

    return _PpabNextStep(
      to: to,
      authorization: nextStep['authorization']?.toString() ?? '',
      authorizationSign: nextStep['authorization_sign']?.toString() ?? '',
    );
  }

  Future<void> _handleSppApprovalAction(String approvalId, bool isApproved, String? remarks) async {
    try {
      final sppItem = _sppItemsMap[approvalId];
      if (sppItem == null) {
        throw Exception('Data SPP tidak ditemukan');
      }

      // Get detail to get dispo data
      final repository = SppApprovalRepositoryImpl();
      final detailUseCase = GetSppDetailUseCase(repository);
      final detail = await detailUseCase(approvalId);

      // Find current dispo (status = '1' means pending)
      // Get the latest pending dispo (most recent)
      final pendingDispos = detail.dispo.where((d) => d.status == '1').toList();
      if (pendingDispos.isEmpty) {
        throw Exception('Tidak ada dispo yang pending');
      }
      
      // Sort by updated_at (most recent first), then by created_at
      pendingDispos.sort((a, b) {
        final aTime = a.updatedAt ?? a.createdAt;
        final bTime = b.updatedAt ?? b.createdAt;
        return bTime.compareTo(aTime); // Descending order (newest first)
      });
      
      final currentDispo = pendingDispos.first;

      // Get current urutan from workflow based on authorization match
      // Always use urutan from workflow, not from dispo, to ensure correctness
      String normalizeAuthSign(String sign) {
        final normalized = sign.toLowerCase().trim();
        if (normalized == 'ttd' || normalized == 'tandatangan') {
          return 'tandatangan';
        }
        return normalized;
      }
      
      int? currentUrutan;
      final currentKey = '${currentDispo.to}_${currentDispo.authorization.toLowerCase()}_${normalizeAuthSign(currentDispo.authorizationSign)}';
      final workflowList = json.decode(sppItem.workflow) as List<dynamic>;
      for (var wfStep in workflowList) {
        final wfStepMap = wfStep as Map<String, dynamic>;
        final wfTo = wfStepMap['to']?.toString() ?? '';
        final wfAuth = wfStepMap['authorization']?.toString() ?? '';
        final wfAuthSign = wfStepMap['authorization_sign']?.toString() ?? '';
        final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
        
        if (wfKey == currentKey) {
          final wfUrutan = wfStepMap['urutan'];
          currentUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
          break;
        }
      }
      
      // If still null, use the one from dispo as fallback
      if (currentUrutan == null && currentDispo.urutan != null) {
        currentUrutan = currentDispo.urutan;
      }
      
      if (currentUrutan == null) {
        throw Exception('Tidak dapat menentukan urutan dari dispo atau workflow');
      }

      // Saat Setujui kirim urutan = next (current+1) agar BE maju ke step berikutnya; saat Kembalikan kirim current.
      final nextUrutan = currentUrutan + 1;
      final urutanStr = (isApproved ? nextUrutan.toString() : currentUrutan.toString()).trim();
      if (urutanStr.isEmpty) {
        throw Exception('Urutan approval kosong. Tidak dapat melanjutkan.');
      }

      print('SPP Submit: Current dispo urutan=$currentUrutan, nextUrutan=$nextUrutan, status=${currentDispo.status}');

      // Helper function to convert authorization: "Paraf" → "paraf", "Tandatangan" → "ttd"
      // Other values like "Mengetahui", "Menyetujui", etc. keep original (first letter capital)
      String convertAuthorization(String auth) {
        final normalized = auth.trim();
        if (normalized.toLowerCase() == 'tandatangan') {
          return 'ttd';
        } else if (normalized.toLowerCase() == 'paraf') {
          return 'paraf';
        }
        // Keep original for other values (like "Mengetahui", "Menyetujui", etc.)
        return normalized;
      }

      // Find current workflow step to get current-authorization and current-authorization-sign
      Map<String, dynamic>? currentWorkflowStep;
      for (var wfStep in workflowList) {
        final wfStepMap = wfStep as Map<String, dynamic>;
        final wfUrutan = wfStepMap['urutan'];
        final wfUrutanInt = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
        if (wfUrutanInt != null && wfUrutanInt == currentUrutan) {
          currentWorkflowStep = wfStepMap;
          break;
        }
      }
      
      if (currentWorkflowStep == null) {
        throw Exception('Tidak dapat menemukan workflow step untuk urutan: $currentUrutan');
      }

      // Parse workflow to find next step and get authorization
      final workflowData = _getNextStepFromWorkflow(
        sppItem.workflow,
        currentUrutan,
        isApproved,
        currentDispo.from,
      );

      // Build request
      // current-authorization: from current workflow step, converted (Paraf → paraf, Tandatangan → ttd)
      // current-authorization-sign: from current workflow step, keep original (first letter capital)
      // authorization: from next workflow step, converted (Paraf → paraf, Tandatangan → ttd)
      //   OR "Menerima kembali" if rejected
      // authorization-sign: from next workflow step, keep original (first letter capital)
      //   OR "" if rejected
      // to: from next workflow step OR maker from detail response if rejected
      final request = SppSubmitDispositionRequest(
        documentType: 't_spp',
        documentId: currentDispo.documentId.toString(),
        urutan: urutanStr,
        id: currentDispo.id,
        status: isApproved ? '2' : '0', // 2 = approve, 0 = reject
        info: isApproved ? remarks : (remarks?.isNotEmpty == true ? remarks : '-'), // For reject: use remarks if provided, otherwise default to "-"
        to: isApproved ? (workflowData['to'] as String) : detail.document.maker, // For reject: use maker from detail response
        currentAuthorization: convertAuthorization(currentWorkflowStep['authorization']?.toString() ?? ''), // From current workflow step, converted
        currentAuthorizationSign: currentWorkflowStep['authorization_sign']?.toString() ?? '', // From current workflow step, keep original
        authorization: isApproved ? convertAuthorization(workflowData['authorization'] as String) : 'Menerima kembali', // For reject: "Menerima kembali"
        authorizationSign: isApproved ? (workflowData['authorizationSign'] as String) : '', // For reject: empty string
      );
      
      print('SPP Submit Request:');
      print('  - document-id: ${request.documentId}');
      print('  - urutan: ${request.urutan}');
      print('  - id: ${request.id}');
      print('  - status: ${request.status}');
      print('  - to: ${request.to}');
      print('  - current-authorization: ${request.currentAuthorization}');
      print('  - current-authorization-sign: ${request.currentAuthorizationSign}');
      print('  - authorization: ${request.authorization}');
      print('  - authorization-sign: ${request.authorizationSign}');

      // Submit disposition
      final submitUseCase = SubmitSppDispositionUseCase(repository);
      await submitUseCase.execute(request);

      // Send push notification to next approver (if approved) or to maker (if rejected)
      if (isApproved && request.to.isNotEmpty) {
        // Only send notification if there's a next approver
        final nextNik = request.to;
        final documentNum = sppItem.documentNum;
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: nextNik,
            approvalId: approvalId,
            serviceType: 'spp',
            isApproved: true,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      } else if (!isApproved && detail.document.maker.isNotEmpty) {
        // Send notification to maker when rejected
        final makerNik = detail.document.maker;
        final documentNum = sppItem.documentNum;
        try {
          await ApprovalNotificationService.sendNotificationToNextApprover(
            nik: makerNik,
            approvalId: approvalId,
            serviceType: 'spp',
            isApproved: false,
            documentNum: documentNum,
          );
        } catch (e) {
          print('⚠️ Failed to send notification: $e');
          // Don't throw - notification failure shouldn't block approval
        }
      }

      // Remove the item from the list
      if (mounted) {
        setState(() {
          _approvalItems.removeWhere((item) => item.id == approvalId);
          _filteredItems = _filterItems(_approvalItems, _searchQuery);
          _sppItemsMap.remove(approvalId);
        });
      }
    } catch (e) {
      throw Exception('Gagal ${isApproved ? 'menyetujui' : 'mengembalikan'} SPP: ${e.toString().replaceAll('Exception: ', '')}');
    }
  }

  /// Get next step data from workflow based on current urutan
  /// For approve: get next step's 'to', 'authorization', and 'authorization_sign' from workflow
  /// For reject: return to previous step's 'from' (currentDispo.from) with empty authorization
  Map<String, String> _getNextStepFromWorkflow(
    String workflowJson,
    int currentUrutan,
    bool isApproved,
    String currentFrom,
  ) {
    try {
      if (workflowJson.isEmpty) {
        throw Exception('Workflow tidak ditemukan');
      }

      final workflowList = json.decode(workflowJson) as List<dynamic>;
      
      if (isApproved) {
        // For approve: find next step (urutan + 1) in workflow
        // Urutan always starts from 0
        final nextUrutan = currentUrutan + 1;
        
        print('SPP Submit: Looking for next step with urutan=$nextUrutan');
        
        // Find step with matching urutan
        Map<String, dynamic>? nextStep;
        for (var step in workflowList) {
          final stepMap = step as Map<String, dynamic>;
          final stepUrutan = stepMap['urutan'];
          
          // Handle both int and string urutan
          int? stepUrutanInt;
          if (stepUrutan is int) {
            stepUrutanInt = stepUrutan;
          } else if (stepUrutan is String) {
            stepUrutanInt = int.tryParse(stepUrutan);
          }
          
          if (stepUrutanInt != null && stepUrutanInt == nextUrutan) {
            nextStep = stepMap;
            print('SPP Submit: Found next step - urutan=$nextUrutan, nama=${stepMap['nama']}, to=${stepMap['to']}');
            break;
          }
        }

        if (nextStep != null) {
          final nextTo = nextStep['to']?.toString();
          final nextAuthorization = nextStep['authorization']?.toString() ?? '';
          final nextAuthorizationSign = nextStep['authorization_sign']?.toString() ?? '';
          
          if (nextTo != null && nextTo.isNotEmpty && nextTo != 'null') {
            print('SPP Submit: Next step to=$nextTo, authorization=$nextAuthorization, authorization_sign=$nextAuthorizationSign');
            return {
              'to': nextTo,
              'authorization': nextAuthorization, // Will be converted to "paraf" or "ttd" later
              'authorizationSign': nextAuthorizationSign, // Keep original (first letter capital)
            };
          } else {
            throw Exception('Step berikutnya (urutan: $nextUrutan) tidak memiliki field "to" yang valid');
          }
        }

        // If no next step found, throw error
        throw Exception('Tidak ada step berikutnya di workflow (urutan: $nextUrutan). Total steps: ${workflowList.length}');
      } else {
        // For reject: return to previous step (currentDispo.from) with empty authorization
        print('SPP Submit: Reject, current urutan=$currentUrutan, returning to: $currentFrom');
        return {
          'to': currentFrom,
          'authorization': '', // Empty for reject
          'authorizationSign': '', // Empty for reject
        };
      }
    } catch (e) {
      print('Error getting next step from workflow: $e');
      print('Workflow JSON: $workflowJson');
      print('Current urutan: $currentUrutan');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    print('🔍 ApprovalScreen.build() called');
    print('   _isFetchingDetailFromPushId: $_isFetchingDetailFromPushId');
    print('   _detailItemFromPushId: ${_detailItemFromPushId != null ? "exists (ID: ${_detailItemFromPushId!.id})" : "null"}');
    print('   _isLoading: $_isLoading');
    print('   widget.pushId: ${widget.pushId}');
    
    // If we're fetching detail from pushId, show loading screen
    if (_isFetchingDetailFromPushId) {
      print('⏳ Showing loading screen (fetching detail from pushId)');
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gradientBlue,
                  AppColors.navyBlue,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.chevron_left, color: Colors.white),
            onPressed: () {
              // Always navigate to home instead of pop to prevent going back to splash screen
              // This ensures user doesn't see splash/login screen when pressing back
              AppRouter.router.go('/home');
            },
          ),
          title: Text(
            'Memuat Detail',
            style: AppTextStyles.h3.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // PRIORITY: If detail item is available from pushId, show detail widget directly.
    // We also intercept BOTH system back (Android back gesture/button) and
    // the AppBar back button so that "back" returns to the approval list
    // instead of popping the whole /approval route back to Splash/Home.
    if (_detailItemFromPushId != null) {
      print('🎯 Rendering ApprovalWidget with detail item from pushId');
      print('   Detail Item ID: ${_detailItemFromPushId!.id}');
      print('   Detail Item Title: ${_detailItemFromPushId!.title}');

      return WillPopScope(
        onWillPop: () async {
          print('🔙 System back pressed while showing detail from pushId');
          print('   Resetting _detailItemFromPushId to show list instead of popping route');
          // Reset detail and show list instead of leaving /approval (to avoid
          // falling back to SplashScreen).
          if (mounted) {
            setState(() {
              _detailItemFromPushId = null;
              _isFetchingDetailFromPushId = false;
              _isLoading = false; // Ensure we're not stuck in loading state
              _hasFinishedWithPushId = true; // Mark that we're done with pushId detail
            });
          }
          // Reload list so the "Perlu Approval" screen shows fresh data.
          _loadApprovalItems();
          // Return false to CANCEL the default pop (stay on /approval route).
          return false;
        },
        child: ApprovalWidget(
          approvalItem: _detailItemFromPushId!,
          onApprovalAction: _handleApprovalAction,
          onBackPressed: () {
            print('🔙 AppBar back pressed while showing detail from pushId');
            print('   Resetting _detailItemFromPushId to show list instead');
            if (mounted) {
              setState(() {
                _detailItemFromPushId = null;
                _isFetchingDetailFromPushId = false;
                _isLoading = false; // Ensure we're not stuck in loading state
                _hasFinishedWithPushId = true; // Mark that we're done with pushId detail
              });
            }
            _loadApprovalItems();
          },
        ),
      );
    } else {
      print('ℹ️ _detailItemFromPushId is null, will show approval list or loading');
    }

    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gradientBlue,
                  AppColors.navyBlue,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.chevron_left, color: Colors.white),
            onPressed: () {
              // Always navigate to home instead of pop to prevent going back to splash screen
              // This ensures user doesn't see splash/login screen when pressing back
              AppRouter.router.go('/home');
            },
          ),
          title: Text(
            'Perlu Approval',
            style: AppTextStyles.h3.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.gradientBlue,
                  AppColors.navyBlue,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.chevron_left, color: Colors.white),
            onPressed: () {
              // Always navigate to home instead of pop to prevent going back to splash screen
              // This ensures user doesn't see splash/login screen when pressing back
              AppRouter.router.go('/home');
            },
          ),
          title: Text(
            'Perlu Approval',
            style: AppTextStyles.h3.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: AppColors.error,
              ),
              const SizedBox(height: AppSizes.md),
              Text(
                _errorMessage!,
                style: AppTextStyles.bodyLarge.copyWith(
                  color: AppColors.error,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.lg),
              ElevatedButton(
                onPressed: _loadApprovalItems,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    return ApprovalListWidget(
      approvalItems: _filteredItems,
      appBarTitle: widget.serviceKey == 'hps'
          ? 'Perlu Approval HPS'
          : (widget.serviceKey == 'pr' || widget.serviceKey == 'ppab')
              ? 'Perlu Approval PR & PPAB'
              : 'Perlu Approval',
      onApprovalAction: _handleApprovalAction,
      onRefresh: _loadApprovalItems,
      onSearchChanged: (query) {
        if (mounted) {
          setState(() {
            _searchQuery = query;
            _filteredItems = _filterItems(_approvalItems, query);
          });
        }
      },
      searchQuery: _searchQuery,
    );
  }

  /// Navigate to detail approval from push notification ID
  /// Fetch detail directly from API and convert to ApprovalItem
  Future<void> _navigateToDetailFromPushId(String pushId) async {
    if (!mounted) return;
    
    try {
      print('🔔 Navigating to detail from pushId: $pushId, serviceKey: ${widget.serviceKey}');
      
      ApprovalItem? approvalItem;
      
      // Fetch detail directly from API based on service type
      print('🔍 Service key: ${widget.serviceKey}, pushId: $pushId');
      if (widget.serviceKey == 'spp') {
        print('📋 Fetching SPP detail...');
        approvalItem = await _fetchSppApprovalItemFromDetail(pushId);
      } else if (widget.serviceKey == 'ppab' || widget.serviceKey == 'pr') {
        print('📋 Fetching PPAB/PR detail...');
        approvalItem = await _fetchPpabApprovalItemFromDetail(pushId);
      } else if (widget.serviceKey == 'hps') {
        print('📋 Fetching HPS detail...');
        approvalItem = await _fetchHpsApprovalItemFromDetail(pushId);
      } else {
        print('⚠️ Unknown service key: ${widget.serviceKey}');
      }
      
      print('📦 ApprovalItem result: ${approvalItem != null ? "exists (ID: ${approvalItem.id})" : "null"}');
      
      if (approvalItem != null && mounted) {
        // Mark as navigated to prevent multiple navigations
        _hasNavigatedFromPushId = true;
        
        print('✅ Successfully fetched approval item for pushId: $pushId');
        print('   Item ID: ${approvalItem.id}');
        print('   Item Title: ${approvalItem.title}');
        print('   Setting _detailItemFromPushId and updating UI...');
        
        // Store detail item in state and display it directly (no Navigator to avoid GoRouter conflict)
        // CRITICAL: Set all flags to ensure detail is shown, not loading or list
        print('🔄 Setting state: _detailItemFromPushId = ${approvalItem.id}, _isFetchingDetailFromPushId = false, _isLoading = false');
        if (mounted) {
          setState(() {
            _detailItemFromPushId = approvalItem;
            _isFetchingDetailFromPushId = false;
            _isLoading = false; // Pastikan tidak terjebak di loading list saat detail sudah ada
          });
        }
        
        print('✅ _detailItemFromPushId set successfully, UI should update to show detail');
        print('   State after setState: _detailItemFromPushId = ${_detailItemFromPushId != null ? "exists" : "null"}, _isLoading = $_isLoading, _isFetchingDetailFromPushId = $_isFetchingDetailFromPushId');
      } else {
        print('⚠️ Failed to fetch approval item for pushId: $pushId');
        print('   approvalItem is null: ${approvalItem == null}');
        print('   mounted: $mounted');
        // Fallback: try to find in loaded list
        if (_approvalItems.isNotEmpty) {
          try {
            final item = _approvalItems.firstWhere(
              (item) => item.id == pushId,
              orElse: () => _approvalItems.first,
            );
            if (mounted) {
              _hasNavigatedFromPushId = true;
              setState(() {
                _detailItemFromPushId = item;
                _isFetchingDetailFromPushId = false;
              });
            }
          } catch (e) {
            print('❌ Error in fallback navigation: $e');
          }
        }
        // If we couldn't navigate, reset the flag so list can be shown
        if (mounted && !_hasNavigatedFromPushId) {
          setState(() {
            _isFetchingDetailFromPushId = false;
          });
        }
      }
    } catch (e, stackTrace) {
      print('❌ Error navigating to detail from pushId: $e');
      print('Stack trace: $stackTrace');
      // Reset flag on error so list can be shown as fallback
      if (mounted) {
        setState(() {
          _isFetchingDetailFromPushId = false;
        });
        // Only load list if detail is not set
        if (_detailItemFromPushId == null) {
          print('⚠️ Loading list as fallback since detail fetch failed');
          _loadApprovalItems();
        }
      }
    }
  }

  /// Fetch SPP approval item from detail API
  Future<ApprovalItem?> _fetchSppApprovalItemFromDetail(String approvalId) async {
    try {
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppDetailUseCase(repository);
      final detail = await useCase(approvalId);
      
      // CRITICAL: Store the SppNeedApprovalItem in map for approval action
      // This ensures _handleSppApprovalAction can find the data
      _sppItemsMap[detail.document.id] = detail.document;
      print('💾 Stored SPP item in map: ${detail.document.id}');
      
      // Convert detail.document (SppNeedApprovalItem) to ApprovalItem
      return SppToApprovalMapper.toApprovalItem(detail.document);
    } catch (e) {
      print('❌ Error fetching SPP detail: $e');
      return null;
    }
  }

  /// Fetch PPAB approval item from detail API
  Future<ApprovalItem?> _fetchPpabApprovalItemFromDetail(String approvalId) async {
    try {
      print('📥 Fetching PPAB detail for ID: $approvalId');
      final repository = PpabApprovalRepositoryImpl();
      final detail = await repository.getPpabDetail(approvalId);
      
      print('✅ PPAB detail fetched successfully');
      print('   Detail document ID: ${detail.document.id}');
      print('   Detail document title: ${detail.document.documentNum ?? "N/A"}');
      
      // CRITICAL: Store the PpabNeedApprovalItem in map for approval action
      // This ensures _handlePpabApprovalAction can find the data
      _ppabItemsMap[detail.document.id] = detail.document;
      print('💾 Stored PPAB item in map: ${detail.document.id}');
      
      // Convert detail.document (PpabNeedApprovalItem) to ApprovalItem
      print('🔄 Converting PpabNeedApprovalItem to ApprovalItem...');
      final approvalItem = PpabToApprovalMapper.toApprovalItem(detail.document);
      print('✅ Converted to ApprovalItem: success');
      print('   ApprovalItem ID: ${approvalItem.id}');
      print('   ApprovalItem Title: ${approvalItem.title}');
      return approvalItem;
    } catch (e, stackTrace) {
      print('❌ Error fetching PPAB detail: $e');
      print('Stack trace: $stackTrace');
      return null;
    }
  }

  /// Fetch HPS approval item from need approval list API
  Future<ApprovalItem?> _fetchHpsApprovalItemFromDetail(String approvalId) async {
    try {
      // For HPS, fetch from need approval list because HpsDetailDocument 
      // is different from HpsNeedApprovalItem (which is needed for ApprovalItem)
      final hpsRepo = HpsApprovalRepositoryImpl();
      final hpsItems = await hpsRepo.getNeedApprovalList();
      
      // Find matching item by ID
      try {
        final hpsItem = hpsItems.firstWhere(
          (item) => item.id == approvalId,
        );
        return HpsToApprovalMapper.toApprovalItem(hpsItem);
      } catch (e) {
        print('⚠️ HPS item with ID $approvalId not found in need approval list');
        // If not found, return first item as fallback
        if (hpsItems.isNotEmpty) {
          return HpsToApprovalMapper.toApprovalItem(hpsItems.first);
        }
        return null;
      }
    } catch (e) {
      print('❌ Error fetching HPS approval item: $e');
      return null;
    }
  }
  
  List<ApprovalItem> _filterItems(List<ApprovalItem> items, String query) {
    if (query.isEmpty) {
      return items;
    }
    
    final lowerQuery = query.toLowerCase();
    return items.where((item) {
      // Search by ID
      if (item.id.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      // Search by title
      if (item.title.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      // Search by description
      if (item.description.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      // Search by creator
      if (item.creator.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      // Search by date
      if (item.date.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      // Search by status
      if (item.status.toLowerCase().contains(lowerQuery)) {
        return true;
      }
      return false;
    }).toList();
  }

  List<ApprovalItem> _getDummyData() {
    return [
      ApprovalItem(
        id: '38122',
        title: 'Permohonan UM Perjalanan Dinas',
        description: '250628 Test Enhancement untuk perjalanan dinas ke Jakarta',
        creator: 'John Doe',
        date: '28/06/2025',
        amount: 1000000,
        status: 'Pending',
        timeline: [
          ApprovalStep(
            name: 'Tri Aditya Darmadi',
            role: 'Paraf Pemohon',
            receivedTime: '28/6/2025, 08.28.58',
            actionTime: '16/9/2025, 06.02.44',
            status: 'Approved',
            aging: 79,
          ),
          ApprovalStep(
            name: 'Tri Aditya Darmadi',
            role: 'Tandatangan Pemohon',
            receivedTime: '16/9/2025, 06.02.44',
            status: 'Pending',
            aging: 9,
          ),
          ApprovalStep(
            name: 'Zulfikri Dahlan Lubis',
            role: 'Paraf Menyetujui',
            receivedTime: '16/9/2025, 06.02.44',
            status: 'Pending',
            aging: 9,
          ),
          ApprovalStep(
            name: 'Yuni Lestari',
            role: 'Paraf',
            receivedTime: '16/9/2025, 06.02.44',
            status: 'Pending',
            aging: 9,
          ),
          ApprovalStep(
            name: 'Rio Rianto',
            role: 'Tandatangan Menyetujui',
            receivedTime: '16/9/2025, 06.02.44',
            status: 'Pending',
            aging: 9,
          ),
        ],
      ),
      ApprovalItem(
        id: '38123',
        title: 'Permohonan Pembelian Alat',
        description: 'Pembelian laptop untuk keperluan kerja',
        creator: 'Jane Smith',
        date: '25/06/2025',
        amount: 15000000,
        status: 'Pending',
        timeline: [
          ApprovalStep(
            name: 'Jane Smith',
            role: 'Paraf Pemohon',
            receivedTime: '25/6/2025, 10.15.30',
            actionTime: '25/6/2025, 10.16.00',
            status: 'Approved',
            aging: 0,
          ),
          ApprovalStep(
            name: 'Budi Santoso',
            role: 'Tandatangan Menyetujui',
            receivedTime: '25/6/2025, 10.16.00',
            status: 'Pending',
            aging: 12,
          ),
        ],
      ),
      ApprovalItem(
        id: '38124',
        title: 'Permohonan Cuti Tahunan',
        description: 'Cuti tahunan untuk liburan keluarga',
        creator: 'Ahmad Wijaya',
        date: '20/06/2025',
        amount: 0,
        status: 'Pending',
        timeline: [
          ApprovalStep(
            name: 'Ahmad Wijaya',
            role: 'Paraf Pemohon',
            receivedTime: '20/6/2025, 14.30.15',
            actionTime: '20/6/2025, 14.31.00',
            status: 'Approved',
            aging: 0,
          ),
          ApprovalStep(
            name: 'Siti Nurhaliza',
            role: 'Tandatangan Menyetujui',
            receivedTime: '20/6/2025, 14.31.00',
            status: 'Pending',
            aging: 17,
          ),
        ],
      ),
    ];
  }
}

class _PpabNextStep {
  final String to;
  final String authorization;
  final String authorizationSign;

  const _PpabNextStep({
    required this.to,
    required this.authorization,
    required this.authorizationSign,
  });
}
