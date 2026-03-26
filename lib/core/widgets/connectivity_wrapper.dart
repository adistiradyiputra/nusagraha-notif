import 'package:flutter/material.dart';

/// Membungkus [child]; tidak lagi menampilkan full-screen saat offline.
/// Tampilan offline (modal) diurus oleh [ConnectivityModalWrapper] di dalam app.
class ConnectivityWrapper extends StatefulWidget {
  final Widget child;

  const ConnectivityWrapper({super.key, required this.child});

  @override
  State<ConnectivityWrapper> createState() => _ConnectivityWrapperState();
}

class _ConnectivityWrapperState extends State<ConnectivityWrapper> {
  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
