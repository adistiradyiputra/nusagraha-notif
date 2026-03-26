import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfx/pdfx.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:open_file/open_file.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/web_pdf.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../models/approval_history_models.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';
import '../../domain/usecases/get_spp_detail_usecase.dart';
import '../utils/pr_generate_payload_builder.dart';
import 'pr_pdf_viewer.dart';
import 'ppab_pdf_viewer.dart';
import 'hps_pdf_viewer.dart';

/// Supaya isi tab Dokumen SPP / Dokumen Pendukung tetap ter-load saat pindah tab (tidak hilang).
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

class PdfViewerModal extends StatefulWidget {
  final ApprovalHistoryItem item;
  final String? serviceType;
  final bool isMySubmission;
  final VoidCallback? onPrGenerated; // Callback to refresh list after PR is generated

  const PdfViewerModal({
    super.key,
    required this.item,
    this.serviceType,
    this.isMySubmission = false,
    this.onPrGenerated,
  });

  @override
  State<PdfViewerModal> createState() => _PdfViewerModalState();
}

class _PdfViewerModalState extends State<PdfViewerModal> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Uint8List? _pdfBytes;
  Uint8List? _dakungPdfBytes;
  int currentPage = 1;
  int totalPages = 0;
  int dakungCurrentPage = 1;
  int dakungTotalPages = 0;
  String errorMessage = '';
  String dakungErrorMessage = '';
  PdfControllerPinch? pdfController;
  PdfControllerPinch? dakungPdfController;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool isLoadingPdf = false;
  bool isLoadingDakung = false;
  String? _prFileBase64; // State untuk PR file base64 yang bisa di-update

  @override
  void initState() {
    super.initState();
    // Initialize PR file base64 from widget
    _prFileBase64 = widget.item.prFileBase64;
    
    // Determine number of tabs based on service type
    final tabCount = _getTabCount();
    _tabController = TabController(length: tabCount, vsync: this);
    
    // For SPP and Voucher, load PDF from base64 or detail API
    if (widget.serviceType == 'spp' || widget.serviceType == 'voucher') {
      _loadSppPdfs();
    } else if (widget.serviceType == 'pr' || widget.serviceType == 'ppab') {
      _loadPpabPdfs();
    } else {
      _loadPdfFromAssets();
    }
    
    if (!kIsWeb) {
      _initializeNotifications();
    }
  }
  
  
  Future<void> _loadSppPdfs() async {
    // Try to load from base64 in item first
    if (widget.item.sppFileBase64 != null && widget.item.sppFileBase64!.isNotEmpty) {
      await _loadPdfFromBase64(widget.item.sppFileBase64!);
    } else {
      // Fallback: load from detail API (only for SPP, not for voucher)
      if (widget.serviceType == 'spp') {
        await _loadSppDetail();
      }
    }
    
    // Load dakung PDF if document name exists
    if (widget.item.sppDocumentName != null && widget.item.sppDocumentName!.isNotEmpty) {
      await _loadDakungPdf(widget.item.sppDocumentName!);
    }
  }
  
  Future<void> _loadSppDetail() async {
    try {
      final repository = SppApprovalRepositoryImpl();
      final useCase = GetSppDetailUseCase(repository);
      final detail = await useCase(widget.item.id);
      
      // Load main PDF from base64
      if (detail.fileBase64 != null && detail.fileBase64!.isNotEmpty) {
        await _loadPdfFromBase64(detail.fileBase64!);
      }
      
      // Load dakung PDF if document name exists
      if (detail.document.document != null && detail.document.document!.isNotEmpty) {
        await _loadDakungPdf(detail.document.document!);
      }
    } catch (e) {
      setState(() {
        errorMessage = 'Error loading detail: $e';
      });
    }
  }
  
  Future<void> _loadPdfFromBase64(String base64String) async {
    setState(() {
      isLoadingPdf = true;
      errorMessage = '';
    });
    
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
          isLoadingPdf = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _pdfBytes = bytesList;
              pdfController?.dispose();
              pdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              isLoadingPdf = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  totalPages = document.pagesCount;
                  currentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  errorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              errorMessage = 'Error loading PDF: $e';
              isLoadingPdf = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        errorMessage = 'Error loading PDF: $e';
        isLoadingPdf = false;
      });
    }
  }
  
  Future<void> _loadDakungPdf(String dakungName) async {
    setState(() {
      isLoadingDakung = true;
      dakungErrorMessage = '';
    });

    try {
      String base64;
      
      // Use different repository based on service type
      if (widget.serviceType == 'pr' || widget.serviceType == 'ppab') {
        // PPAB uses different endpoint: budmgmt-dakung
        final ppabRepository = PpabApprovalRepositoryImpl();
        base64 = await ppabRepository.getPpabDakungBase64(dakungName);
      } else {
        // SPP and others use finmgmt-dakung
        final repository = SppApprovalRepositoryImpl();
        base64 = await repository.getSppDakungBase64(dakungName);
      }
      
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
          isLoadingDakung = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _dakungPdfBytes = bytesList;
              dakungPdfController?.dispose();
              dakungPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              isLoadingDakung = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  dakungTotalPages = document.pagesCount;
                  dakungCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  dakungErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              dakungErrorMessage = 'Error loading PDF: $e';
              isLoadingDakung = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        dakungErrorMessage = 'Error loading dokumen pendukung: $e';
        isLoadingDakung = false;
      });
    }
  }

  Future<void> _loadPpabPdfs() async {
    // Load document (dakung) PDF if document name exists
    // Dakung document name comes from 'document' field in API response
    if (widget.item.sppDocumentName != null && widget.item.sppDocumentName!.isNotEmpty) {
      print('Loading PPAB dakung document: ${widget.item.sppDocumentName}');
      await _loadDakungPdf(widget.item.sppDocumentName!);
    } else {
      print('PPAB dakung document name is empty or null');
    }
  }

  Future<void> _handleGeneratePr() async {
    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      // Load PPAB detail to get full data for payload
      final repository = PpabApprovalRepositoryImpl();
      final ppabDetail = await repository.getPpabDetail(widget.item.id);
      
      // Build payload from PPAB detail
      final payload = PrGeneratePayloadBuilder.buildPayload(ppabDetail);
      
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
              await repository.updatePpabFilePr(widget.item.id, pdfBase64);
              print('PPAB file PR updated successfully');
            } catch (e) {
              print('Error updating PPAB file PR: $e');
              // Continue even if update fails, still show success for generation
            }
            
            // Update state with new PR file base64
            setState(() {
              _prFileBase64 = pdfBase64;
            });
            
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload!'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 2),
              ),
            );
            
            // Notify parent to refresh list
            widget.onPrGenerated?.call();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PR berhasil di-reload. Silakan refresh untuk melihat dokumen.'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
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

  Future<void> _initializeNotifications() async {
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
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Open the downloaded file when notification is tapped
    if (response.payload != null) {
      OpenFile.open(response.payload!);
    }
  }

  Future<void> _sendDownloadNotification(String fileName, String filePath) async {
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
    
    await _notifications.show(
      0, // notification id
      '📄 File Downloaded',
      'PDF file "$fileName" has been downloaded successfully. Tap to open.',
      notificationDetails,
      payload: filePath, // Pass file path as payload
    );
  }

  Future<void> _cleanupTempFiles() async {
    try {
      if (kIsWeb) return;
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/tempt.pdf');
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    } catch (e) {
      // Ignore cleanup errors
    }
  }

  Future<void> _loadPdfFromAssets() async {
    try {
      final pdfData = await rootBundle.load('assets/tempt.pdf');
      final bytesList = pdfData.buffer.asUint8List();
      
      if (kIsWeb) {
        setState(() {
          _pdfBytes = bytesList;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _pdfBytes = bytesList;
              pdfController?.dispose();
              pdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  totalPages = document.pagesCount;
                  currentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  errorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              errorMessage = 'Error loading PDF: $e';
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        errorMessage = 'Error loading PDF: $e';
      });
    }
  }

  int _getTabCount() {
    // PR and PPAB have 3 tabs, Permohonan Saya PR/PPAB has 4 tabs (add HPS)
    if (widget.serviceType == 'pr' || widget.serviceType == 'ppab') {
      return widget.isMySubmission ? 4 : 3;
    }
    return 2;
  }

  List<Tab> _buildTabs() {
    if (widget.serviceType == 'pr' || widget.serviceType == 'ppab') {
      // PR and PPAB have 3 tabs: PR, PPAB, Dokumen Pendukung
      // Permohonan Saya adds 1 tab: HPS (after Dokumen Pendukung)
      final tabs = <Tab>[
        Tab(
          icon: Icon(Icons.picture_as_pdf, size: 20),
          text: 'PR',
        ),
        Tab(
          icon: Icon(Icons.picture_as_pdf, size: 20),
          text: 'PPAB',
        ),
        const Tab(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(Icons.attach_file, size: 18),
              Text(
                'Dokumen\nPendukung',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.05),
              ),
            ],
          ),
        ),
      ];

      if (widget.isMySubmission) {
        tabs.add(
          const Tab(
            icon: Icon(Icons.picture_as_pdf, size: 20),
            text: 'HPS',
          ),
        );
      }

      return tabs;
    } else if (widget.serviceType == 'spp') {
      // SPP has 2 tabs: Dokumen SPP, Dokumen Pendukung
      return [
        Tab(
          icon: Icon(Icons.picture_as_pdf, size: 20),
          text: 'Dokumen SPP',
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
      ];
    } else if (widget.serviceType == 'voucher') {
      // Voucher has 2 tabs: Dokumen Voucher, Dokumen Pendukung
      return [
        Tab(
          icon: Icon(Icons.picture_as_pdf, size: 20),
          text: 'Dokumen Voucher',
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
      ];
    } else {
      // Other services have 2 tabs: HPS, Dokumen Pendukung
      return [
        Tab(
          icon: Icon(Icons.picture_as_pdf, size: 20),
          text: widget.serviceType == 'hps' 
              ? 'HPS' 
              : widget.serviceType == 'pengadaan' 
                  ? 'Pengadaan' 
                  : 'PDF',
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
      ];
    }
  }

  List<Widget> _buildTabViews() {
    if (widget.serviceType == 'pr' || widget.serviceType == 'ppab') {
      // PR and PPAB have 3 tabs: PR, PPAB, Dokumen Pendukung
      // Permohonan Saya adds HPS tab (last)
      final views = <Widget>[
        _KeepAliveTabContent(
          child: PrPdfViewer(
            prFileBase64: _prFileBase64,
            itemId: widget.item.id,
            onGeneratePr: _handleGeneratePr,
          ),
        ),
        _KeepAliveTabContent(
          child: PpabPdfViewer(
            ppabFileBase64: widget.item.ppabFileBase64,
            itemId: widget.item.id,
          ),
        ),
        _KeepAliveTabContent(child: _buildSppSupportingDocumentsSection()),
      ];

      if (widget.isMySubmission) {
        views.add(
          _KeepAliveTabContent(
            child: HpsPdfViewer(
              hpsFileBase64: widget.item.hpsFileBase64,
              itemId: widget.item.id,
            ),
          ),
        );
      }

      return views;
    } else if (widget.serviceType == 'spp' || widget.serviceType == 'voucher') {
      // SPP and Voucher: wrap agar saat pindah tab Dokumen SPP ↔ Dokumen Pendukung dokumen tetap tampil
      return [
        _KeepAliveTabContent(child: _buildSppDocumentSection()),
        _KeepAliveTabContent(child: _buildSppSupportingDocumentsSection()),
      ];
    } else {
      // Other services have 2 tabs: HPS, Dokumen Pendukung
      return [
        _KeepAliveTabContent(
          child: _buildPdfSection(
            widget.serviceType == 'hps'
                ? 'HPS'
                : widget.serviceType == 'pengadaan'
                    ? 'Pengadaan'
                    : 'PDF',
          ),
        ),
        _KeepAliveTabContent(child: _buildSupportingDocumentsSection()),
      ];
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    pdfController?.dispose();
    dakungPdfController?.dispose();
    if (!kIsWeb) {
      _cleanupTempFiles(); // Clean up temporary files
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: AppColors.navyBlue,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.picture_as_pdf,
                  color: Colors.white,
                  size: 24,
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: Text(
                    'Dokumen ${widget.item.number}',
                    style: AppTextStyles.h3.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(
                    Icons.close,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          
          // Tab Bar
          Container(
            color: Colors.white,
            child: SizedBox(
              height: 72, // avoid bottom overflow for 2-line tab labels
              child: TabBar(
                controller: _tabController,
                indicatorColor: AppColors.primaryBlue,
                labelColor: AppColors.primaryBlue,
                unselectedLabelColor: Colors.grey,
                labelStyle: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                tabs: _buildTabs(),
              ),
            ),
          ),
          
          // Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(), // Disable swipe gestures
              children: _buildTabViews(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfSection(String documentType) {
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
                  onPressed: () {
                    // Show page navigation dialog
                    _showPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$currentPage / $totalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    pdfController?.previousPage(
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
                    pdfController?.nextPage(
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
                  onPressed: () {
                    // Download PDF
                    _downloadPdf();
                  },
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
    if (errorMessage.isNotEmpty) {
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
              errorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (isLoadingPdf || bytes == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return WebPdfInlineView(bytes: bytes, filename: 'Dokumen_${widget.item.id}.pdf');
    }

    if (pdfController == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return PdfViewPinch(
      controller: pdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          totalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          currentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          errorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }

  void _showPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$totalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= totalPages) {
              pdfController?.animateToPage(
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


  void _downloadPdf() async {
    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF not available for download')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'Dokumen_${widget.item.id}.pdf');
      return;
    }

    final bytes = _pdfBytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF not available for download')),
      );
      return;
    }

    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Get the appropriate downloads directory based on platform
      Directory? downloadsDir;
      if (Platform.isAndroid) {
        // For Android, use external storage downloads directory
        downloadsDir = Directory('/storage/emulated/0/Download');
        if (!await downloadsDir.exists()) {
          // Fallback to app documents directory
          final appDir = await getApplicationDocumentsDirectory();
          downloadsDir = Directory('${appDir.path}/Downloads');
        }
      } else if (Platform.isIOS) {
        // For iOS, use app documents directory
        final appDir = await getApplicationDocumentsDirectory();
        downloadsDir = Directory('${appDir.path}/Downloads');
      } else {
        // For other platforms, use app documents directory
        final appDir = await getApplicationDocumentsDirectory();
        downloadsDir = Directory('${appDir.path}/Downloads');
      }
      
      // Create Downloads directory if it doesn't exist
      if (!await downloadsDir.exists()) {
        await downloadsDir.create(recursive: true);
      }

      // Generate filename with document number and timestamp
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final cleanNumber = widget.item.number.replaceAll(RegExp(r'[^\w\s-]'), '_');
      final fileName = '${cleanNumber}_$timestamp.pdf';
      final filePath = '${downloadsDir.path}/$fileName';

      // Write bytes to downloads directory
      await File(filePath).writeAsBytes(bytes);

      // Close loading dialog
      Navigator.of(context).pop();

      // Send notification
      await _sendDownloadNotification(fileName, filePath);

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('✅ PDF Downloaded Successfully!'),
              const SizedBox(height: 4),
              Text(
                'File: $fileName',
                style: const TextStyle(fontSize: 12),
              ),
              Text(
                'Location: ${downloadsDir.path}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      // Close loading dialog if it's open
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('❌ Download Failed'),
              const SizedBox(height: 4),
              Text(
                'Error: $e',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
                Text('$currentPage / $totalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    pdfController?.previousPage(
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
                    pdfController?.nextPage(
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
                  onPressed: () => _downloadPdf(),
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
  
  Widget _buildSppSupportingDocumentsSection() {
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
                Text('$dakungCurrentPage / $dakungTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    dakungPdfController?.previousPage(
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
                    dakungPdfController?.nextPage(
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
                  onPressed: () => _downloadDakungPdf(),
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
    if (dakungErrorMessage.isNotEmpty) {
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
              dakungErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSizes.md),
            ElevatedButton(
              onPressed: () {
                if (widget.item.sppDocumentName != null) {
                  _loadDakungPdf(widget.item.sppDocumentName!);
                }
              },
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    if (kIsWeb) {
      final bytes = _dakungPdfBytes;
      if (widget.item.sppDocumentName == null || widget.item.sppDocumentName!.isEmpty) {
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

      if (isLoadingDakung || bytes == null) {
        return const Center(child: CircularProgressIndicator());
      }

      return WebPdfInlineView(bytes: bytes, filename: 'Dokumen_Pendukung_${widget.item.id}.pdf');
    }

    if (isLoadingDakung || dakungPdfController == null) {
      if (widget.item.sppDocumentName == null || widget.item.sppDocumentName!.isEmpty) {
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
      controller: dakungPdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          dakungTotalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          dakungCurrentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          dakungErrorMessage = 'Error loading PDF: $error';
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
            hintText: 'Enter page number (1-$dakungTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= dakungTotalPages) {
              dakungPdfController?.animateToPage(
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
  
  Future<void> _downloadDakungPdf() async {
    if (kIsWeb) {
      final bytes = _dakungPdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF not available for download')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'Dokumen_Pendukung_${widget.item.id}.pdf');
      return;
    }

    final bytes = _dakungPdfBytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF not available for download')),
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

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final cleanNumber = widget.item.number.replaceAll(RegExp(r'[^\w\s-]'), '_');
      final fileName = '${cleanNumber}_dakung_$timestamp.pdf';
      final filePath = '${downloadsDir.path}/$fileName';

      // Write bytes to downloads directory
      await File(filePath).writeAsBytes(bytes);

      Navigator.of(context).pop();
      await _sendDownloadNotification(fileName, filePath);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('✅ PDF Downloaded Successfully!'),
              const SizedBox(height: 4),
              Text('File: $fileName', style: const TextStyle(fontSize: 12)),
            ],
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Download Failed: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildSupportingDocumentsSection() {
    return Container(
      margin: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          // Supporting Documents Header
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSizes.md,
              vertical: AppSizes.sm,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppSizes.radiusMd),
                topRight: Radius.circular(AppSizes.radiusMd),
              ),
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade300),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.attach_file,
                  size: 18,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(width: AppSizes.xs),
                const Text(
                  'Dokumen Pendukung',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          
          // Supporting Documents Content
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(AppSizes.md),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Document Preview
                  Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      border: Border.all(color: Colors.grey.shade300),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.image,
                          size: 80,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: AppSizes.sm),
                        Text(
                          'Dokumen Pendukung',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSizes.xs),
                        Text(
                          'PDF / Gambar',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: AppSizes.lg),
                  
                  // Document Info
                  Container(
                    padding: const EdgeInsets.all(AppSizes.md),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.description,
                              size: 16,
                              color: AppColors.primaryBlue,
                            ),
                            const SizedBox(width: AppSizes.xs),
                            Text(
                              'Dokumen Pendukung.pdf',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSizes.xs),
                        Row(
                          children: [
                            const Icon(
                              Icons.access_time,
                              size: 16,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: AppSizes.xs),
                            Text(
                              '2.5 MB • 15 Jan 2025',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: AppSizes.lg),
                  
                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            // TODO: Implement document download
                          },
                          icon: const Icon(Icons.download, size: 16),
                          label: const Text('Download'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSizes.sm,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            // TODO: Implement document view
                          },
                          icon: const Icon(Icons.visibility, size: 16),
                          label: const Text('Lihat'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF38A169),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSizes.sm,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
