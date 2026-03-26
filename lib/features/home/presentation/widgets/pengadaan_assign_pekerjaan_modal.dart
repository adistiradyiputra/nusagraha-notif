import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../data/repositories/pengadaan_submit_disposition_repository_impl.dart';
import '../../data/repositories/sip_pegawai_repository_impl.dart';
import '../../domain/entities/pengadaan_need_assign_item.dart';
import '../../domain/entities/sip_pegawai_item.dart';

enum PengadaanKewenangan { assign, memproses }

class PengadaanAssignPekerjaanModal extends StatefulWidget {
  final PengadaanNeedAssignItem item;
  final VoidCallback? onSuccess;

  const PengadaanAssignPekerjaanModal({
    super.key,
    required this.item,
    this.onSuccess,
  });

  @override
  State<PengadaanAssignPekerjaanModal> createState() => _PengadaanAssignPekerjaanModalState();
}

class _PengadaanAssignPekerjaanModalState extends State<PengadaanAssignPekerjaanModal> {
  final _repo = SipPegawaiRepositoryImpl();
  final _submitRepo = PengadaanSubmitDispositionRepositoryImpl();
  final _searchController = TextEditingController();
  Timer? _debounce;
  PengadaanKewenangan _kewenangan = PengadaanKewenangan.assign;
  SipPegawaiItem? _selectedPegawai;

  bool _loading = false;
  bool _loadingSearch = false;
  String? _error;
  List<SipPegawaiItem> _options = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final q = v.trim();
      if (q.length < 4) {
        if (!mounted) return;
        setState(() {
          _options = const [];
          _selectedPegawai = null;
          _error = null;
          _loadingSearch = false;
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _loadingSearch = true;
        _error = null;
        _options = const [];
        _selectedPegawai = null;
      });

      try {
        final res = await _repo.searchPegawaiByNama(q);
        if (!mounted) return;
        setState(() {
          _options = res;
          _loadingSearch = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _loadingSearch = false;
        });
      }
    });
  }

  String _authorizationFor(bool isKembalikan) {
    if (isKembalikan) return 'Menerima Kembali';
    return _kewenangan == PengadaanKewenangan.assign ? 'Assign' : 'Memproses';
  }

  Future<void> _submit({required bool isKembalikan}) async {
    setState(() => _error = null);
    final pegawai = _selectedPegawai;
    if (pegawai == null || pegawai.nik.trim().isEmpty) {
      setState(() => _error = 'Pilih orang terlebih dahulu.');
      return;
    }
    if (widget.item.dispositionId.trim().isEmpty) {
      setState(() => _error = 'Disposition ID kosong. Tidak bisa submit.');
      return;
    }
    if (widget.item.id.trim().isEmpty) {
      setState(() => _error = 'Document ID kosong. Tidak bisa submit.');
      return;
    }

    setState(() => _loading = true);
    try {
      final status = isKembalikan ? '0' : '2';
      await _submitRepo.submit(
        documentId: widget.item.id,
        dispositionId: widget.item.dispositionId,
        toNik: pegawai.nik,
        authorization: _authorizationFor(isKembalikan),
        status: status,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isKembalikan ? 'Berhasil kembalikan.' : 'Berhasil setujui & kirim.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context);
      widget.onSuccess?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep dialog size/position stable when keyboard appears.
    // We remove bottom viewInsets from the layout constraints (so it doesn't shrink),
    // but still add bottom padding INSIDE the scroll view so fields can be scrolled above the keyboard.
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final mq = MediaQuery.of(context);

    return SafeArea(
      child: MediaQuery(
        data: mq.removeViewInsets(removeBottom: true),
        child: Dialog(
          insetPadding: const EdgeInsets.all(AppSizes.lg),
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(AppSizes.lg, AppSizes.lg, AppSizes.lg, AppSizes.lg + bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Assign Pekerjaan',
                              style: AppTextStyles.h3.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                            tooltip: 'Tutup',
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSizes.md),

                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Proses Selanjutnya *',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSizes.xs),
                      TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        decoration: InputDecoration(
                          hintText: 'Ketik nama minimal 4 karakter untuk mencari...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: AppSizes.sm),
                      DropdownButtonFormField<SipPegawaiItem>(
                        value: _selectedPegawai,
                        isExpanded: true,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: 12),
                        ),
                        hint: const Text('-- Pilih dari hasil pencarian --', overflow: TextOverflow.ellipsis),
                        items: _options
                            .map(
                              (x) => DropdownMenuItem<SipPegawaiItem>(
                                value: x,
                                child: Text(
                                  x.displayLabel,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _selectedPegawai = v),
                      ),
                      if (_loadingSearch) ...[
                        const SizedBox(height: AppSizes.sm),
                        Row(
                          children: [
                            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: AppSizes.sm),
                            Text('Mencari...', style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
                          ],
                        ),
                      ],
                      if ((_error ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: AppSizes.sm),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _error!,
                            style: AppTextStyles.bodySmall.copyWith(
                              color: Colors.red.shade600,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: AppSizes.md),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Kewenangan *',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSizes.xs),
                      RadioListTile<PengadaanKewenangan>(
                        value: PengadaanKewenangan.assign,
                        groupValue: _kewenangan,
                        onChanged: (v) => setState(() => _kewenangan = v ?? PengadaanKewenangan.assign),
                        title: const Text('Assign'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                      RadioListTile<PengadaanKewenangan>(
                        value: PengadaanKewenangan.memproses,
                        groupValue: _kewenangan,
                        onChanged: (v) => setState(() => _kewenangan = v ?? PengadaanKewenangan.assign),
                        title: const Text('Memproses'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),

                      const SizedBox(height: AppSizes.lg),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _loading ? null : () => _submit(isKembalikan: true),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFE53E3E),
                                side: const BorderSide(color: Color(0xFFE53E3E)),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
                              ),
                              child: const Text('Kembalikan'),
                            ),
                          ),
                          const SizedBox(width: AppSizes.sm),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _loading ? null : () => _submit(isKembalikan: false),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Setujui & Kirim'),
                            ),
                          ),
                        ],
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


