import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_text_styles.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/approval_notification_service.dart';
import '../models/disposisi_instruksi_model.dart';
import '../models/disposisi_penerima_model.dart';

/// Overlay picker penerima: area atas transparan (barrier terlihat), sheet putih 50% di bawah.
class _PenerimaPickerOverlay extends StatefulWidget {
  final List<DisposisiPenerimaItem> penerimaList;
  final DisposisiPenerimaItem? selected;

  const _PenerimaPickerOverlay({
    required this.penerimaList,
    this.selected,
  });

  @override
  State<_PenerimaPickerOverlay> createState() => _PenerimaPickerOverlayState();
}

class _PenerimaPickerOverlayState extends State<_PenerimaPickerOverlay> {
  late final TextEditingController _searchController;
  late List<DisposisiPenerimaItem> _filtered;
  final ScrollController _listScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filtered = List.from(widget.penerimaList);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  void _filter(String q) {
    q = q.trim().toLowerCase();
    setState(() {
      _filtered = widget.penerimaList
          .where((p) =>
              p.nama.toLowerCase().contains(q) ||
              p.jabatanSingkat.toLowerCase().contains(q) ||
              p.jabatan.toLowerCase().contains(q))
          .toList();
    });
  }

  void _selectAndClose(DisposisiPenerimaItem p) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(p);
  }

  Widget _buildSheetContent() {
    return Column(
      children: [
        const SizedBox(height: 12),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.borderLight,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSizes.lg, 0, 0, 0),
          child: Row(
            children: [
              Expanded(
                child: Center(
                  child: Text(
                    'Pilih Penerima Disposisi',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(foregroundColor: Colors.black87),
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.black),
            decoration: InputDecoration(
              hintText: 'Cari penerima...',
              hintStyle: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
              prefixIcon: const Icon(Icons.search, color: Colors.black54),
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: Colors.white,
            ),
            onChanged: _filter,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            controller: _listScrollController,
            padding: const EdgeInsets.only(bottom: AppSizes.xl),
            itemCount: _filtered.length,
            itemBuilder: (_, i) {
              final p = _filtered[i];
              final selected = widget.selected?.userId == p.userId &&
                  widget.selected?.jabatanId == p.jabatanId;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.lg,
                  vertical: 4,
                ),
                title: Text(
                  p.nama,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                subtitle: Text(
                  p.jabatanSingkat.isNotEmpty ? p.jabatanSingkat : p.jabatan,
                  style: const TextStyle(color: Colors.black87),
                ),
                trailing: selected
                    ? const Icon(Icons.check_circle, color: AppColors.success)
                    : null,
                onTap: () => _selectAndClose(p),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final height = mediaQuery.size.height;
    final bottomInset = mediaQuery.viewInsets.bottom;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(bottom: bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: height * 0.30,
                  maxHeight: height * 0.58,
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: _buildSheetContent(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Picker penerima disposisi — widget terpisah agar controller & state di-dispose saat sheet ditutup.
class _PenerimaPickerSheet extends StatefulWidget {
  final List<DisposisiPenerimaItem> penerimaList;
  final DisposisiPenerimaItem? selected;

  const _PenerimaPickerSheet({
    required this.penerimaList,
    this.selected,
  });

  @override
  State<_PenerimaPickerSheet> createState() => _PenerimaPickerSheetState();
}

class _PenerimaPickerSheetState extends State<_PenerimaPickerSheet> {
  late final TextEditingController _searchController;
  late List<DisposisiPenerimaItem> _filtered;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filtered = List.from(widget.penerimaList);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filter(String q) {
    q = q.trim().toLowerCase();
    setState(() {
      _filtered = widget.penerimaList
          .where((p) =>
              p.nama.toLowerCase().contains(q) ||
              p.jabatanSingkat.toLowerCase().contains(q) ||
              p.jabatan.toLowerCase().contains(q))
          .toList();
    });
  }

  void _selectAndClose(DisposisiPenerimaItem p) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(p);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        color: Colors.white,
        child: DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          builder: (_, scrollController) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSizes.lg, 0, 0, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: Text(
                            'Pilih Penerima Disposisi',
                            style: AppTextStyles.bodyLarge.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                        style: IconButton.styleFrom(foregroundColor: Colors.black87),
                        padding: const EdgeInsets.all(8),
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.black),
                    decoration: InputDecoration(
                      hintText: 'Cari penerima...',
                      hintStyle: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
                      prefixIcon: const Icon(Icons.search, color: Colors.black54),
                      border: const OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: _filter,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: AppSizes.xl),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final p = _filtered[i];
                      final selected = widget.selected?.userId == p.userId &&
                          widget.selected?.jabatanId == p.jabatanId;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.lg,
                          vertical: 4,
                        ),
                        title: Text(
                          p.nama,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.black,
                          ),
                        ),
                        subtitle: Text(
                          p.jabatanSingkat.isNotEmpty ? p.jabatanSingkat : p.jabatan,
                          style: const TextStyle(color: Colors.black87),
                        ),
                        trailing: selected
                            ? const Icon(Icons.check_circle, color: AppColors.success)
                            : null,
                        onTap: () => _selectAndClose(p),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay picker isi disposisi: area atas transparan (barrier terlihat), sheet putih 50% di bawah.
class _InstruksiPickerOverlay extends StatefulWidget {
  final List<DisposisiInstruksiItem> instruksiList;
  /// Daftar instruksi yang saat ini sudah dipilih di form utama.
  final List<DisposisiInstruksiItem> selected;

  const _InstruksiPickerOverlay({
    required this.instruksiList,
    this.selected = const [],
  });

  @override
  State<_InstruksiPickerOverlay> createState() => _InstruksiPickerOverlayState();
}

class _InstruksiPickerOverlayState extends State<_InstruksiPickerOverlay> {
  late final TextEditingController _searchController;
  late List<DisposisiInstruksiItem> _filtered;
  final ScrollController _listScrollController = ScrollController();
  late Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filtered = List.from(widget.instruksiList);
    _selectedIds =
        widget.selected.map((e) => e.instruksiId).toSet();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  void _filter(String q) {
    q = q.trim().toLowerCase();
    setState(() {
      _filtered = widget.instruksiList
          .where((i) => i.instruksi.toLowerCase().contains(q))
          .toList();
    });
  }

  void _toggleSelection(DisposisiInstruksiItem i) {
    setState(() {
      if (_selectedIds.contains(i.instruksiId)) {
        _selectedIds.remove(i.instruksiId);
      } else {
        _selectedIds.add(i.instruksiId);
      }
    });
  }

  void _submitSelection() {
    FocusScope.of(context).unfocus();
    final selectedItems = widget.instruksiList
        .where((i) => _selectedIds.contains(i.instruksiId))
        .toList();
    Navigator.of(context).pop(selectedItems);
  }

  Widget _buildSheetContent() {
    return Column(
      children: [
        const SizedBox(height: 12),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.borderLight,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSizes.lg, 0, 0, 0),
          child: Row(
            children: [
              Expanded(
                child: Center(
                  child: Text(
                    'Pilih Isi Disposisi',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(foregroundColor: Colors.black87),
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.black),
            decoration: InputDecoration(
              hintText: 'Cari isi disposisi...',
              hintStyle: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
              prefixIcon: const Icon(Icons.search, color: Colors.black54),
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: Colors.white,
            ),
            onChanged: _filter,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            controller: _listScrollController,
            padding: const EdgeInsets.only(bottom: AppSizes.xl),
            itemCount: _filtered.length,
            itemBuilder: (_, i) {
              final item = _filtered[i];
              final selected = _selectedIds.contains(item.instruksiId);
              return CheckboxListTile(
                value: selected,
                onChanged: (_) => _toggleSelection(item),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.lg,
                  vertical: 4,
                ),
                title: Text(
                  item.instruksi,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.black,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.trailing,
                activeColor: AppColors.success,
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.lg,
            0,
            AppSizes.lg,
            AppSizes.lg,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _selectedIds.isEmpty ? null : _submitSelection,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gradientBlue,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text(
                'Pilih',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final height = mediaQuery.size.height;
    final bottomInset = mediaQuery.viewInsets.bottom;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(bottom: bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: height * 0.30,
                  maxHeight: height * 0.58,
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: _buildSheetContent(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Picker Isi Disposisi — searchable modal, putih, teks hitam (seperti Kepada).
class _InstruksiPickerSheet extends StatefulWidget {
  final List<DisposisiInstruksiItem> instruksiList;
  final DisposisiInstruksiItem? selected;

  const _InstruksiPickerSheet({
    required this.instruksiList,
    this.selected,
  });

  @override
  State<_InstruksiPickerSheet> createState() => _InstruksiPickerSheetState();
}

class _InstruksiPickerSheetState extends State<_InstruksiPickerSheet> {
  late final TextEditingController _searchController;
  late List<DisposisiInstruksiItem> _filtered;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _filtered = List.from(widget.instruksiList);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filter(String q) {
    q = q.trim().toLowerCase();
    setState(() {
      _filtered = widget.instruksiList
          .where((i) => i.instruksi.toLowerCase().contains(q))
          .toList();
    });
  }

  void _selectAndClose(DisposisiInstruksiItem i) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(i);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        color: Colors.white,
        child: DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          builder: (_, scrollController) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSizes.lg, 0, 0, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: Text(
                            'Pilih Isi Disposisi',
                            style: AppTextStyles.bodyLarge.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                        style: IconButton.styleFrom(foregroundColor: Colors.black87),
                        padding: const EdgeInsets.all(8),
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Colors.black),
                    decoration: InputDecoration(
                      hintText: 'Cari isi disposisi...',
                      hintStyle: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
                      prefixIcon: const Icon(Icons.search, color: Colors.black54),
                      border: const OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: _filter,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: AppSizes.xl),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final item = _filtered[i];
                      final selected = widget.selected?.instruksiId == item.instruksiId;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.lg,
                          vertical: 4,
                        ),
                        title: Text(
                          item.instruksi,
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            color: Colors.black,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(Icons.check_circle, color: AppColors.success)
                            : null,
                        onTap: () => _selectAndClose(item),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal "Disposisikan Surat": Kepada (penerima), Isi Disposisi, Tanggal Penyelesaian, Catatan.
/// Tanpa Notifikasi dan tanpa upload lampiran (mobile).
/// [smAlurId] dan [smId] wajib (dari timeline/detail surat masuk).
Future<bool?> showDisposisikanModal(
  BuildContext context, {
  required String smAlurId,
  required String smId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.65),
    builder: (ctx) => _DisposisikanSheet(
      smAlurId: smAlurId,
      smId: smId,
    ),
  );
}

class _DisposisikanSheet extends StatefulWidget {
  final String smAlurId;
  final String smId;

  const _DisposisikanSheet({
    required this.smAlurId,
    required this.smId,
  });

  @override
  State<_DisposisikanSheet> createState() => _DisposisikanSheetState();
}

class _DisposisikanSheetState extends State<_DisposisikanSheet> {
  List<DisposisiPenerimaItem> _penerimaList = [];
  List<DisposisiInstruksiItem> _instruksiList = [];
  bool _loadingPenerima = true;
  bool _loadingInstruksi = true;
  String? _errorPenerima;
  String? _errorInstruksi;

  DisposisiPenerimaItem? _selectedPenerima;
  /// Bisa memilih lebih dari satu isi disposisi.
  List<DisposisiInstruksiItem> _selectedInstruksiList = [];
  DateTime? _tanggalPenyelesaian;
  final TextEditingController _catatanController = TextEditingController();

  bool _submitting = false;
  final ScrollController _contentScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadPenerima();
    _loadInstruksi();
  }

  @override
  void dispose() {
    _catatanController.dispose();
    _contentScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPenerima() async {
    setState(() {
      _loadingPenerima = true;
      _errorPenerima = null;
    });
    try {
      final endpoint =
          '${ApiConstants.nusarekaDisposisiPenerimaEndpoint}?sm_alur_id=${Uri.encodeComponent(widget.smAlurId)}';
      final response = await ApiService.getNusareka(endpoint);
      if (!mounted) return;
      final list = DisposisiPenerimaItem.fromApiResponse(response);
      setState(() {
        _penerimaList = list;
        _loadingPenerima = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorPenerima = e.toString().replaceAll('Exception: ', '');
        _loadingPenerima = false;
      });
    }
  }

  Future<void> _loadInstruksi() async {
    setState(() {
      _loadingInstruksi = true;
      _errorInstruksi = null;
    });
    try {
      final response =
          await ApiService.getNusareka(ApiConstants.nusarekaDisposisiInstruksiEndpoint);
      if (!mounted) return;
      final list = DisposisiInstruksiItem.fromApiResponse(response);
      setState(() {
        _instruksiList = list;
        _loadingInstruksi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorInstruksi = e.toString().replaceAll('Exception: ', '');
        _loadingInstruksi = false;
      });
    }
  }

  Future<void> _pickTanggal() async {
    final initial = _tanggalPenyelesaian ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now(),
      lastDate: DateTime(initial.year + 2),
    );
    if (picked != null && mounted) {
      setState(() => _tanggalPenyelesaian = picked);
    }
  }

  void _openPenerimaPicker() {
    if (_penerimaList.isEmpty && !_loadingPenerima) return;

    showGeneralDialog<DisposisiPenerimaItem?>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      barrierLabel: '',
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, __) => _PenerimaPickerOverlay(
        penerimaList: _penerimaList,
        selected: _selectedPenerima,
      ),
    ).then((p) {
      if (p != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _selectedPenerima = p);
        });
      }
    });
  }

  void _openInstruksiPicker() {
    if (_instruksiList.isEmpty && !_loadingInstruksi) return;
    showGeneralDialog<List<DisposisiInstruksiItem>?>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black54,
      barrierLabel: '',
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, __) => _InstruksiPickerOverlay(
        instruksiList: _instruksiList,
        selected: _selectedInstruksiList,
      ),
    ).then((list) {
      if (list != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _selectedInstruksiList = list);
        });
      }
    });
  }

  Future<void> _submit() async {
    if (_selectedPenerima == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih penerima disposisi (Kepada).'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    if (_selectedInstruksiList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih minimal satu isi disposisi.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    if (_tanggalPenyelesaian == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih tanggal penyelesaian.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      // Waktu saat disposisi dikirim (untuk kolom Diterima di timeline — hindari jam/tahun salah di backend)
      final now = DateTime.now();
      final waktuDiterimaStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      // Body dasar yang selalu dikirim
      final body = <String, dynamic>{
        'sm_alur_id': widget.smAlurId,
        'sm_id': widget.smId,
        'penerima': [_selectedPenerima!.toPostItem()],
        'sd_catatan': _catatanController.text.trim(),
        'sd_tgl_penyelesaian':
            '${_tanggalPenyelesaian!.year}-${_tanggalPenyelesaian!.month.toString().padLeft(2, '0')}-${_tanggalPenyelesaian!.day.toString().padLeft(2, '0')}',
        'waktu_diterima': waktuDiterimaStr,
      };

      // Mapping ke format API:
      // - 1 instruksi  → instruksi_id: 111
      // - >1 instruksi → instruksi_ids: [111, 112, ...]
      if (_selectedInstruksiList.length == 1) {
        body['instruksi_id'] =
            int.tryParse(_selectedInstruksiList.first.instruksiId) ?? 0;
      } else {
        body['instruksi_ids'] = _selectedInstruksiList
            .map((e) => int.tryParse(e.instruksiId) ?? 0)
            .toList();
      }

      // DEBUG: log body sebelum kirim request, untuk memastikan tombol Disposisikan benar-benar men-trigger API.
      // Hapus atau komentari log ini saat sudah tidak dibutuhkan.
      // ignore: avoid_print
      print('DEBUG DISPOSISIKAN BODY: $body');

      final response = await ApiService.postNusareka(
        ApiConstants.nusarekaDisposisiSimpanEndpoint,
        body,
      );
      if (!mounted) return;
      final success = response['success'] == true;
      final msg = response['msg']?.toString() ?? '';
      setState(() => _submitting = false);
      if (success) {
        // Push notif: Disposisi dari orang lain ke penerima
        final nik = _selectedPenerima!.userId.trim();
        if (nik.isNotEmpty) {
          final pendispoName = (context.read<AuthProvider>().user?.fullName ?? '').trim();
          final bodyText = pendispoName.isNotEmpty
              ? 'Anda menerima disposisi surat masuk dari $pendispoName.'
              : 'Anda menerima disposisi surat masuk.';
          ApprovalNotificationService.sendNusarekaNotification(
            nik: nik,
            documentId: widget.smId,
            type: 'disposisi',
            title: 'Disposisi',
            body: bodyText,
            smId: widget.smId,
          ).catchError((_) => false);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isNotEmpty ? msg : 'Disposisi berhasil dikirim.'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isNotEmpty ? msg : 'Gagal menyimpan disposisi.'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final msg = e.toString().replaceAll('Exception: ', '').trim();
      final displayMsg = msg.isEmpty || msg.length > 120
          ? 'Gagal menyimpan disposisi.'
          : (msg.toLowerCase().startsWith('gagal') ? msg : 'Gagal menyimpan disposisi: $msg');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(displayMsg),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final bottomInset = mediaQuery.viewInsets.bottom;
    final sheetHeight = screenHeight * 0.7;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: sheetHeight,
        width: double.infinity,
        constraints: BoxConstraints(
          maxWidth: mediaQuery.size.width,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSizes.lg, AppSizes.sm, 0, AppSizes.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Text(
                        'DISPOSISIKAN SURAT',
                        style: AppTextStyles.bodyLarge.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                    style: IconButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                    ),
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _contentScrollController,
                padding: const EdgeInsets.fromLTRB(AppSizes.lg, 0, AppSizes.lg, AppSizes.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Kepada
                    Text(
                      'Kepada',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    _loadingPenerima
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : _errorPenerima != null
                            ? Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  _errorPenerima!,
                                  style: const TextStyle(color: AppColors.error),
                                ),
                              )
                            : InkWell(
                                onTap: _openPenerimaPicker,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppColors.inputBorder),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _selectedPenerima?.displayLabel ??
                                              'Pilih Penerima Disposisi',
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 2,
                                          style: TextStyle(
                                            color: _selectedPenerima != null
                                                ? AppColors.textPrimary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down),
                                    ],
                                  ),
                                ),
                              ),
                    const SizedBox(height: AppSizes.lg),

                    // Isi Disposisi
                    Text(
                      'Isi Disposisi',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    _loadingInstruksi
                        ? const SizedBox(
                            height: 48,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : _errorInstruksi != null
                            ? Text(
                                _errorInstruksi!,
                                style: const TextStyle(color: AppColors.error),
                              )
                            : InkWell(
                                onTap: _openInstruksiPicker,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppColors.inputBorder),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _selectedInstruksiList.isEmpty
                                              ? 'Pilih'
                                              : _selectedInstruksiList
                                                  .map((e) => e.instruksi)
                                                  .join(', '),
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 2,
                                          style: TextStyle(
                                            color: _selectedInstruksiList.isNotEmpty
                                                ? Colors.black
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down),
                                    ],
                                  ),
                                ),
                              ),
                    const SizedBox(height: AppSizes.lg),

                    // Tanggal Penyelesaian
                    Text(
                      'Tanggal Penyelesaian',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    InkWell(
                      onTap: _pickTanggal,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.inputBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _tanggalPenyelesaian != null
                                    ? '${_tanggalPenyelesaian!.day.toString().padLeft(2, '0')}/${_tanggalPenyelesaian!.month.toString().padLeft(2, '0')}/${_tanggalPenyelesaian!.year}'
                                    : 'Pilih tanggal',
                                style: TextStyle(
                                  color: _tanggalPenyelesaian != null
                                      ? AppColors.textPrimary
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const Icon(Icons.calendar_today_outlined),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSizes.lg),

                    // Catatan Disposisi
                    Text(
                      'Catatan Disposisi',
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    TextField(
                      controller: _catatanController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Catatan (opsional)',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _submitting
                                ? null
                                : () => Navigator.of(context).pop(false),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: const BorderSide(color: AppColors.textSecondary),
                            ),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _submitting ? null : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.gradientBlue,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: _submitting
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Disposisikan'),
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
      ),
    );
  }
}
