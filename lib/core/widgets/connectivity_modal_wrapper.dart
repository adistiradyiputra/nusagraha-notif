import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import 'no_internet_modal.dart';

/// Dibuat di dalam [MaterialApp] (mis. lewat GoRouter builder).
/// Mendengarkan koneksi; saat offline menampilkan modal (bukan full-screen).
class ConnectivityModalWrapper extends StatefulWidget {
  final Widget child;

  const ConnectivityModalWrapper({super.key, required this.child});

  @override
  State<ConnectivityModalWrapper> createState() =>
      _ConnectivityModalWrapperState();
}

class _ConnectivityModalWrapperState extends State<ConnectivityModalWrapper> {
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isOnline = true;
  bool _initialized = false;
  bool _dialogShown = false;

  bool _hasConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<bool> _checkConnectivity() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (!mounted) return _isOnline;
      final online = _hasConnection(results);
      setState(() {
        _isOnline = online;
        _initialized = true;
      });
      return online;
    } catch (_) {
      if (mounted) setState(() => _initialized = true);
      return false;
    }
  }

  void _showDialogIfOffline() {
    if (!_initialized || _isOnline || _dialogShown || !mounted) return;
    _dialogShown = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => NoInternetModal(onRetry: _checkConnectivity),
    ).then((_) {
      if (mounted) setState(() => _dialogShown = false);
    });
  }

  void _popDialogIfOnline() {
    if (!_dialogShown || !_isOnline || !mounted) return;
    Navigator.of(context).pop();
    setState(() => _dialogShown = false);
  }

  @override
  void initState() {
    super.initState();
    // Langganan stream dulu agar tidak ketinggalan perubahan koneksi
    _subscription = Connectivity().onConnectivityChanged.listen((results) {
      if (!mounted) return;
      final online = _hasConnection(results);
      setState(() {
        _isOnline = online;
        _initialized = true;
      });
      if (online) {
        _popDialogIfOnline();
      } else {
        // Jeda singkat agar overlay/Navigator siap (terutama saat WiFi/data dimatikan)
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _showDialogIfOffline();
        });
      }
    });
    // Cek koneksi + tampilkan modal setelah frame pertama (Navigator/overlay sudah siap)
    // Supaya modal muncul saat buka app (splash/login) dalam keadaan offline
    void tryCheckAndShow() {
      if (!mounted) return;
      _checkConnectivity().then((_) {
        if (mounted) _showDialogIfOffline();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => tryCheckAndShow());
    // Fallback: coba lagi setelah 800ms (mis. setelah redirect splash → login)
    Future.delayed(const Duration(milliseconds: 800), tryCheckAndShow);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
