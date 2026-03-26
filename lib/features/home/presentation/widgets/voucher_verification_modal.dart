import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/utils/web_pdf.dart';
import '../../../../core/widgets/web_pdf_inline_view.dart';
import '../../domain/entities/voucher_need_action_item.dart';
import '../../domain/entities/voucher_submit_disposition_request.dart';
import '../../domain/entities/spp_submit_disposition_request.dart';
import '../../domain/usecases/submit_voucher_disposition_usecase.dart';
import '../../domain/usecases/submit_spp_disposition_usecase.dart';
import '../../data/repositories/spp_approval_repository_impl.dart';
import '../../data/repositories/voucher_approval_repository_impl.dart';

class VoucherVerificationModal extends StatefulWidget {
  final VoucherNeedActionItem voucherItem;
  final Function(bool isApproved, String? remarks)? onApprovalAction;

  const VoucherVerificationModal({
    super.key,
    required this.voucherItem,
    this.onApprovalAction,
  });

  @override
  State<VoucherVerificationModal> createState() => _VoucherVerificationModalState();
}

class _VoucherVerificationModalState extends State<VoucherVerificationModal> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _remarksController = TextEditingController();
  bool _isLoading = false;

  Uint8List? _sppPdfBytes;
  Uint8List? _voucherPengeluaranPdfBytes;
  Uint8List? _voucherPenerimaanPdfBytes;
  bool _isLoadingSppPdf = false;
  bool _isLoadingVoucherPengeluaranPdf = false;
  bool _isLoadingVoucherPenerimaanPdf = false;
  String? _sppPdfError;
  String? _voucherPengeluaranPdfError;
  String? _voucherPenerimaanPdfError;

  // PDF controllers
  PdfControllerPinch? _sppPdfController;
  PdfControllerPinch? _voucherPengeluaranPdfController;
  PdfControllerPinch? _voucherPenerimaanPdfController;
  int _sppCurrentPage = 1;
  int _sppTotalPages = 0;
  int _voucherPengeluaranCurrentPage = 1;
  int _voucherPengeluaranTotalPages = 0;
  int _voucherPenerimaanCurrentPage = 1;
  int _voucherPenerimaanTotalPages = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadPdfs();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _remarksController.dispose();
    _sppPdfController?.dispose();
    _voucherPengeluaranPdfController?.dispose();
    _voucherPenerimaanPdfController?.dispose();
    _cleanupTempFiles();
    super.dispose();
  }

  Future<void> _loadPdfs() async {
    // Load SPP PDF from spp JSON
    if (widget.voucherItem.spp != null && widget.voucherItem.spp!.isNotEmpty) {
      _loadSppPdf();
    }

    // Load Voucher Pengeluaran PDF from file
    if (widget.voucherItem.file != null && widget.voucherItem.file!.isNotEmpty) {
      _loadVoucherPengeluaranPdf();
    }

    // Load Voucher Penerimaan PDF from penerimaan_file
    if (widget.voucherItem.penerimaanFile != null && widget.voucherItem.penerimaanFile!.isNotEmpty) {
      _loadVoucherPenerimaanPdf();
    }
  }

  Future<void> _loadSppPdf() async {
    setState(() {
      _isLoadingSppPdf = true;
      _sppPdfError = null;
    });

    try {
      // Parse spp JSON to get file
      final sppList = json.decode(widget.voucherItem.spp!) as List<dynamic>;
      if (sppList.isNotEmpty) {
        final sppData = sppList.first as Map<String, dynamic>;
        final fileBase64 = sppData['file']?.toString();
        final documentName = sppData['document']?.toString();

        if (fileBase64 != null && fileBase64.isNotEmpty) {
          // Load from base64
          await _loadPdfFromBase64(fileBase64, 'spp');
        } else if (documentName != null && documentName.isNotEmpty) {
          // Load from dakung API
          await _loadDakungPdf(documentName, 'spp');
        }
      }
    } catch (e) {
      setState(() {
        _sppPdfError = 'Error loading SPP PDF: $e';
        _isLoadingSppPdf = false;
      });
    }
  }

  Future<void> _loadVoucherPengeluaranPdf() async {
    setState(() {
      _isLoadingVoucherPengeluaranPdf = true;
      _voucherPengeluaranPdfError = null;
    });

    try {
      await _loadPdfFromBase64(widget.voucherItem.file!, 'voucher_pengeluaran');
    } catch (e) {
      setState(() {
        _voucherPengeluaranPdfError = 'Error loading Voucher Pengeluaran PDF: $e';
        _isLoadingVoucherPengeluaranPdf = false;
      });
    }
  }

  Future<void> _loadVoucherPenerimaanPdf() async {
    setState(() {
      _isLoadingVoucherPenerimaanPdf = true;
      _voucherPenerimaanPdfError = null;
    });

    try {
      await _loadPdfFromBase64(widget.voucherItem.penerimaanFile!, 'voucher_penerimaan');
    } catch (e) {
      setState(() {
        _voucherPenerimaanPdfError = 'Error loading Voucher Penerimaan PDF: $e';
        _isLoadingVoucherPenerimaanPdf = false;
      });
    }
  }

  Future<void> _loadPdfFromBase64(String base64String, String type) async {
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
          if (type == 'spp') {
            _sppPdfBytes = bytesList;
            _isLoadingSppPdf = false;
          } else if (type == 'voucher_pengeluaran') {
            _voucherPengeluaranPdfBytes = bytesList;
            _isLoadingVoucherPengeluaranPdf = false;
          } else if (type == 'voucher_penerimaan') {
            _voucherPenerimaanPdfBytes = bytesList;
            _isLoadingVoucherPenerimaanPdf = false;
          }
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              if (type == 'spp') {
                _sppPdfBytes = bytesList;
                _sppPdfController?.dispose();
                _sppPdfController = PdfControllerPinch(
                  document: PdfDocument.openData(bytesList),
                  initialPage: 1,
                );
                _isLoadingSppPdf = false;
              } else if (type == 'voucher_pengeluaran') {
                _voucherPengeluaranPdfBytes = bytesList;
                _voucherPengeluaranPdfController?.dispose();
                _voucherPengeluaranPdfController = PdfControllerPinch(
                  document: PdfDocument.openData(bytesList),
                  initialPage: 1,
                );
                _isLoadingVoucherPengeluaranPdf = false;
              } else if (type == 'voucher_penerimaan') {
                _voucherPenerimaanPdfBytes = bytesList;
                _voucherPenerimaanPdfController?.dispose();
                _voucherPenerimaanPdfController = PdfControllerPinch(
                  document: PdfDocument.openData(bytesList),
                  initialPage: 1,
                );
                _isLoadingVoucherPenerimaanPdf = false;
              }
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  if (type == 'spp') {
                    _sppTotalPages = document.pagesCount;
                    _sppCurrentPage = 1;
                  } else if (type == 'voucher_pengeluaran') {
                    _voucherPengeluaranTotalPages = document.pagesCount;
                    _voucherPengeluaranCurrentPage = 1;
                  } else if (type == 'voucher_penerimaan') {
                    _voucherPenerimaanTotalPages = document.pagesCount;
                    _voucherPenerimaanCurrentPage = 1;
                  }
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  if (type == 'spp') {
                    _sppPdfError = 'Error loading PDF: $e';
                  } else if (type == 'voucher_pengeluaran') {
                    _voucherPengeluaranPdfError = 'Error loading PDF: $e';
                  } else if (type == 'voucher_penerimaan') {
                    _voucherPenerimaanPdfError = 'Error loading PDF: $e';
                  }
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              if (type == 'spp') {
                _sppPdfError = 'Error loading PDF: $e';
                _isLoadingSppPdf = false;
              } else if (type == 'voucher_pengeluaran') {
                _voucherPengeluaranPdfError = 'Error loading PDF: $e';
                _isLoadingVoucherPengeluaranPdf = false;
              } else if (type == 'voucher_penerimaan') {
                _voucherPenerimaanPdfError = 'Error loading PDF: $e';
                _isLoadingVoucherPenerimaanPdf = false;
              }
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        if (type == 'spp') {
          _sppPdfError = 'Error loading PDF: $e';
          _isLoadingSppPdf = false;
        } else if (type == 'voucher_pengeluaran') {
          _voucherPengeluaranPdfError = 'Error loading PDF: $e';
          _isLoadingVoucherPengeluaranPdf = false;
        } else if (type == 'voucher_penerimaan') {
          _voucherPenerimaanPdfError = 'Error loading PDF: $e';
          _isLoadingVoucherPenerimaanPdf = false;
        }
      });
    }
  }

  Future<void> _loadDakungPdf(String dakungName, String type) async {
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
          if (type == 'spp') {
            _sppPdfBytes = bytesList;
            _isLoadingSppPdf = false;
          }
        });
      } else {
        // For mobile, use pdfx with bytes directly
        try {
          if (mounted) {
            setState(() {
              if (type == 'spp') {
                _sppPdfBytes = bytesList;
                _sppPdfController?.dispose();
                _sppPdfController = PdfControllerPinch(
                  document: PdfDocument.openData(bytesList),
                  initialPage: 1,
                );
                _isLoadingSppPdf = false;
              }
            });
            
            // Get document to get page count
            PdfDocument.openData(bytesList).then((document) {
              if (mounted) {
                setState(() {
                  if (type == 'spp') {
                    _sppTotalPages = document.pagesCount;
                    _sppCurrentPage = 1;
                  }
                });
              }
            }).catchError((e) {
              if (mounted) {
                setState(() {
                  if (type == 'spp') {
                    _sppPdfError = 'Error loading PDF: $e';
                  }
                });
              }
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              if (type == 'spp') {
                _sppPdfError = 'Error loading PDF: $e';
                _isLoadingSppPdf = false;
              }
            });
          }
        }
      }
    } catch (e) {
      setState(() {
        if (type == 'spp') {
          _sppPdfError = 'Error loading dokumen pendukung: $e';
          _isLoadingSppPdf = false;
        }
      });
    }
  }

  Future<void> _cleanupTempFiles() async {
    try {
      if (kIsWeb) return;
      final tempDir = await getTemporaryDirectory();
      final files = [
        '${tempDir.path}/voucher_spp_${widget.voucherItem.id}.pdf',
        '${tempDir.path}/voucher_voucher_pengeluaran_${widget.voucherItem.id}.pdf',
        '${tempDir.path}/voucher_voucher_penerimaan_${widget.voucherItem.id}.pdf',
      ];

      for (final filePath in files) {
        final file = File(filePath);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (e) {
      print('Error cleaning up temp files: $e');
    }
  }

  void _handleApproval(bool isApproved) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Parse workflow from spp JSON
      String? workflowJson;
      if (widget.voucherItem.spp != null && widget.voucherItem.spp!.isNotEmpty) {
        try {
          final sppList = json.decode(widget.voucherItem.spp!) as List<dynamic>;
          if (sppList.isNotEmpty) {
            final sppData = sppList.first as Map<String, dynamic>;
            workflowJson = sppData['workflow']?.toString();
          }
        } catch (e) {
          print('Error parsing spp workflow: $e');
        }
      }

      if (workflowJson == null || workflowJson.isEmpty) {
        throw Exception('Workflow tidak ditemukan. Tidak dapat melakukan approval.');
      }

      // Helper function to normalize authorization_sign
      String normalizeAuthSign(String sign) {
        final normalized = sign.toLowerCase().trim();
        if (normalized == 'ttd' || normalized == 'tandatangan') {
          return 'tandatangan';
        }
        return normalized;
      }

      // Helper function to convert authorization: "Paraf" → "paraf", "Tandatangan" → "ttd"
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

      // Parse spp data to check if SPP approval is needed
      Map<String, dynamic>? sppData;
      String? sppDispositionId;
      int? sppId;
      if (widget.voucherItem.spp != null && widget.voucherItem.spp!.isNotEmpty) {
        try {
          final sppList = json.decode(widget.voucherItem.spp!) as List<dynamic>;
          if (sppList.isNotEmpty) {
            sppData = sppList.first as Map<String, dynamic>;
            final dispositionId = sppData['disposition_id'];
            if (dispositionId != null) {
              sppDispositionId = dispositionId.toString();
              final id = sppData['id'];
              sppId = id is int ? id : (id is String ? int.tryParse(id) : null);
            }
          }
        } catch (e) {
          print('Error parsing spp data: $e');
        }
      }

      final currentAuth = widget.voucherItem.currentAuthorization?.toLowerCase().trim() ?? '';
      final currentAuthSign = normalizeAuthSign(widget.voucherItem.currentAuthorizationSign ?? '');
      
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      
      // Find current urutan for VOUCHER (using voucher_authorization)
      int? voucherCurrentUrutan;
      Map<String, dynamic>? voucherCurrentWorkflowStep;
      for (var wfStep in workflowList) {
        final wfStepMap = wfStep as Map<String, dynamic>;
        final wfVoucherAuth = wfStepMap['voucher_authorization']?.toString() ?? '';
        final wfVoucherAuthSign = wfStepMap['voucher_authorization_sign']?.toString() ?? '';
        
        if (wfVoucherAuth.toLowerCase().trim() == currentAuth && 
            normalizeAuthSign(wfVoucherAuthSign) == currentAuthSign) {
          final wfUrutan = wfStepMap['urutan'];
          voucherCurrentUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
          voucherCurrentWorkflowStep = wfStepMap;
          break;
        }
      }

      // Find current urutan for SPP
      // Catatan: Untuk SPP, urutan mengikuti urutan voucher (workflow sama),
      // jadi kita gunakan urutan yang sama dengan voucherCurrentUrutan.
      int? sppCurrentUrutan;
      Map<String, dynamic>? sppCurrentWorkflowStep;
      if (sppDispositionId != null && sppId != null) {
        sppCurrentUrutan = voucherCurrentUrutan;
        for (var wfStep in workflowList) {
          final wfStepMap = wfStep as Map<String, dynamic>;
          final wfUrutan = wfStepMap['urutan'];
          int? wfUrutanInt;
          if (wfUrutan is int) {
            wfUrutanInt = wfUrutan;
          } else if (wfUrutan is String) {
            wfUrutanInt = int.tryParse(wfUrutan);
          }
          if (wfUrutanInt != null && wfUrutanInt == sppCurrentUrutan) {
            sppCurrentWorkflowStep = wfStepMap;
            break;
          }
        }
      }

      if (voucherCurrentUrutan == null || voucherCurrentWorkflowStep == null) {
        throw Exception('Tidak dapat menentukan urutan voucher dari workflow berdasarkan current authorization');
      }

      if (sppDispositionId != null && sppId != null && (sppCurrentUrutan == null || sppCurrentWorkflowStep == null)) {
        throw Exception('Tidak dapat menentukan urutan SPP dari workflow (mengikuti urutan voucher)');
      }

      // Jaga: jangan kirim urutan kosong ke backend
      if (sppDispositionId != null &&
          sppId != null &&
          (sppCurrentUrutan.toString().trim().isEmpty)) {
        throw Exception('Urutan SPP kosong. Tidak dapat submit approval.');
      }

      print('Voucher Submit: Voucher current urutan=$voucherCurrentUrutan');
      if (sppCurrentUrutan != null) {
        print('Voucher Submit: SPP current urutan=$sppCurrentUrutan');
      }

      // Get next step data from workflow for VOUCHER
      String voucherPreviousStepTo = widget.voucherItem.maker;
      if (voucherCurrentUrutan > 0) {
        for (var step in workflowList) {
          final stepMap = step as Map<String, dynamic>;
          final stepUrutan = stepMap['urutan'];
          int? stepUrutanInt;
          if (stepUrutan is int) {
            stepUrutanInt = stepUrutan;
          } else if (stepUrutan is String) {
            stepUrutanInt = int.tryParse(stepUrutan);
          }
          if (stepUrutanInt != null && stepUrutanInt == voucherCurrentUrutan - 1) {
            voucherPreviousStepTo = stepMap['to']?.toString() ?? widget.voucherItem.maker;
            break;
          }
        }
      }

      final voucherWorkflowData = _getNextStepFromWorkflow(
        workflowList,
        voucherCurrentUrutan,
        isApproved,
        voucherPreviousStepTo,
        useVoucherAuthorization: true, // Use voucher_authorization for voucher
      );

      // Get current authorization from workflow step for VOUCHER
      final voucherCurrentWorkflowAuth = voucherCurrentWorkflowStep['voucher_authorization']?.toString() ?? '';
      final voucherCurrentWorkflowAuthSign = voucherCurrentWorkflowStep['voucher_authorization_sign']?.toString() ?? '';

      // Build VOUCHER request (selalu hit API untuk voucher workflow)
      final voucherRequest = VoucherSubmitDispositionRequest(
        documentType: 't_voucher',
        documentId: widget.voucherItem.id,
        urutan: voucherCurrentUrutan.toString(),
        id: widget.voucherItem.dispositionId,
        status: isApproved ? '2' : '0',
        info: _remarksController.text.isNotEmpty ? _remarksController.text : null,
        to: voucherWorkflowData['to'] as String,
        currentAuthorization: convertAuthorization(voucherCurrentWorkflowAuth),
        currentAuthorizationSign: voucherCurrentWorkflowAuthSign,
        authorization: convertAuthorization(voucherWorkflowData['authorization'] as String),
        authorizationSign: voucherWorkflowData['authorizationSign'] as String,
      );

      print('Voucher Submit Request:');
      print('  - document-id: ${voucherRequest.documentId}');
      print('  - urutan: ${voucherRequest.urutan}');
      print('  - id: ${voucherRequest.id}');
      print('  - status: ${voucherRequest.status}');
      print('  - to: ${voucherRequest.to}');
      print('  - current-authorization: ${voucherRequest.currentAuthorization}');
      print('  - current-authorization-sign: ${voucherRequest.currentAuthorizationSign}');
      print('  - authorization: ${voucherRequest.authorization}');
      print('  - authorization-sign: ${voucherRequest.authorizationSign}');

      // Submit VOUCHER disposition first
      final voucherRepository = VoucherApprovalRepositoryImpl();
      final voucherSubmitUseCase = SubmitVoucherDispositionUseCase(voucherRepository);
      await voucherSubmitUseCase.execute(voucherRequest);

      print('Voucher Submit: Voucher API call successful');

      // If SPP exists, submit SPP disposition
      if (sppDispositionId != null && sppId != null && sppCurrentUrutan != null && sppCurrentWorkflowStep != null) {
        print('Voucher Submit: SPP data found, checking if SPP needs approval...');

        // Get next step data from workflow for SPP
        String sppPreviousStepTo = widget.voucherItem.maker;
        if (sppCurrentUrutan > 0) {
          for (var step in workflowList) {
            final stepMap = step as Map<String, dynamic>;
            final stepUrutan = stepMap['urutan'];
            int? stepUrutanInt;
            if (stepUrutan is int) {
              stepUrutanInt = stepUrutan;
            } else if (stepUrutan is String) {
              stepUrutanInt = int.tryParse(stepUrutan);
            }
            if (stepUrutanInt != null && stepUrutanInt == sppCurrentUrutan - 1) {
              sppPreviousStepTo = stepMap['to']?.toString() ?? widget.voucherItem.maker;
              break;
            }
          }
        }

        final sppWorkflowData = _getNextStepFromWorkflow(
          workflowList,
          sppCurrentUrutan,
          isApproved,
          sppPreviousStepTo,
          useVoucherAuthorization: false, // Use authorization (not voucher_authorization) for SPP
        );

        // Build SPP request (selalu hit API untuk SPP jika ada workflow SPP)
        final sppCurrentWorkflowAuth = sppCurrentWorkflowStep['authorization']?.toString() ?? '';
        final sppCurrentWorkflowAuthSign = sppCurrentWorkflowStep['authorization_sign']?.toString() ?? '';

        final sppRequest = SppSubmitDispositionRequest(
          documentType: 't_spp',
          documentId: sppId.toString(),
          urutan: sppCurrentUrutan.toString(),
          id: sppDispositionId,
          status: isApproved ? '2' : '0',
          info: _remarksController.text.isNotEmpty ? _remarksController.text : null,
          to: sppWorkflowData['to'] as String,
          currentAuthorization: convertAuthorization(sppCurrentWorkflowAuth),
          currentAuthorizationSign: sppCurrentWorkflowAuthSign,
          authorization: convertAuthorization(sppWorkflowData['authorization'] as String),
          authorizationSign: sppWorkflowData['authorizationSign'] as String,
        );

        print('SPP Submit Request:');
        print('  - document-id: ${sppRequest.documentId}');
        print('  - urutan: ${sppRequest.urutan}');
        print('  - id: ${sppRequest.id}');
        print('  - status: ${sppRequest.status}');
        print('  - to: ${sppRequest.to}');
        print('  - current-authorization: ${sppRequest.currentAuthorization}');
        print('  - current-authorization-sign: ${sppRequest.currentAuthorizationSign}');
        print('  - authorization: ${sppRequest.authorization}');
        print('  - authorization-sign: ${sppRequest.authorizationSign}');

        final sppRepository = SppApprovalRepositoryImpl();
        final sppSubmitUseCase = SubmitSppDispositionUseCase(sppRepository);
        await sppSubmitUseCase.execute(sppRequest);

        print('Voucher Submit: SPP API call successful');
      } else {
        print('Voucher Submit: No SPP data found, skipping SPP API call');
      }

      // Call callback to update parent
      await widget.onApprovalAction?.call(
        isApproved,
        _remarksController.text.isNotEmpty ? _remarksController.text : null,
      );

      if (mounted) {
        Navigator.pop(context);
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
            content: Text('Terjadi kesalahan: ${e.toString().replaceAll('Exception: ', '')}'),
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

  /// Get next step data from workflow based on current urutan
  /// For approve: get next step's 'to', 'authorization', and 'authorization_sign' from workflow
  /// For reject: return to previous step's 'from' with empty authorization
  /// useVoucherAuthorization: true for voucher (use voucher_authorization), false for SPP (use authorization)
  Map<String, String> _getNextStepFromWorkflow(
    List<dynamic> workflowList,
    int currentUrutan,
    bool isApproved,
    String currentFrom, {
    required bool useVoucherAuthorization,
  }) {
    try {
      if (isApproved) {
        // For approve: find next step (urutan + 1) in workflow
        final nextUrutan = currentUrutan + 1;
        
        print('Voucher Submit: Looking for next step with urutan=$nextUrutan');
        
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
            print('Voucher Submit: Found next step - urutan=$nextUrutan, nama=${stepMap['nama']}, to=${stepMap['to']}');
            break;
          }
        }

        if (nextStep != null) {
          final nextTo = nextStep['to']?.toString();
          // Use voucher_authorization for voucher, authorization for SPP
          final nextAuthorization = useVoucherAuthorization
              ? (nextStep['voucher_authorization']?.toString() ?? '')
              : (nextStep['authorization']?.toString() ?? '');
          final nextAuthorizationSign = useVoucherAuthorization
              ? (nextStep['voucher_authorization_sign']?.toString() ?? '')
              : (nextStep['authorization_sign']?.toString() ?? '');
          
          if (nextTo != null && nextTo.isNotEmpty && nextTo != 'null') {
            print('${useVoucherAuthorization ? 'Voucher' : 'SPP'} Submit: Next step to=$nextTo, authorization=$nextAuthorization, authorization_sign=$nextAuthorizationSign');
            return {
              'to': nextTo,
              'authorization': nextAuthorization,
              'authorizationSign': nextAuthorizationSign,
            };
          } else {
            throw Exception('Step berikutnya (urutan: $nextUrutan) tidak memiliki field \"to\" yang valid');
          }
        }

        // Jika tidak ada next step, gunakan current step sebagai target (last step tetap hit API)
        // DAN override authorization khusus untuk step terakhir (sesuai requirement backend).
        print('${useVoucherAuthorization ? 'Voucher' : 'SPP'} Submit: No next step found (urutan: $nextUrutan). Using current step as final target with custom authorization.');
        Map<String, dynamic>? currentStep;
        for (var step in workflowList) {
          final stepMap = step as Map<String, dynamic>;
          final stepUrutan = stepMap['urutan'];
          int? stepUrutanInt;
          if (stepUrutan is int) {
            stepUrutanInt = stepUrutan;
          } else if (stepUrutan is String) {
            stepUrutanInt = int.tryParse(stepUrutan);
          }
          if (stepUrutanInt != null && stepUrutanInt == currentUrutan) {
            currentStep = stepMap;
            break;
          }
        }

        if (currentStep == null) {
          throw Exception('Tidak dapat menemukan current step di workflow untuk urutan: $currentUrutan');
        }

        // Untuk step terakhir, parameter `to` juga dikosongkan (sesuai requirement Arsip/Register)
        final currentTo = '';
        // Khusus last step:
        // - Voucher  : authorization = "Register", authorization-sign = "" (string kosong)
        // - SPP      : authorization = "Arsip",   authorization-sign = "" (string kosong)
        final currentAuthorization = useVoucherAuthorization ? 'Register' : 'Arsip';
        final currentAuthorizationSign = '';

        return {
          'to': currentTo,
          'authorization': currentAuthorization,
          'authorizationSign': currentAuthorizationSign,
        };
      } else {
        // For reject: return to previous step (currentFrom) with empty authorization
        print('Voucher Submit: Reject, current urutan=$currentUrutan, returning to: $currentFrom');
        return {
          'to': currentFrom,
          'authorization': '', // Empty for reject
          'authorizationSign': '', // Empty for reject
        };
      }
    } catch (e) {
      print('Error getting next step from workflow: $e');
      print('Current urutan: $currentUrutan');
      rethrow;
    }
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
                  Icons.verified_user,
                  color: Colors.white,
                  size: 24,
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: Text(
                    'Verifikasi Voucher',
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
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppColors.primaryBlue,
              labelColor: AppColors.primaryBlue,
              unselectedLabelColor: Colors.grey,
              labelStyle: AppTextStyles.bodyMedium.copyWith(
                fontWeight: FontWeight.bold,
              ),
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'SPP'),
                Tab(text: 'Voucher Pengeluaran'),
                Tab(text: 'Voucher Penerimaan'),
                Tab(text: 'Alur Kewenangan'),
              ],
            ),
          ),

          // Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildSppTab(),
                _buildVoucherPengeluaranTab(),
                _buildVoucherPenerimaanTab(),
                _buildAlurKewenanganTab(),
              ],
            ),
          ),

          // Action Buttons
          _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildSppTab() {
    if (kIsWeb) {
      return _buildWebPdfPreview(
        bytes: _sppPdfBytes,
        isLoading: _isLoadingSppPdf,
        error: _sppPdfError,
        title: 'SPP',
        filename: 'SPP_${widget.voucherItem.id}.pdf',
      );
    }
    if (_isLoadingSppPdf) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_sppPdfError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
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
                _sppPdfError!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_sppPdfController == null) {
      return Center(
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
              'Tidak ada dokumen SPP',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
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
                  onPressed: () {
                    _showSppPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$_sppCurrentPage / $_sppTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _sppPdfController?.previousPage(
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
                    _sppPdfController?.nextPage(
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
                  onPressed: () => _downloadSppDocument(),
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

        // PDF Viewer
        Expanded(
          child: PdfViewPinch(
            controller: _sppPdfController!,
            onDocumentLoaded: (document) {
              setState(() {
                _sppTotalPages = document.pagesCount;
              });
            },
            onPageChanged: (page) {
              setState(() {
                _sppCurrentPage = page;
              });
            },
            onDocumentError: (error) {
              setState(() {
                _sppPdfError = 'Error loading PDF: $error';
              });
            },
            minScale: 0.5,
            maxScale: 3.0,
          ),
        ),
      ],
    );
  }

  Widget _buildVoucherPengeluaranTab() {
    if (kIsWeb) {
      return _buildWebPdfPreview(
        bytes: _voucherPengeluaranPdfBytes,
        isLoading: _isLoadingVoucherPengeluaranPdf,
        error: _voucherPengeluaranPdfError,
        title: 'Voucher Pengeluaran',
        filename: 'Voucher_Pengeluaran_${widget.voucherItem.id}.pdf',
      );
    }
    if (_isLoadingVoucherPengeluaranPdf) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_voucherPengeluaranPdfError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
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
                _voucherPengeluaranPdfError!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_voucherPengeluaranPdfController == null) {
      return Center(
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
              'Tidak ada dokumen Voucher Pengeluaran',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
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
                  onPressed: () {
                    _showVoucherPengeluaranPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$_voucherPengeluaranCurrentPage / $_voucherPengeluaranTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _voucherPengeluaranPdfController?.previousPage(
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
                    _voucherPengeluaranPdfController?.nextPage(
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
                  onPressed: () => _downloadVoucherPengeluaranDocument(),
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

        // PDF Viewer
        Expanded(
          child: PdfViewPinch(
            controller: _voucherPengeluaranPdfController!,
            onDocumentLoaded: (document) {
              setState(() {
                _voucherPengeluaranTotalPages = document.pagesCount;
              });
            },
            onPageChanged: (page) {
              setState(() {
                _voucherPengeluaranCurrentPage = page;
              });
            },
            onDocumentError: (error) {
              setState(() {
                _voucherPengeluaranPdfError = 'Error loading PDF: $error';
              });
            },
            minScale: 0.5,
            maxScale: 3.0,
          ),
        ),
      ],
    );
  }

  Widget _buildVoucherPenerimaanTab() {
    if (kIsWeb) {
      return _buildWebPdfPreview(
        bytes: _voucherPenerimaanPdfBytes,
        isLoading: _isLoadingVoucherPenerimaanPdf,
        error: _voucherPenerimaanPdfError,
        title: 'Voucher Penerimaan',
        filename: 'Voucher_Penerimaan_${widget.voucherItem.id}.pdf',
      );
    }
    if (_isLoadingVoucherPenerimaanPdf) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_voucherPenerimaanPdfError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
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
                _voucherPenerimaanPdfError!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_voucherPenerimaanPdfController == null) {
      return Center(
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
              'Tidak ada dokumen Voucher Penerimaan',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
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
                  onPressed: () {
                    _showVoucherPenerimaanPageNavigationDialog();
                  },
                  icon: const Icon(Icons.menu, size: 18),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                Text('$_voucherPenerimaanCurrentPage / $_voucherPenerimaanTotalPages', style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () {
                    _voucherPenerimaanPdfController?.previousPage(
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
                    _voucherPenerimaanPdfController?.nextPage(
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
                  onPressed: () => _downloadVoucherPenerimaanDocument(),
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

        // PDF Viewer
        Expanded(
          child: PdfViewPinch(
            controller: _voucherPenerimaanPdfController!,
            onDocumentLoaded: (document) {
              setState(() {
                _voucherPenerimaanTotalPages = document.pagesCount;
              });
            },
            onPageChanged: (page) {
              setState(() {
                _voucherPenerimaanCurrentPage = page;
              });
            },
            onDocumentError: (error) {
              setState(() {
                _voucherPenerimaanPdfError = 'Error loading PDF: $error';
              });
            },
            minScale: 0.5,
            maxScale: 3.0,
          ),
        ),
      ],
    );
  }

  Widget _buildAlurKewenanganTab() {
    // Parse workflow from spp JSON
    String? workflowJson = widget.voucherItem.workflowPenerimaan;
    if (workflowJson == null || workflowJson.isEmpty) {
      if (widget.voucherItem.spp != null && widget.voucherItem.spp!.isNotEmpty) {
        try {
          final sppList = json.decode(widget.voucherItem.spp!) as List<dynamic>;
          if (sppList.isNotEmpty) {
            final sppData = sppList.first as Map<String, dynamic>;
            workflowJson = sppData['workflow']?.toString();
          }
        } catch (e) {
          print('Error parsing spp workflow: $e');
        }
      }
    }

    if (workflowJson == null || workflowJson.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.timeline,
              size: 64,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              'Tidak ada data alur kewenangan',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return _buildWorkflowTimeline(workflowJson);
  }

  Widget _buildWorkflowTimeline(String workflowJson) {
    try {
      final workflowList = json.decode(workflowJson) as List<dynamic>;
      
      // Get current authorization to determine pending step
      final currentAuth = widget.voucherItem.currentAuthorization?.toLowerCase().trim() ?? '';
      final currentAuthSign = widget.voucherItem.currentAuthorizationSign?.toLowerCase().trim() ?? '';

      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Alur Kewenangan',
              style: AppTextStyles.h3.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSizes.md),
            if (workflowList.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSizes.lg),
                  child: Text(
                    'Tidak ada data alur kewenangan',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              )
            else
              ...workflowList.asMap().entries.map((entry) {
                final index = entry.key;
                final step = entry.value as Map<String, dynamic>;
                final isLast = index == workflowList.length - 1;
                
                return _buildTimelineStep(step, currentAuth, currentAuthSign, isLast);
              }).toList(),
          ],
        ),
      );
    } catch (e) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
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
                'Error parsing workflow',
                style: AppTextStyles.bodyLarge.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSizes.xs),
              Text(
                e.toString(),
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildTimelineStep(
    Map<String, dynamic> step,
    String currentAuth,
    String currentAuthSign,
    bool isLast,
  ) {
    final authorizationSign = step['authorization_sign']?.toString() ?? '';
    final authorization = step['authorization']?.toString() ?? '';
    final voucherAuthSign = step['voucher_authorization_sign']?.toString() ?? '';
    final voucherAuth = step['voucher_authorization']?.toString() ?? '';
    final jabatan = step['jabatan']?.toString() ?? '';
    final nama = step['nama']?.toString() ?? '';

    // Determine role - prefer voucher authorization if available
    String role = '';
    String sppInfo = '';
    String buktiInfo = '';
    
    // Format SPP info (authorization_sign + authorization)
    if (authorizationSign.isNotEmpty && authorizationSign != 'null' && authorizationSign != '-') {
      sppInfo = authorizationSign;
      if (authorization.isNotEmpty && authorization != 'null' && authorization != '-') {
        sppInfo = '$authorizationSign $authorization';
      }
    } else if (authorization.isNotEmpty && authorization != 'null' && authorization != '-') {
      sppInfo = authorization;
    }

    // Format BUKTI info (voucher_authorization_sign + voucher_authorization)
    if (voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-') {
      buktiInfo = voucherAuthSign;
      if (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-') {
        buktiInfo = '$voucherAuthSign $voucherAuth';
      }
    } else if (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-') {
      buktiInfo = voucherAuth;
    }

    // Determine role - prefer voucher authorization
    if (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-') {
      if (voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-') {
        role = '$voucherAuthSign $voucherAuth';
      } else {
        role = voucherAuth;
      }
    } else if (authorization.isNotEmpty && authorization != 'null' && authorization != '-') {
      if (authorizationSign.isNotEmpty && authorizationSign != 'null' && authorizationSign != '-') {
        role = '$authorizationSign $authorization';
      } else {
        role = authorization;
      }
    }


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
                color: Colors.green,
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
                height: 80,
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
                  Text(
                    nama,
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSizes.xs),
                  Text(
                    jabatan,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (role.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.xs),
                    Text(
                      role,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (sppInfo.isNotEmpty || buktiInfo.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.xs),
                    Wrap(
                      spacing: AppSizes.xs,
                      runSpacing: AppSizes.xs,
                      children: [
                        if (sppInfo.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSizes.xs,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: Text(
                              'SPP: $sppInfo',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: Colors.blue.shade700,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        if (buktiInfo.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSizes.xs,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(AppSizes.radiusXs),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Text(
                              'BUKTI: $buktiInfo',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: Colors.green.shade700,
                                fontSize: 10,
                              ),
                            ),
                          ),
                      ],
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


  void _showSppPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$_sppTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= _sppTotalPages) {
              _sppPdfController?.animateToPage(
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

  void _showVoucherPengeluaranPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$_voucherPengeluaranTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= _voucherPengeluaranTotalPages) {
              _voucherPengeluaranPdfController?.animateToPage(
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

  void _showVoucherPenerimaanPageNavigationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to Page'),
        content: TextField(
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter page number (1-$_voucherPenerimaanTotalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final page = int.tryParse(value);
            if (page != null && page >= 1 && page <= _voucherPenerimaanTotalPages) {
              _voucherPenerimaanPdfController?.animateToPage(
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

  Future<void> _downloadSppDocument() async {
    if (kIsWeb) {
      final bytes = _sppPdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak tersedia')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'SPP_${widget.voucherItem.id}.pdf');
      return;
    }
    final bytes = _sppPdfBytes;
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
      final tempFile = File('${tempDir.path}/spp_${widget.voucherItem.id}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'SPP_${widget.voucherItem.id}.pdf');
      
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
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

  Future<void> _downloadVoucherPengeluaranDocument() async {
    if (kIsWeb) {
      final bytes = _voucherPengeluaranPdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak tersedia')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'Voucher_Pengeluaran_${widget.voucherItem.id}.pdf');
      return;
    }
    final bytes = _voucherPengeluaranPdfBytes;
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
      final tempFile = File('${tempDir.path}/voucher_pengeluaran_${widget.voucherItem.id}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'Voucher_Pengeluaran_${widget.voucherItem.id}.pdf');
      
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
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

  Future<void> _downloadVoucherPenerimaanDocument() async {
    if (kIsWeb) {
      final bytes = _voucherPenerimaanPdfBytes;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak tersedia')),
        );
        return;
      }
      await downloadPdfBytes(bytes, filename: 'Voucher_Penerimaan_${widget.voucherItem.id}.pdf');
      return;
    }
    final bytes = _voucherPenerimaanPdfBytes;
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
      final tempFile = File('${tempDir.path}/voucher_penerimaan_${widget.voucherItem.id}_temp.pdf');
      await tempFile.writeAsBytes(bytes);

      final pdfPath = await _downloadPdfToDownloads(tempFile.path, 'Voucher_Penerimaan_${widget.voucherItem.id}.pdf');
      
      if (context.mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        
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
      final file = File('${downloadsDir.path}/$fileName');
      await sourceFile.copy(file.path);
      return file.path;
    } catch (e) {
      rethrow;
    }
  }

  Widget _buildWebPdfPreview({
    required Uint8List? bytes,
    required bool isLoading,
    required String? error,
    required String title,
    required String filename,
  }) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null && error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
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
                error,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    if (bytes == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.picture_as_pdf, size: 64, color: AppColors.textSecondary),
            const SizedBox(height: AppSizes.sm),
            Text(
              'Tidak ada dokumen $title',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return WebPdfInlineView(bytes: bytes, filename: '${title}_${widget.voucherItem.id}.pdf');
  }

  Widget _buildActionButtons() {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: Column(
        children: [
          // Remarks field
          TextField(
            controller: _remarksController,
            decoration: InputDecoration(
              hintText: 'Keterangan (opsional)',
              hintStyle: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              contentPadding: const EdgeInsets.all(AppSizes.sm),
            ),
            maxLines: 3,
            style: AppTextStyles.bodyMedium,
          ),
          const SizedBox(height: AppSizes.md),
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
    );
  }
}

