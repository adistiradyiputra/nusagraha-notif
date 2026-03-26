import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:open_file/open_file.dart';
import '../../../../core/utils/web_pdf.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../data/repositories/hps_detail_repository_impl.dart';
import '../../domain/usecases/get_spp_detail_usecase.dart';
import '../../domain/entities/spp_detail_item.dart';
import '../../domain/entities/ppab_detail_item.dart';
import '../../domain/entities/ppab_need_approval_item.dart';
import '../../domain/entities/hps_detail_item.dart';
import '../utils/spp_dispo_to_timeline_mapper.dart';
import '../utils/spp_workflow_dispo_to_timeline_mapper.dart';
import '../utils/ppab_workflow_dispo_to_timeline_mapper.dart';
import '../utils/hps_workflow_dispo_to_timeline_mapper.dart';
import '../utils/pr_generate_payload_builder.dart';
import 'pr_pdf_viewer.dart';
import 'ppab_pdf_viewer.dart';
import 'hps_pdf_viewer.dart';
import 'dakung_pdf_viewer.dart';

class ApprovalItem {
  final String id;
  final String title;
  final String description;
  final String creator;
  final String date;
  final double amount;
  final String status;
  final List<ApprovalStep> timeline;
  final String? remarks;
  final String? document;
  final String? serviceType;
  // PPAB/PR specific fields
  final String? ppabFileBase64; // PPAB PDF base64
  final String? prFileBase64; // PR PDF base64

  ApprovalItem({
    required this.id,
    required this.title,
    required this.description,
    required this.creator,
    required this.date,
    required this.amount,
    required this.status,
    required this.timeline,
    this.remarks,
    this.document,
    this.serviceType,
    this.ppabFileBase64,
    this.prFileBase64,
  });
}

class ApprovalStep {
  final String name;
  final String role;
  final String receivedTime;
  final String? actionTime;
  final String status;
  final int aging;
  final String? remarks;

  ApprovalStep({
    required this.name,
    required this.role,
    required this.receivedTime,
    this.actionTime,
    required this.status,
    required this.aging,
    this.remarks,
  });
}

/// Wrapper agar isi tab (Informasi, Dokumen, Timeline) tetap dipertahankan saat pindah tab.
/// Tanpa ini, tab Dokumen di-dispose saat pindah ke Timeline sehingga dokumen tidak ter-load saat kembali.
class _KeepAliveTabContent extends StatefulWidget {
  final Widget child;

  const _KeepAliveTabContent({required this.child});

  @override
  State<_KeepAliveTabContent> createState() => _KeepAliveTabContentState();
}

class _KeepAliveTabContentState extends State<_KeepAliveTabContent>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class ApprovalWidget extends StatefulWidget {
  final ApprovalItem approvalItem;
  final Function(String approvalId, bool isApproved, String? remarks)? onApprovalAction;
  final bool showActionButtons;
  final int initialTabIndex;
  final int initialDocumentsTabIndex;
  final VoidCallback? onBackPressed; // Callback for back button when detail is shown from pushId

  const ApprovalWidget({
    super.key,
    required this.approvalItem,
    this.onApprovalAction,
    this.showActionButtons = true,
    this.initialTabIndex = 0,
    this.initialDocumentsTabIndex = 0,
    this.onBackPressed,
  });

  @override
  State<ApprovalWidget> createState() => _ApprovalWidgetState();
}

class _ApprovalWidgetState extends State<ApprovalWidget> with TickerProviderStateMixin {
  late TabController _tabController;
  late TabController _documentsTabController;
  final TextEditingController _remarksController = TextEditingController();
  bool _isLoading = false;
  
  // PDF viewer state for documents tab
  Uint8List? _pdfBytes;
  Uint8List? _dakungPdfBytes;
  int _currentPage = 1;
  int _totalPages = 0;
  int _dakungCurrentPage = 1;
  int _dakungTotalPages = 0;
  String _pdfErrorMessage = '';
  String _dakungPdfErrorMessage = '';
  PdfControllerPinch? _pdfController;
  PdfControllerPinch? _dakungPdfController;
  bool _isLoadingPdf = false;
  bool _isLoadingDakungPdf = false;
  SppDetailItem? _sppDetail;
  PpabDetailItem? _ppabDetail;
  HpsDetailItem? _hpsDetail;
  bool _isLoadingHpsDetail = false;
  String? _hpsDetailError;
  PpabDetailItem? _linkedPpabDetail; // for HPS: PPAB detail used to render PPAB/PR/dakung PPAB
  bool _isLoadingLinkedPpabDetail = false;
  String? _linkedPpabDetailError;
  bool _isLoadingPpabDetail = false;
  String? _ppabDetailError;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    // Main tab controller (Detail, Dokumen, Timeline)
    _tabController = TabController(length: 3, vsync: this);
    if (widget.initialTabIndex >= 0 && widget.initialTabIndex < _tabController.length) {
      _tabController.index = widget.initialTabIndex;
    }
    // Documents tab controller
    // - SPP: 2 tabs (Dokumen SPP, Dokumen Pendukung)
    // - PPAB/PR: 3 tabs (PR, PPAB, Dokumen Pendukung)
    // - Others: 2 tabs (placeholder)
    final docTabCount = (widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr')
        ? 3
        : (widget.approvalItem.serviceType == 'hps' ? 5 : 2);
    _documentsTabController = TabController(length: docTabCount, vsync: this);
    if (widget.initialDocumentsTabIndex >= 0 &&
        widget.initialDocumentsTabIndex < _documentsTabController.length) {
      _documentsTabController.index = widget.initialDocumentsTabIndex;
    }
    
    // Initialize notifications for mobile
    if (!kIsWeb) {
      _initializeNotifications();
    }
    
    // Load detail and PDF if service is SPP
    if (widget.approvalItem.serviceType == 'spp') {
      _loadSppDetail();
    }
    // Load HPS detail and linked PPAB detail
    else if (widget.approvalItem.serviceType == 'hps') {
      _loadHpsDetail();
    }
    // Load dakung PDF for PPAB/PR if document name exists
    else if ((widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr') &&
             widget.approvalItem.document != null && 
             widget.approvalItem.document!.isNotEmpty) {
      _loadDakungPdfForPpab(widget.approvalItem.document!);
    }

    // Load PPAB detail (dispo contains waktu terima/aksi like web)
    if (widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr') {
      _loadPpabDetail();
    }
  }
  
  @override
  void dispose() {
    _tabController.dispose();
    _documentsTabController.dispose();
    _pdfController?.dispose();
    _dakungPdfController?.dispose();
    _remarksController.dispose();
    super.dispose();
  }
  
  Future<void> _loadSppDetail() async {
    try {
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppDetailUseCase(repository);
      final detail = await useCase(widget.approvalItem.id);
      if (!mounted) return;
      setState(() {
        _sppDetail = detail;
      });

      // Load main PDF from base64
      if (detail.fileBase64 != null && detail.fileBase64!.isNotEmpty) {
        _loadPdfFromBase64(detail.fileBase64!);
      }

      // Load dakung PDF if document name exists
      if (detail.document.document != null && detail.document.document!.isNotEmpty) {
        _loadDakungPdf(detail.document.document!);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pdfErrorMessage = 'Error loading detail: $e';
      });
    }
  }

