import 'package:flutter/material.dart';
import '../widgets/procurement_menu_widget.dart';

class VoucherMenuScreen extends StatelessWidget {
  const VoucherMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProcurementMenuWidget(
      serviceName: 'Voucher',
      serviceKey: 'voucher',
    );
  }
}

