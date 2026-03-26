import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfx/pdfx.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../../../core/utils/web_pdf.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/ppab_approval_repository_impl.dart';

class DakungPdfViewer extends StatefulWidget {
  final String? dakungName;
  final String itemId;
  final String emptyText;

  const DakungPdfViewer({
    super.key,
    required this.dakungName,
    required this.itemId,
    this.emptyText = 'Dokumen pendukung belum tersedia',
  });

  @override
  State<DakungPdfViewer> createState() => _DakungPdfViewerState();
}

class _DakungPdfViewerState extends State<DakungPdfViewer> {
  Uint8List? _pdfBytes;
  String _errorMessage = '';
  bool _isLoading = false;
  PdfControllerPinch? _pdfController;
  int _currentPage = 1;
  int _totalPages = 0;
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializeNotifications();
    }
    if (widget.dakungName != null && widget.dakungName!.trim().isNotEmpty) {
      _load();
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isLoading) return;
    final dakung = widget.dakungName?.trim() ?? '';
    if (dakung.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final repo = PpabApprovalRepositoryImpl();
      final base64 = await repo.getPpabDakungBase64(dakung);

      String base64Data = base64;
      if (base64Data.contains(',')) {
        base64Data = base64Data.split(',')[1];
      }

      final bytes = base64Decode(base64Data);
      final bytesList = Uint8List.fromList(bytes);
      
      if (kIsWeb) {
        setState(() {
          _pdfBytes = bytesList;
          _isLoading = false;
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              _pdfBytes = bytesList;
              _pdfController = PdfControllerPinch(
                document: PdfDocument.openData(bytesList),
                initialPage: 1,
              );
              _isLoading = false;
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
                  _errorMessage = 'Error loading PDF: $e';
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _errorMessage = 'Error loading PDF: $e';
              _isLoading = false;
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error loading dokumen pendukung: $e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dakung = widget.dakungName?.trim() ?? '';
    if (dakung.isEmpty) {
      return Center(child: Text(widget.emptyText));
    }

    if (_errorMessage.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
              const SizedBox(height: AppSizes.sm),
              Text(
                _errorMessage,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.sm),
              ElevatedButton(
                onPressed: _load,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!kIsWeb && _pdfController == null && _pdfBytes == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (bytes == null) {
        return Center(child: Text(widget.emptyText));
      }
      return WebPdfInlineView(bytes: bytes, filename: 'DAKUNG_${widget.itemId}.pdf');
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const SizedBox(width: AppSizes.md),
                IconButton(
                  onPressed: _showPageNavigationDialog,
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                ),
                Text('$_currentPage / $_totalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _pdfController?.previousPage(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                    );
                  },
                  icon: const Icon(Icons.arrow_back, size: 18),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                ),
                IconButton(
                  onPressed: _openPdf,
                  icon: const Icon(Icons.download, size: 18),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _buildPdfViewer()),
      ],
    );
  }

  Widget _buildPdfViewer() {
    if (_pdfController == null) {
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
          _errorMessage = 'Error loading PDF: $error';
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

  Future<void> _openPdf() async {
    if (kIsWeb) {
      final bytes = _pdfBytes;
      if (bytes == null) return;
      await downloadPdfBytes(bytes, filename: 'DAKUNG_${widget.itemId}.pdf');
      return;
    }
    final bytes = _pdfBytes;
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
      final tempFile = File('${tempDir.path}/dakung_${widget.itemId}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'DAKUNG_${widget.itemId}.pdf');
      
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
        if (pdfPath != null) {
          // Generate filename for notification
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'DAKUNG_${widget.itemId}_$timestamp.pdf';
          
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


