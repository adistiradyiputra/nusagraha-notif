import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfx/pdfx.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../../../core/utils/web_pdf.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';

class PrPdfViewer extends StatefulWidget {
  final String? prFileBase64;
  final String itemId;
  final VoidCallback? onGeneratePr;

  const PrPdfViewer({
    super.key,
    required this.prFileBase64,
    required this.itemId,
    this.onGeneratePr,
  });

  @override
  State<PrPdfViewer> createState() => _PrPdfViewerState();
}

class _PrPdfViewerState extends State<PrPdfViewer> {
  Uint8List? _prPdfBytes;
  int prCurrentPage = 1;
  int prTotalPages = 0;
  String prErrorMessage = '';
  PdfControllerPinch? prPdfController;
  bool isLoadingPr = false;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializeNotifications();
    }
    if (widget.prFileBase64 != null && widget.prFileBase64!.isNotEmpty) {
      _loadPrPdfFromBase64(widget.prFileBase64!);
    }
  }

  @override
  void didUpdateWidget(PrPdfViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reload PDF if prFileBase64 changed
    if (widget.prFileBase64 != oldWidget.prFileBase64) {
      if (widget.prFileBase64 != null && widget.prFileBase64!.isNotEmpty) {
        _loadPrPdfFromBase64(widget.prFileBase64!);
      } else {
        setState(() {
          _prPdfBytes = null;
          prPdfController?.dispose();
          prPdfController = null;
          prCurrentPage = 1;
          prTotalPages = 0;
          prErrorMessage = '';
          isLoadingPr = false;
        });
      }
    }
  }

  @override
  void dispose() {
    prPdfController?.dispose();
    super.dispose();
  }

  Future<void> _loadPrPdfFromBase64(String base64String) async {
    setState(() {
      isLoadingPr = true;
      prErrorMessage = '';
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
          _prPdfBytes = bytesList;
          isLoadingPr = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _prPdfBytes = bytesList;
              prPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              isLoadingPr = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  prTotalPages = document.pagesCount;
                  prCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  prErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              prErrorMessage = 'Error loading PDF: $e';
              isLoadingPr = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        prErrorMessage = 'Error loading PR PDF: $e';
        isLoadingPr = false;
      });
    }
  }

  Widget build(BuildContext context) {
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
                    _showPrPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$prCurrentPage / $prTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    prPdfController?.previousPage(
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
                    prPdfController?.nextPage(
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
                    _downloadPrPdf();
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
          child: _buildPrPdfViewer(),
        ),
      ],
    );
  }

  Widget _buildPrPdfViewer() {
    if (prErrorMessage.isNotEmpty) {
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
              'Error Loading PR PDF',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              prErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (isLoadingPr) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    // Show generate button if PR file is not available
    if (widget.prFileBase64 == null || widget.prFileBase64!.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.picture_as_pdf_outlined,
                size: 64,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: AppSizes.md),
              Text(
                'PR Document Belum Tersedia',
                style: AppTextStyles.bodyLarge.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.sm),
              Text(
                'Dokumen PR belum di-reload. Klik tombol di bawah untuk Reload PDF.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.xl),
              if (widget.onGeneratePr != null)
                ElevatedButton.icon(
                  onPressed: widget.onGeneratePr,
                  icon: const Icon(Icons.generating_tokens),
                  label: const Text('Reload PDF'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.xl,
                      vertical: AppSizes.md,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (kIsWeb) {
      final bytes = _prPdfBytes;
      if (bytes == null) {
        return const Center(child: Text('PR PDF tidak tersedia'));
      }
      return WebPdfInlineView(bytes: bytes, filename: 'PR_${widget.itemId}.pdf');
    }

    if (prPdfController == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return PdfViewPinch(
      controller: prPdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          prTotalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          prCurrentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          prErrorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }

  void _showPrPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$prTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= prTotalPages) {
              prPdfController?.animateToPage(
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

  Future<void> _downloadPrPdf() async {
    if (kIsWeb) {
      final bytes = _prPdfBytes;
      if (bytes == null) return;
      await downloadPdfBytes(bytes, filename: 'PR_${widget.itemId}.pdf');
      return;
    }
    final bytes = _prPdfBytes;
    if (bytes == null) return;
    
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
      final tempFile = File('${tempDir.path}/pr_${widget.itemId}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'PR_${widget.itemId}.pdf');
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'PR_${widget.itemId}_$timestamp.pdf';
          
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
      if (mounted) {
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
      
      await _notifications.show(
        notificationId,
        '📄 File Downloaded',
        'PDF file "$fileName" has been downloaded successfully. Tap to open.',
        notificationDetails,
        payload: filePath,
      );
    } catch (e) {
      print('Error sending notification: $e');
      // Notification failed, but download was successful
    }
  }

  Future<String?> _downloadPdfToDownloads(String sourcePath, String fileName) async {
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
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final cleanFileName = fileName.replaceAll('.pdf', '_$timestamp.pdf');
      final file = File('${downloadsDir.path}/$cleanFileName');
      await sourceFile.copy(file.path);
      return file.path;
    } catch (e) {
      rethrow;
    }
  }
}

