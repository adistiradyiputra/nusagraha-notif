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

class PpabPdfViewer extends StatefulWidget {
  final String? ppabFileBase64;
  final String itemId;

  const PpabPdfViewer({
    super.key,
    required this.ppabFileBase64,
    required this.itemId,
  });

  @override
  State<PpabPdfViewer> createState() => _PpabPdfViewerState();
}

class _PpabPdfViewerState extends State<PpabPdfViewer> {
  Uint8List? _ppabPdfBytes;
  int ppabCurrentPage = 1;
  int ppabTotalPages = 0;
  String ppabErrorMessage = '';
  PdfControllerPinch? ppabPdfController;
  bool isLoadingPpab = false;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializeNotifications();
    }
    if (widget.ppabFileBase64 != null && widget.ppabFileBase64!.isNotEmpty) {
      _loadPpabPdfFromBase64(widget.ppabFileBase64!);
    }
  }

  @override
  void dispose() {
    ppabPdfController?.dispose();
    super.dispose();
  }

  Future<void> _loadPpabPdfFromBase64(String base64String) async {
    setState(() {
      isLoadingPpab = true;
      ppabErrorMessage = '';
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
          _ppabPdfBytes = bytesList;
          isLoadingPpab = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _ppabPdfBytes = bytesList;
              ppabPdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              isLoadingPpab = false;
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  ppabTotalPages = document.pagesCount;
                  ppabCurrentPage = 1;
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  ppabErrorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              ppabErrorMessage = 'Error loading PDF: $e';
              isLoadingPpab = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        ppabErrorMessage = 'Error loading PPAB PDF: $e';
        isLoadingPpab = false;
      });
    }
  }

  @override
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
                    _showPpabPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$ppabCurrentPage / $ppabTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    ppabPdfController?.previousPage(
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
                    ppabPdfController?.nextPage(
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
                    _downloadPpabPdf();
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
          child: _buildPpabPdfViewer(),
        ),
      ],
    );
  }

  Widget _buildPpabPdfViewer() {
    if (ppabErrorMessage.isNotEmpty) {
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
              'Error Loading PPAB PDF',
              style: AppTextStyles.bodyLarge.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.xs),
            Text(
              ppabErrorMessage,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (isLoadingPpab) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (kIsWeb) {
      final bytes = _ppabPdfBytes;
      if (bytes == null) {
        return const Center(child: Text('PPAB PDF tidak tersedia'));
      }
      return WebPdfInlineView(bytes: bytes, filename: 'PPAB_${widget.itemId}.pdf');
    }

    if (ppabPdfController == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return PdfViewPinch(
      controller: ppabPdfController!,
      onDocumentLoaded: (document) {
        setState(() {
          ppabTotalPages = document.pagesCount;
        });
      },
      onPageChanged: (page) {
        setState(() {
          ppabCurrentPage = page;
        });
      },
      onDocumentError: (error) {
        setState(() {
          ppabErrorMessage = 'Error loading PDF: $error';
        });
      },
      minScale: 0.5,
      maxScale: 3.0,
    );
  }

  void _showPpabPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$ppabTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= ppabTotalPages) {
              ppabPdfController?.animateToPage(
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

  Future<void> _downloadPpabPdf() async {
    if (kIsWeb) {
      final bytes = _ppabPdfBytes;
      if (bytes == null) return;
      await downloadPdfBytes(bytes, filename: 'PPAB_${widget.itemId}.pdf');
      return;
    }
    final bytes = _ppabPdfBytes;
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
      final tempFile = File('${tempDir.path}/ppab_${widget.itemId}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'PPAB_${widget.itemId}.pdf');
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'PPAB_${widget.itemId}_$timestamp.pdf';
          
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

