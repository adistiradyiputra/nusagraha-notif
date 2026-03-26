import 'package:flutter/material.dart';
import '../widgets/procurement_menu_widget.dart';

class SPPMenuScreen extends StatelessWidget {
  const SPPMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProcurementMenuWidget(
      serviceName: 'SPP',
      serviceKey: 'spp',
    );
  }
}