  Future<void> _loadPpabDetail() async {
    if (!mounted) return;
    setState(() {
      _isLoadingPpabDetail = true;
      _ppabDetailError = null;
    });
    try {
      final repository = PpabApprovalRepositoryImpl();
      final detail = await repository.getPpabDetail(widget.approvalItem.id);
      if (!mounted) return;
      setState(() {
        _ppabDetail = detail;
        _isLoadingPpabDetail = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ppabDetailError = e.toString().replaceAll('Exception: ', '');
        _isLoadingPpabDetail = false;
      });
    }
  }

  Future<void> _handleGeneratePr() async {
    if (_ppabDetail == null) {
      // Load PPAB detail first if not loaded
      await _loadPpabDetail();
      if (_ppabDetail == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Gagal memuat data PPAB. Silakan coba lagi.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }
    }

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      final repository = PpabApprovalRepositoryImpl();
      
      // Build payload from PPAB detail
      final payload = PrGeneratePayloadBuilder.buildPayload(_ppabDetail!);
      
      // Call generate PR API
      final response = await repository.generatePr(payload);
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        // Check if generation was successful
        if (response['status'] == 'success' || response['status'] == '200' || response['status'] == 200) {
          // Extract PDF base64 from response
          final pdfBase64 = response['data']?['pdf_base64'] as String?;
          
          if (pdfBase64 != null && pdfBase64.isNotEmpty) {
            // Update PPAB file PR to API
            try {
              await repository.updatePpabFilePr(widget.approvalItem.id, pdfBase64);
              print('PPAB file PR updated successfully');
            } catch (e) {
              print('Error updating PPAB file PR: $e');
              // Continue even if update fails, still show success for generation
            }
            
            // Update _ppabDetail with new PR file
            if (_ppabDetail != null) {
              // Create updated document with new PR file
              final doc = _ppabDetail!.document;
              final updatedDocument = PpabNeedApprovalItem(
                id: doc.id,
                maker: doc.maker,
                department: doc.department,
                ppabDate: doc.ppabDate,
                items: doc.items,
                document: doc.document,
                createdAt: doc.createdAt,
                createdBy: doc.createdBy,
                updatedAt: doc.updatedAt,
                updatedBy: doc.updatedBy,
                documentNum: doc.documentNum,
                workflow: doc.workflow,
                dispositionId: doc.dispositionId,
                file: doc.file,
                total: doc.total,
                budgetType: doc.budgetType,
                description: doc.description,
                tax: doc.tax,
                totalTax: doc.totalTax,
                ope: doc.ope,
                filePr: pdfBase64, // Update with new PR file
                budgetYear: doc.budgetYear,
                isDeleted: doc.isDeleted,
                deletedAt: doc.deletedAt,
                deletedBy: doc.deletedBy,
                originId: doc.originId,
                hpsId: doc.hpsId,
                hpsItem: doc.hpsItem,
                makerName: doc.makerName,
                namaBagian: doc.namaBagian,
                urutan: doc.urutan,
                authorization: doc.authorization,
                authorizationSign: doc.authorizationSign,
                status: doc.status,
                info: doc.info,
                dispoTime: doc.dispoTime,
                dispoNama: doc.dispoNama,
                dispoJab: doc.dispoJab,
                dispoBagian: doc.dispoBagian,
                authorizationHps: doc.authorizationHps,
                authorizationSignHps: doc.authorizationSignHps,
                statusHps: doc.statusHps,
                infoHps: doc.infoHps,
                dispoTimeHps: doc.dispoTimeHps,
                dispoHpsNama: doc.dispoHpsNama,
                dispoHpsJab: doc.dispoHpsJab,
                dispoHpsBagian: doc.dispoHpsBagian,
                currentAuthorization: doc.currentAuthorization,
                currentAuthorizationSign: doc.currentAuthorizationSign,
                currentStatus: doc.currentStatus,
              );
              
              // Update _ppabDetail
              _ppabDetail = PpabDetailItem(
                document: updatedDocument,
                dispo: _ppabDetail!.dispo,
              );
            }
            
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload!'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 2),
              ),
            );
            
            // Force rebuild to show the new PR
            setState(() {});
          } else {
            // Fallback: reload PPAB detail
            await _loadPpabDetail();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload. Silakan refresh untuk melihat dokumen.'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
            setState(() {});
          }
        } else {
          final message = response['message']?.toString() ?? 'Gagal Reload PDF';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _handleGeneratePrFromLinkedPpab() async {
    if (_linkedPpabDetail == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data PPAB tidak tersedia. Silakan coba lagi.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    // Create a temporary PpabDetailItem from linked PPAB detail
    final tempDetail = PpabDetailItem(
      document: _linkedPpabDetail!.document,
      dispo: [], // Dispo might not be available for linked PPAB
    );

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      final repository = PpabApprovalRepositoryImpl();
      
      // Build payload from linked PPAB detail
      final payload = PrGeneratePayloadBuilder.buildPayload(tempDetail);
      
      // Call generate PR API
      final response = await repository.generatePr(payload);
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        // Check if generation was successful
        if (response['status'] == 'success' || response['status'] == '200' || response['status'] == 200) {
          // Extract PDF base64 from response
          final pdfBase64 = response['data']?['pdf_base64'] as String?;
          
          if (pdfBase64 != null && pdfBase64.isNotEmpty) {
            // Update PPAB file PR to API (use linked PPAB id if available)
            final ppabId = _linkedPpabDetail?.document.id ?? widget.approvalItem.id;
            try {
              await repository.updatePpabFilePr(ppabId, pdfBase64);
              print('PPAB file PR updated successfully');
            } catch (e) {
              print('Error updating PPAB file PR: $e');
              // Continue even if update fails, still show success for generation
            }
            
            // Update linked PPAB detail with new PR file if available
            if (_linkedPpabDetail != null) {
              final doc = _linkedPpabDetail!.document;
              final updatedDocument = PpabNeedApprovalItem(
                id: doc.id,
                maker: doc.maker,
                department: doc.department,
                ppabDate: doc.ppabDate,
                items: doc.items,
                document: doc.document,
                createdAt: doc.createdAt,
                createdBy: doc.createdBy,
                updatedAt: doc.updatedAt,
                updatedBy: doc.updatedBy,
                documentNum: doc.documentNum,
                workflow: doc.workflow,
                dispositionId: doc.dispositionId,
                file: doc.file,
                total: doc.total,
                budgetType: doc.budgetType,
                description: doc.description,
                tax: doc.tax,
                totalTax: doc.totalTax,
                ope: doc.ope,
                filePr: pdfBase64, // Update with new PR file
                budgetYear: doc.budgetYear,
                isDeleted: doc.isDeleted,
                deletedAt: doc.deletedAt,
                deletedBy: doc.deletedBy,
                originId: doc.originId,
                hpsId: doc.hpsId,
                hpsItem: doc.hpsItem,
                makerName: doc.makerName,
                namaBagian: doc.namaBagian,
                urutan: doc.urutan,
                authorization: doc.authorization,
                authorizationSign: doc.authorizationSign,
                status: doc.status,
                info: doc.info,
                dispoTime: doc.dispoTime,
                dispoNama: doc.dispoNama,
                dispoJab: doc.dispoJab,
                dispoBagian: doc.dispoBagian,
                authorizationHps: doc.authorizationHps,
                authorizationSignHps: doc.authorizationSignHps,
                statusHps: doc.statusHps,
                infoHps: doc.infoHps,
                dispoTimeHps: doc.dispoTimeHps,
                dispoHpsNama: doc.dispoHpsNama,
                dispoHpsJab: doc.dispoHpsJab,
                dispoHpsBagian: doc.dispoHpsBagian,
                currentAuthorization: doc.currentAuthorization,
                currentAuthorizationSign: doc.currentAuthorizationSign,
                currentStatus: doc.currentStatus,
              );
              
              _linkedPpabDetail = PpabDetailItem(
                document: updatedDocument,
                dispo: _linkedPpabDetail!.dispo,
              );
            }
            
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload!'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 2),
              ),
            );
            
            // Force rebuild to show the new PR
            setState(() {});
          } else {
            // Fallback: reload HPS detail
            await _loadHpsDetail();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload. Silakan refresh untuk melihat dokumen.'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
            setState(() {});
          }
        } else {
          final message = response['message']?.toString() ?? 'Gagal generate PR';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _loadHpsDetail() async {
    if (!mounted) return;
    setState(() {
      _isLoadingHpsDetail = true;
      _hpsDetailError = null;
    });
    try {
      final repo = HpsDetailRepositoryImpl();
      final detail = await repo.getHpsDetail(widget.approvalItem.id);
      if (!mounted) return;
      setState(() {
        _hpsDetail = detail;
        _isLoadingHpsDetail = false;
      });

      final ppabId = (detail.document.ppabId ?? '').trim();
      if (ppabId.isNotEmpty) {
        await _loadLinkedPpabDetail(ppabId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hpsDetailError = e.toString().replaceAll('Exception: ', '');
        _isLoadingHpsDetail = false;
      });
    }
  }

  Future<void> _loadLinkedPpabDetail(String ppabId) async {
    if (!mounted) return;
    setState(() {
      _isLoadingLinkedPpabDetail = true;
      _linkedPpabDetailError = null;
    });
    try {
      final repo = PpabApprovalRepositoryImpl();
      final detail = await repo.getPpabDetail(ppabId);
      if (!mounted) return;
      setState(() {
        _linkedPpabDetail = detail;
        _isLoadingLinkedPpabDetail = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _linkedPpabDetailError = e.toString().replaceAll('Exception: ', '');
        _isLoadingLinkedPpabDetail = false;
      });
    }
  }
  
  Future<void> _loadPdfFromBase64(String base64String) async {
    try {
      // Remove data URL prefix if present
      String base64Data = base64String;
      if (base64String.contains(',')) {
        base64Data = base64String.split(',')[1];
      }
      
      final bytes = base64Decode(base64Data);
      final bytesList = Uint8List.fromList(bytes);
      
      if (kIsWeb) {
        setState(() {
          _pdfBytes = bytesList;
          _isLoadingPdf = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _pdfBytes = bytesList;
              _pdfController?.dispose();
              _pdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              _isLoadingPdf = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  _totalPages = document.pagesCount;
                  _currentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  _pdfErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _pdfErrorMessage = 'Error loading PDF: $e';
              _isLoadingPdf = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        _pdfErrorMessage = 'Error loading PDF: $e';
        _isLoadingPdf = false;
      });
    }
  }
  
  Future<void> _loadDakungPdf(String dakungName) async {
    setState(() {
      _isLoadingDakungPdf = true;
      _dakungPdfErrorMessage = '';
    });

    try {
      final repository = SppApprovalRepositoryImpl();
      final base64 = await repository.getSppDakungBase64(dakungName);
      
      // Remove data URL prefix if present
      String base64Data = base64;
      if (base64.contains(',')) {
        base64Data = base64.split(',')[1];
      }
      
      final bytes = base64Decode(base64Data);
      final bytesList = Uint8List.fromList(bytes);
      
      if (kIsWeb) {
        setState(() {
          _dakungPdfBytes = bytesList;
          _isLoadingDakungPdf = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _dakungPdfBytes = bytesList;
              _dakungPdfController?.dispose();
              _dakungPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              _isLoadingDakungPdf = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  _dakungTotalPages = document.pagesCount;
                  _dakungCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  _dakungPdfErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _dakungPdfErrorMessage = 'Error loading PDF: $e';
              _isLoadingDakungPdf = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        _dakungPdfErrorMessage = 'Error loading dokumen pendukung: $e';
        _isLoadingDakungPdf = false;
      });
    }
  }

  Future<void> _loadDakungPdfForPpab(String dakungName) async {
    setState(() {
      _isLoadingDakungPdf = true;
      _dakungPdfErrorMessage = '';
    });

    try {
      // PPAB uses different endpoint: budmgmt-dakung
      final repository = PpabApprovalRepositoryImpl();
      final base64 = await repository.getPpabDakungBase64(dakungName);
      
      // Remove data URL prefix if present
      String base64Data = base64;
      if (base64.contains(',')) {
        base64Data = base64.split(',')[1];
      }
      
      final bytes = base64Decode(base64Data);
      final bytesList = Uint8List.fromList(bytes);
      
      if (kIsWeb) {
        setState(() {
          _dakungPdfBytes = bytesList;
          _isLoadingDakungPdf = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _dakungPdfBytes = bytesList;
              _dakungPdfController?.dispose();
              _dakungPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              _isLoadingDakungPdf = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  _dakungTotalPages = document.pagesCount;
                  _dakungCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  _dakungPdfErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _dakungPdfErrorMessage = 'Error loading PDF: $e';
              _isLoadingDakungPdf = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        _dakungPdfErrorMessage = 'Error loading dokumen pendukung: $e';
        _isLoadingDakungPdf = false;
      });
    }
  }

  void _handleApproval(bool isApproved) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await widget.onApprovalAction?.call(
        widget.approvalItem.id,
        isApproved,
        _remarksController.text.isNotEmpty ? _remarksController.text : null,
      );

      if (mounted) {
        // If onBackPressed callback is provided (detail shown from pushId),
        // use it instead of Navigator.pop to return to list
        if (widget.onBackPressed != null) {
          widget.onBackPressed!();
        } else {
          Navigator.pop(context);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isApproved ? 'Berhasil disetujui' : 'Berhasil dikembalikan',
            ),
            backgroundColor: isApproved ? Colors.green : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Terjadi kesalahan: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.navyBlue,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: Colors.white),
          onPressed: () {
            // If onBackPressed callback is provided, use it instead of Navigator.pop
            // This allows parent to handle back button (e.g., show list instead of pop)
            if (widget.onBackPressed != null) {
              widget.onBackPressed!();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          'Persetujuan',
          style: AppTextStyles.h3.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Informasi'),
            Tab(text: 'Dokumen'),
            Tab(text: 'Timeline'),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _KeepAliveTabContent(child: _buildInformationTab()),
                _KeepAliveTabContent(child: _buildDocumentsTab()),
                _KeepAliveTabContent(child: _buildTimelineTab()),
              ],
            ),
          ),
          if (widget.showActionButtons) _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildInformationTab() {
    // For PPAB/PR/HPS, derive next approver + authority from workflow+dispo (detail) to match web.
    final isPpab = widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr';
    final isHps = widget.approvalItem.serviceType == 'hps';
    final currentPendingStep = isPpab
        ? _getPpabCurrentPendingStep()
        : (isHps ? _getHpsCurrentPendingStep() : null);

    final nextApprover = (isPpab || isHps)
        ? (currentPendingStep?.name.isNotEmpty == true ? currentPendingStep!.name : 'Selesai')
        : _getNextApprover();
    final currentAuthority = (isPpab || isHps)
        ? (currentPendingStep?.role.isNotEmpty == true ? currentPendingStep!.role : 'Selesai')
        : _getCurrentAuthority();

    final rejectInfo = isPpab
        ? _getLatestPpabRejectInfo()
        : (isHps ? _getLatestHpsRejectInfo() : null);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Card(
            elevation: 2,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSizes.sm),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                        ),
                        child: Icon(
                          Icons.description,
                          color: AppColors.primaryBlue,
                          size: AppSizes.iconMd,
                        ),
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.approvalItem.title,
                              style: AppTextStyles.bodyLarge.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'ID: ${widget.approvalItem.id}',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.md),
                  Text(
                    widget.approvalItem.description,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSizes.md),

          // Details Card
          Card(
            elevation: 2,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.md),
              child: Column(
                children: [
                  _buildDetailRow('Pembuat', widget.approvalItem.creator),
                  const Divider(),
                  _buildDetailRow('Tanggal', widget.approvalItem.date),
                  const Divider(),
                  _buildDetailRow('Total', 'Rp ${_formatCurrency(widget.approvalItem.amount)}'),
                  const Divider(),
                  _buildDetailRow('Status', widget.approvalItem.status, 
                    valueColor: _getStatusColor(widget.approvalItem.status)),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSizes.md),

          // Approval Info Card
          Card(
            elevation: 2,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Informasi Persetujuan',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    'Persetujuan selanjutnya: $nextApprover',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSizes.xs),
                  Text(
                    'Kewenangan: $currentAuthority',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (rejectInfo != null && rejectInfo.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSizes.xs),
                    Text(
                      'Catatan: ${rejectInfo.trim()}',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  ApprovalStep? _getPpabCurrentPendingStep() {
    if (_ppabDetail == null) return null;
    final wf = _ppabDetail!.document.workflow;
    if (wf.isEmpty) return null;

    final steps = PpabWorkflowDispoToTimelineMapper.toApprovalSteps(
      workflowJson: wf,
      dispo: _ppabDetail!.dispo,
    );

    // Prefer the "active" pending step: pending + has receivedTime (there is a dispo record)
    final activePending = steps.where((s) => s.status == 'pending' && s.receivedTime.isNotEmpty).toList();
    if (activePending.isNotEmpty) return activePending.first;

    // Fallback: first pending
    final anyPending = steps.where((s) => s.status == 'pending').toList();
    if (anyPending.isNotEmpty) return anyPending.first;

    return null;
  }

  String? _getLatestPpabRejectInfo() {
    final detail = _ppabDetail;
    if (detail == null) return null;
    final rejected = detail.dispo.where((d) => d.status == '0').toList();
    if (rejected.isEmpty) return null;

    rejected.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final info = rejected.first.info;
    if (info == null) return null;
    return info.toString();
  }

  ApprovalStep? _getHpsCurrentPendingStep() {
    final detail = _hpsDetail;
    if (detail == null) return null;
    final wf = detail.document.workflow;
    if (wf.isEmpty) return null;

    final steps = HpsWorkflowDispoToTimelineMapper.toApprovalSteps(
      workflowJson: wf,
      dispo: detail.dispo,
    );

    final activePending = steps.where((s) => s.status == 'pending' && s.receivedTime.isNotEmpty).toList();
    if (activePending.isNotEmpty) return activePending.first;

    final anyPending = steps.where((s) => s.status == 'pending').toList();
    if (anyPending.isNotEmpty) return anyPending.first;
    return null;
  }

  String? _getLatestHpsRejectInfo() {
    final detail = _hpsDetail;
    if (detail == null) return null;
    final rejected = detail.dispo.where((d) => d.status == '0').toList();
    if (rejected.isEmpty) return null;
    rejected.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final info = rejected.first.info;
    if (info == null) return null;
    return info.toString();
  }

  Widget _buildDocumentsTab() {
    final isSpp = widget.approvalItem.serviceType == 'spp';
    final isPpab = widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr';
    final isHps = widget.approvalItem.serviceType == 'hps';
    
    if (!isSpp && !isPpab && !isHps) {
      // For non-SPP and non-PPAB, show simple placeholder
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          children: [
            Card(
              elevation: 2,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Container(
                height: 400,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  border: Border.all(color: AppColors.inputBorder),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.picture_as_pdf,
                      size: 64,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(
                      'Dokumen Utama',
                      style: AppTextStyles.bodyLarge.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSizes.xs),
                    Text(
                      'Tidak ada dokumen',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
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

    // For HPS, show tabbed documents:
    // HPS, PPAB, Dokumen Pendukung PPAB, Dokumen Pendukung HPS, PR
    if (isHps) {
      final hpsDocBase64 = _hpsDetail?.document.fileHpsBase64;
      final hpsDakungName = _hpsDetail?.document.document;
      final ppabDocBase64 = _linkedPpabDetail?.document.file;
      final prDocBase64 = _linkedPpabDetail?.document.filePr;
      final ppabDakungName = _linkedPpabDetail?.document.document;

      return Column(
        children: [
          Container(
            color: Colors.white,
            child: TabBar(
              controller: _documentsTabController,
              indicatorColor: AppColors.primaryBlue,
              labelColor: AppColors.primaryBlue,
              unselectedLabelColor: Colors.grey,
              labelStyle: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.bold),
              // 3-line labels need more vertical room to avoid clipping/overflow.
              tabAlignment: TabAlignment.center,
              tabs: const [
                Tab(icon: Icon(Icons.picture_as_pdf, size: 20), text: 'HPS'),
                Tab(icon: Icon(Icons.picture_as_pdf, size: 20), text: 'PPAB'),
                Tab(
                  icon: Icon(Icons.attach_file, size: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text('Dokumen', textAlign: TextAlign.center),
                      Text('Pendukung', textAlign: TextAlign.center),
                      Text('PPAB', textAlign: TextAlign.center),
                    ],
                  ),
                ),
                Tab(
                  icon: Icon(Icons.attach_file, size: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text('Dokumen', textAlign: TextAlign.center),
                      Text('Pendukung', textAlign: TextAlign.center),
                      Text('HPS', textAlign: TextAlign.center),
                    ],
                  ),
                ),
                Tab(icon: Icon(Icons.picture_as_pdf, size: 20), text: 'PR'),
              ],
            ),
          ),
          Expanded(
            child: _isLoadingHpsDetail
                ? const Center(child: CircularProgressIndicator())
                : _hpsDetailError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSizes.lg),
                          child: Text(
                            _hpsDetailError!,
                            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : TabBarView(
                        controller: _documentsTabController,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          HpsPdfViewer(
                            hpsFileBase64: hpsDocBase64,
                            itemId: widget.approvalItem.id,
                          ),
                          _isLoadingLinkedPpabDetail
                              ? const Center(child: CircularProgressIndicator())
                              : _linkedPpabDetailError != null
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(AppSizes.lg),
                                        child: Text(
                                          _linkedPpabDetailError!,
                                          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    )
                                  : PpabPdfViewer(
                                      ppabFileBase64: ppabDocBase64,
                                      itemId: widget.approvalItem.id,
                                    ),
                          DakungPdfViewer(
                            dakungName: ppabDakungName,
                            itemId: widget.approvalItem.id,
                            emptyText: 'Dokumen pendukung PPAB belum tersedia',
                          ),
                          DakungPdfViewer(
                            dakungName: hpsDakungName,
                            itemId: widget.approvalItem.id,
                            emptyText: 'Dokumen pendukung HPS belum tersedia',
                          ),
                          _isLoadingLinkedPpabDetail
                              ? const Center(child: CircularProgressIndicator())
                              : _linkedPpabDetailError != null
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(AppSizes.lg),
                                        child: Text(
                                          _linkedPpabDetailError!,
                                          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    )
                                  :                                     PrPdfViewer(
                                      prFileBase64: prDocBase64,
                                      itemId: widget.approvalItem.id,
                                      onGeneratePr: _linkedPpabDetail != null ? _handleGeneratePrFromLinkedPpab : null,
                                    ),
                        ],
                      ),
          ),
        ],
      );
    }
    
    // For SPP, show tabbed view with PDF preview (2 tabs)
    if (isSpp) {
      return Column(
        children: [
          // Tab Bar
          Container(
            color: Colors.white,
            child: TabBar(
              controller: _documentsTabController,
              indicatorColor: AppColors.primaryBlue,
              labelColor: AppColors.primaryBlue,
              unselectedLabelColor: Colors.grey,
              labelStyle: AppTextStyles.bodyMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
              tabs: const [
                Tab(text: 'Dokumen SPP'),
                Tab(text: 'Dokumen Pendukung'),
              ],
            ),
          ),
          
          // Tab Content — wrap agar dokumen tetap tampil saat pindah tab Dokumen SPP ↔ Dokumen Pendukung
          Expanded(
            child: TabBarView(
              controller: _documentsTabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _KeepAliveTabContent(child: _buildSppDocumentSection()),
                _KeepAliveTabContent(child: _buildSupportingDocumentsSection()),
              ],
            ),
          ),
        ],
      );
    }
    
    // For PPAB/PR, show tabbed view with PDF preview (3 tabs: PR, PPAB, Dokumen Pendukung)
    return Column(
      children: [
        // Tab Bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _documentsTabController,
            indicatorColor: AppColors.primaryBlue,
            labelColor: AppColors.primaryBlue,
            unselectedLabelColor: Colors.grey,
            labelStyle: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            tabs: const [
              Tab(
                icon: Icon(Icons.picture_as_pdf, size: 20),
                text: 'PR',
              ),
              Tab(
                icon: Icon(Icons.picture_as_pdf, size: 20),
                text: 'PPAB',
              ),
              Tab(
                icon: Icon(Icons.attach_file, size: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Dokumen'),
                    Text('Pendukung'),
                  ],
                ),
              ),
            ],
          ),
        ),
        
        // Tab Content
        Expanded(
          child: TabBarView(
            controller: _documentsTabController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              PrPdfViewer(
                prFileBase64: _ppabDetail?.document.filePr ?? widget.approvalItem.prFileBase64,
                itemId: widget.approvalItem.id,
                onGeneratePr: (widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr')
                    ? _handleGeneratePr
                    : null,
              ),
              PpabPdfViewer(
                ppabFileBase64: widget.approvalItem.ppabFileBase64,
                itemId: widget.approvalItem.id,
              ),
              _buildSupportingDocumentsSection(),
            ],
          ),
        ),
      ],
    );
  }
  
  Widget _buildSppDocumentSection() {
    return Column(
      children: [
        // PDF Toolbar
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.md,
            vertical: AppSizes.sm,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Colors.grey.shade300),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const SizedBox(width: AppSizes.md),
                IconButton(
                  onPressed: () => _showPageNavigationDialog(),
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text(
                  '$_currentPage / $_totalPages',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _pdfController?.previousPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  },
                  icon: const Icon(Icons.arrow_back, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  onPressed: () {
                    _pdfController?.nextPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeIn,
                    );
                  },
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  onPressed: () => _downloadDocument(),
                  icon: const Icon(Icons.download, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ),
        
        // PDF Document Preview
        Expanded(
          child: _buildPdfViewer(),
        ),
      ],
    );
  }
  
  Widget _buildPdfViewer() {
    if (_pdfErrorMessage.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.red.shade400,
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              'Error Loading PDF',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              _pdfErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSizes.md),
            ElevatedButton(
              onPressed: () {
                if (_sppDetail?.fileBase64 != null) {
                  _loadPdfFromBase64(_sppDetail!.fileBase64!);
                }
              },
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (_isLoadingPdf || bytes == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return WebPdfInlineView(bytes: bytes, filename: 'Dokumen_${widget.approvalItem.id}.pdf');
    }

    if (_isLoadingPdf || _pdfController == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return PdfViewPinch(
      controller: _pdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          _totalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          _currentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          _pdfErrorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }
  
  Widget _buildSupportingDocumentsSection() {
    return Column(
      children: [
        // PDF Toolbar
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.md,
            vertical: AppSizes.sm,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Colors.grey.shade300),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const SizedBox(width: AppSizes.md),
                IconButton(
                  onPressed: () => _showDakungPageNavigationDialog(),
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text(
                  '$_dakungCurrentPage / $_dakungTotalPages',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _dakungPdfController?.previousPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  },
                  icon: const Icon(Icons.arrow_back, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  onPressed: () {
                    _dakungPdfController?.nextPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeIn,
                    );
                  },
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  onPressed: () => _downloadDakungDocument(),
                  icon: const Icon(Icons.download, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ),
        
        // PDF Document Preview
        Expanded(
          child: _buildDakungPdfViewer(),
        ),
      ],
    );
  }
  
  Widget _buildDakungPdfViewer() {
    if (_dakungPdfErrorMessage.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.red.shade400,
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              'Error Loading PDF',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              _dakungPdfErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSizes.md),
            ElevatedButton(
              onPressed: () {
                final isPpab = widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr';
                if (isPpab && widget.approvalItem.document != null) {
                  _loadDakungPdfForPpab(widget.approvalItem.document!);
                } else if (_sppDetail?.document.document != null) {
                  _loadDakungPdf(_sppDetail!.document.document!);
                }
              },
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    if (kIsWeb) {
      final isPpab = widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr';
      final hasDocument = isPpab
          ? (widget.approvalItem.document != null && widget.approvalItem.document!.isNotEmpty)
          : (_sppDetail?.document.document != null && _sppDetail!.document.document!.isNotEmpty);
      if (!hasDocument) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.attach_file, size: 64, color: AppColors.textSecondary),
              const SizedBox(height: AppSizes.sm),
              Text(
                'Tidak ada dokumen pendukung',
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        );
      }

      final bytes = _dakungPdfBytes;
      if (_isLoadingDakungPdf || bytes == null) {
        return const Center(child: CircularProgressIndicator());
      }

      return WebPdfInlineView(bytes: bytes, filename: 'Dokumen_Pendukung_${widget.approvalItem.id}.pdf');
    }

    if (_isLoadingDakungPdf || _dakungPdfController == null) {
      final isPpab = widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr';
      final hasDocument = isPpab 
          ? (widget.approvalItem.document != null && widget.approvalItem.document!.isNotEmpty)
          : (_sppDetail?.document.document != null && _sppDetail!.document.document!.isNotEmpty);
      
      if (!hasDocument) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.attach_file,
                size: 64,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: AppSizes.sm),
              Text(
                'Tidak ada dokumen pendukung',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        );
      }
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return PdfViewPinch(
      controller: _dakungPdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          _dakungTotalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          _dakungCurrentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          _dakungPdfErrorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }
  
  void _showDakungPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$_dakungTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= _dakungTotalPages) {
              _dakungPdfController?.animateToPage(
                pageNumber: page,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
              );
              Navigator.pop(context);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
  
  Future<void> _downloadDakungDocument() async {
    if (kIsWeb) {
      final bytes = _dakungPdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak tersedia')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'DAKUNG_${widget.approvalItem.id}.pdf');
      return;
    }

    final bytes = _dakungPdfBytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dokumen tidak tersedia')),
      );
      return;
    }

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Save bytes to temp file first
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/dakung_${widget.approvalItem.id}_temp.pdf');
      await tempFile.writeAsBytes(bytes);
      
      final pdfPath = await _downloadPdfToDownloads(tempFile.path);
      
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'DAKUNG_${widget.approvalItem.id}_$timestamp.pdf';
          
          // Send notification
          await _sendDownloadNotification(fileName, pdfPath);
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF berhasil didownload: $pdfPath'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error download: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  Future<String?> _downloadPdfToDownloads(String sourcePath) async {
    try {
      if (kIsWeb) {
        throw Exception('Download directory is not available on web.');
      }
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!await downloadsDir.exists()) {
          final appDir = await getApplicationDocumentsDirectory();
          downloadsDir = Directory('${appDir.path}/Downloads');
        }
      } else {
        final appDir = await getApplicationDocumentsDirectory();
        downloadsDir = Directory('${appDir.path}/Downloads');
      }

      if (!await downloadsDir.exists()) {
        await downloadsDir.create(recursive: true);
      }

      final sourceFile = File(sourcePath);
      final fileName = sourceFile.path.split('/').last;
      final file = File('${downloadsDir.path}/$fileName');
      await sourceFile.copy(file.path);
      return file.path;
    } catch (e) {
      rethrow;
    }
  }
  
  void _showPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$_totalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= _totalPages) {
              _pdfController?.animateToPage(
                pageNumber: page,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
              );
              Navigator.pop(context);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineTab() {
    // For SPP, use workflow + dispo from detail API if available
    List<ApprovalStep> timelineSteps;
    if (widget.approvalItem.serviceType == 'spp' && _sppDetail != null) {
      // Use workflow + dispo mapper to show complete timeline
      if (_sppDetail!.document.workflow.isNotEmpty && _sppDetail!.dispo.isNotEmpty) {
        final authorities = SppWorkflowDispoToTimelineMapper.toApprovalAuthorities(
          _sppDetail!.document.workflow,
          _sppDetail!.dispo,
          dispoVoucher: _sppDetail!.dispoVoucher,
        );
        // Convert ApprovalAuthority to ApprovalStep
        timelineSteps = authorities.map((auth) {
          String status;
          if (auth.isCompleted) {
            status = 'approved';
          } else if (auth.isRejected) {
            status = 'rejected';
          } else {
            status = 'pending';
          }
          
          // Format: tanggal-bulan-tahun jam (dd-MM-yyyy HH:mm:ss)
          String formatDateTime(DateTime dateTime) {
            return '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
          }
          
          return ApprovalStep(
            name: auth.name,
            role: auth.role,
            receivedTime: auth.receivedTime != null 
                ? formatDateTime(auth.receivedTime!)
                : '',
            actionTime: auth.actionTime != null
                ? formatDateTime(auth.actionTime!)
                : null,
            status: status,
            aging: auth.actionTime != null && auth.receivedTime != null
                ? auth.actionTime!.difference(auth.receivedTime!).inDays
                : auth.receivedTime != null
                    ? DateTime.now().difference(auth.receivedTime!).inDays
                    : 0,
          );
        }).toList();
      } else if (_sppDetail!.dispo.isNotEmpty) {
        // Fallback to dispo only if workflow not available
        timelineSteps = SppDispoToTimelineMapper.toApprovalSteps(_sppDetail!.dispo);
      } else {
        timelineSteps = widget.approvalItem.timeline;
      }
    } else {
      // For PR/PPAB: use dispo from PPAB detail endpoint for accurate times and pending step
      if (widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr') {
        if (_ppabDetail != null) {
          final wf = _ppabDetail!.document.workflow;
          if (wf.isNotEmpty) {
            timelineSteps = PpabWorkflowDispoToTimelineMapper.toApprovalSteps(
              workflowJson: wf,
              dispo: _ppabDetail!.dispo,
            );
          } else if (_ppabDetail!.dispo.isNotEmpty) {
            // Fallback if workflow missing
            timelineSteps = _ppabDispoToTimelineSteps(_ppabDetail!.dispo);
          } else {
            timelineSteps = [];
          }
        } else {
          timelineSteps = [];
        }
      } else {
        // For HPS: use workflow+dispo from HPS detail
        if (widget.approvalItem.serviceType == 'hps') {
          if (_hpsDetail != null && _hpsDetail!.document.workflow.isNotEmpty) {
            timelineSteps = HpsWorkflowDispoToTimelineMapper.toApprovalSteps(
              workflowJson: _hpsDetail!.document.workflow,
              dispo: _hpsDetail!.dispo,
            );
          } else {
            timelineSteps = [];
          }
        } else {
          timelineSteps = widget.approvalItem.timeline;
        }
      }
    }
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Timeline Persetujuan',
            style: AppTextStyles.h3.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSizes.md),
          if ((widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr') && _isLoadingPpabDetail)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSizes.lg),
                child: CircularProgressIndicator(),
              ),
            )
          else if ((widget.approvalItem.serviceType == 'ppab' || widget.approvalItem.serviceType == 'pr') && _ppabDetailError != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.lg),
                child: Text(
                  _ppabDetailError!,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else if (timelineSteps.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.lg),
                child: Text(
                  'Tidak ada data timeline',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ...timelineSteps.asMap().entries.map((entry) {
              final index = entry.key;
              final step = entry.value;
              final isLast = index == timelineSteps.length - 1;
              
              return _buildTimelineStep(step, isLast);
            }).toList(),
        ],
      ),
    );
  }

  List<ApprovalStep> _ppabDispoToTimelineSteps(List<PpabDisposition> dispo) {
    final sorted = [...dispo];
    sorted.sort((a, b) {
      final au = a.urutan;
      final bu = b.urutan;
      if (au != null && bu != null) return au.compareTo(bu);
      return a.createdAt.compareTo(b.createdAt);
    });

    // Format: tanggal-bulan-tahun jam (dd-MM-yyyy HH:mm:ss)
    String formatDateTime(DateTime dateTime) {
      return '${dateTime.day.toString().padLeft(2, '0')}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}:${dateTime.second.toString().padLeft(2, '0')}';
    }

    return sorted.map((d) {
      final sign = d.authorizationSign.trim();
      final role = sign.isNotEmpty ? '${d.authorization} (${sign})' : d.authorization;

      final updatedBy = (d.updatedBy ?? '').trim();
      final isRejected = d.status == '0';
      final isCompleted = d.status == '2' && updatedBy.isNotEmpty;
      final status = isRejected ? 'rejected' : (isCompleted ? 'approved' : 'pending');

      final received = d.createdAt;
      final action = (isCompleted || isRejected) ? d.updatedAt : null;

      return ApprovalStep(
        name: (d.nama ?? '').trim(),
        role: role,
        receivedTime: formatDateTime(received),
        actionTime: action != null ? formatDateTime(action) : null,
        status: status,
        aging: action != null ? action.difference(received).inDays : DateTime.now().difference(received).inDays,
      );
    }).toList();
  }

  Widget _buildTimelineStep(ApprovalStep step, bool isLast) {
    final bool isWaiting = step.status == 'pending' && step.receivedTime.isEmpty;
    final Color stepColor = isWaiting ? Colors.grey : _getStepStatusColor(step.status);
    final Color chipColor = stepColor;
    final FontWeight nameWeight = isWaiting ? FontWeight.w600 : FontWeight.bold;
    final Color nameColor = isWaiting ? AppColors.textSecondary : AppColors.textPrimary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline indicator
        Column(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: stepColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: 2,
                ),
              ),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 60,
                color: AppColors.inputBorder,
              ),
          ],
        ),
        const SizedBox(width: AppSizes.md),
        // Step content
        Expanded(
          child: Card(
            elevation: 1,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusSm),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          step.name,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontWeight: nameWeight,
                            color: nameColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: chipColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                        ),
                        child: Text(
                          _getStepStatusText(step.status, step.role),
                          style: AppTextStyles.bodySmall.copyWith(
                            color: chipColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.xs),
                  Text(
                    step.role,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSizes.xs),
                  Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 12,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Terima: ${step.receivedTime.isNotEmpty ? step.receivedTime : '-'}',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (step.actionTime != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.check_circle,
                          size: 12,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Aksi: ${step.actionTime}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (step.aging > 0) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule,
                          size: 12,
                          color: step.aging > 7 ? Colors.red : Colors.orange,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Aging: ${step.aging} hari',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: step.aging > 7 ? Colors.red : Colors.orange,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (step.remarks != null && step.remarks!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSizes.xs),
                    Container(
                      padding: const EdgeInsets.all(AppSizes.xs),
                      decoration: BoxDecoration(
                        color: (step.status == 'rejected' ? Colors.red : Colors.orange).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                        border: Border.all(
                          color: (step.status == 'rejected' ? Colors.red : Colors.orange).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 14,
                            color: step.status == 'rejected' ? Colors.red : Colors.orange,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              step.remarks!.trim(),
                              style: AppTextStyles.bodySmall.copyWith(
                                color: step.status == 'rejected' ? Colors.red.shade700 : Colors.orange.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Remarks field
            if (_tabController.index == 0)
              Container(
                margin: const EdgeInsets.only(bottom: AppSizes.md),
                child: TextField(
                  controller: _remarksController,
                  decoration: InputDecoration(
                    hintText: 'Tambahkan catatan (opsional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                    ),
                    contentPadding: const EdgeInsets.all(AppSizes.sm),
                  ),
                  maxLines: 2,
                ),
              ),
            
            // Action buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : () => _handleApproval(false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: AppSizes.md),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text('Kembalikan'),
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : () => _handleApproval(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: AppSizes.md),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text('Setujui & Kirim'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSizes.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodySmall.copyWith(
                color: valueColor ?? AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatCurrency(double amount) {
    return amount.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return AppColors.textSecondary;
    }
  }

  Color _getStepStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
      case 'done':
        return Colors.green;
      case 'pending':
        return Colors.orange;
      case 'rejected':
        return Colors.red;
      default:
        return AppColors.textSecondary;
    }
  }

  String _getStepStatusText(String status, String role) {
    // Untuk step "Menerima PPAB dan PR" yang sudah selesai, tampilkan "Done"
    if (status.toLowerCase() == 'done' || 
        (status.toLowerCase() == 'approved' && 
         role.toLowerCase().contains('menerima ppab dan pr'))) {
      return 'Done';
    }
    // Capitalize status text untuk tampilan yang lebih baik
    switch (status.toLowerCase()) {
      case 'approved':
        return 'Approved';
      case 'pending':
        return 'Pending';
      case 'rejected':
        return 'Rejected';
      default:
        return status;
    }
  }

  String _getNextApprover() {
    final pendingStep = widget.approvalItem.timeline
        .where((step) => step.status.toLowerCase() == 'pending')
        .firstOrNull;
    return pendingStep?.name ?? 'Selesai';
  }

  String _getCurrentAuthority() {
    final pendingStep = widget.approvalItem.timeline
        .where((step) => step.status.toLowerCase() == 'pending')
        .firstOrNull;
    return pendingStep?.role ?? 'Selesai';
  }

  Future<void> _downloadDocument() async {
    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak tersedia')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'SPP_${widget.approvalItem.id}.pdf');
      return;
    }

    final bytes = _pdfBytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dokumen tidak tersedia')),
      );
      return;
    }

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Save bytes to temp file first
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/document_${widget.approvalItem.id}_temp.pdf');
      await tempFile.writeAsBytes(bytes);
      
      final pdfPath = await _downloadPdfToDownloads(tempFile.path);
      
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'SPP_${widget.approvalItem.id}_$timestamp.pdf';
          
          // Send notification
          await _sendDownloadNotification(fileName, pdfPath);
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF berhasil didownload: ${pdfPath ?? "Unknown path"}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error download: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _initializeNotifications() async {
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      
      await _notifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Create notification channel for Android
      const androidChannel = AndroidNotificationChannel(
        'download_channel',
        'Download Notifications',
        description: 'Notifications for downloaded files',
        importance: Importance.high,
      );

      await _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(androidChannel);
    } catch (e) {
      print('Error initializing notifications: $e');
    }
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Open the downloaded file when notification is tapped
    if (response.payload != null) {
      OpenFile.open(response.payload!);
    }
  }

  Future<void> _sendDownloadNotification(String fileName, String filePath) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'download_channel',
        'Download Notifications',
        channelDescription: 'Notifications for downloaded files',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
      );
      
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );
      
      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );
      
      // Use unique notification ID based on timestamp
      final notificationId = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      
      print('Sending download notification for: $fileName');
      await _notifications.show(
        notificationId,
        '📄 File Downloaded',
        'PDF file "$fileName" has been downloaded successfully. Tap to open.',
        notificationDetails,
        payload: filePath,
      );
      print('Download notification sent successfully');
    } catch (e) {
      print('Error sending notification: $e');
      // Notification failed, but download was successful
    }
  }
}
