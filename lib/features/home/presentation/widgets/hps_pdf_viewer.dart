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

class HpsPdfViewer extends StatefulWidget {
  final String? hpsFileBase64;
  final String itemId;

  const HpsPdfViewer({
    super.key,
    required this.hpsFileBase64,
    required this.itemId,
  });

  @override
  State<HpsPdfViewer> createState() => _HpsPdfViewerState();
}

class _HpsPdfViewerState extends State<HpsPdfViewer> {
  Uint8List? _hpsPdfBytes;
  int hpsCurrentPage = 1;
  int hpsTotalPages = 0;
  String hpsErrorMessage = '';
  PdfControllerPinch? hpsPdfController;
  bool isLoadingHps = false;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializeNotifications();
    }
    if (widget.hpsFileBase64 != null && widget.hpsFileBase64!.isNotEmpty) {
      _loadHpsPdfFromBase64(widget.hpsFileBase64!);
    }
  }

  @override
  void dispose() {
    hpsPdfController?.dispose();
    super.dispose();
  }

  Future<void> _loadHpsPdfFromBase64(String base64String) async {
    setState(() {
      isLoadingHps = true;
      hpsErrorMessage = '';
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
          _hpsPdfBytes = bytesList;
          isLoadingHps = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _hpsPdfBytes = bytesList;
              hpsPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              isLoadingHps = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  hpsTotalPages = document.pagesCount;
                  hpsCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  hpsErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              hpsErrorMessage = 'Error loading PDF: $e';
              isLoadingHps = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        hpsErrorMessage = 'Error loading HPS PDF: $e';
        isLoadingHps = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Required behavior: show message if file_hps is null from API
    if ((widget.hpsFileBase64 == null || widget.hpsFileBase64!.isEmpty) &&
        !isLoadingHps &&
        hpsErrorMessage.isEmpty) {
      return const Center(
        child: Text('File HPS Belum Tersedia'),
      );
    }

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
                  onPressed: _showHpsPageNavigationDialog,
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$hpsCurrentPage / $hpsTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    hpsPdfController?.previousPage(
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
                    hpsPdfController?.nextPage(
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
                  onPressed: _downloadHpsPdf,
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
          child: _buildHpsPdfViewer(),
        ),
      ],
    );
  }

  Widget _buildHpsPdfViewer() {
    if (hpsErrorMessage.isNotEmpty) {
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
              'Error Loading HPS PDF',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              hpsErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (isLoadingHps) {
      return const Center(child: CircularProgressIndicator());
    }

    if (kIsWeb) {
      final bytes = _hpsPdfBytes;
      if (bytes == null) {
        return const Center(child: Text('File HPS Belum Tersedia'));
      }
      return WebPdfInlineView(bytes: bytes, filename: 'HPS_${widget.itemId}.pdf');
    }

    if (hpsPdfController == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return PdfViewPinch(
      controller: hpsPdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          hpsTotalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          hpsCurrentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          hpsErrorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }

  void _showHpsPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$hpsTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= hpsTotalPages) {
              hpsPdfController?.animateToPage(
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

  Future<void> _downloadHpsPdf() async {
    if (kIsWeb) {
      final bytes = _hpsPdfBytes;
      if (bytes == null) return;
      await downloadPdfBytes(bytes, filename: 'HPS_${widget.itemId}.pdf');
      return;
    }
    final bytes = _hpsPdfBytes;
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
      final tempFile = File('${tempDir.path}/hps_${widget.itemId}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'HPS_${widget.itemId}.pdf');
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'HPS_${widget.itemId}_$timestamp.pdf';
          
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


