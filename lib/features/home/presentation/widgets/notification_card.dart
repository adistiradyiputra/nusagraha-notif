import 'package:flutter/material.dart';
import '../../../../core/constants/app_text_styles.dart';
class NotificationCard extends StatelessWidget {
  final Map<String, dynamic> notification;
  final VoidCallback onTap;

  const NotificationCard({
    super.key,
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isRead = notification['isRead'] as bool? ?? false;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isRead ? Colors.white : Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isRead ? Colors.grey.shade200 : Colors.blue.shade100,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 10),
                _buildTitle(),
                const SizedBox(height: 6),
                _buildMessage(),
                const SizedBox(height: 10),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            _buildModuleIcon(),
            const SizedBox(width: 8),
            Text(
              notification['moduleName'] ?? '',
              style: AppTextStyles.bodyMedium.copyWith(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
        Text(
          notification['subModuleName'] ?? '',
          style: AppTextStyles.bodyMedium.copyWith(
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildModuleIcon() {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: _getModuleColor(notification['moduleName'])
            .withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(6),
      child: Image.asset(
        _getModuleIconPath(notification['moduleName']),
        width: 16,
        height: 16,
        fit: BoxFit.contain,
      ),
    );
  }

  Widget _buildTitle() {
    return Text(
      notification['title'] ?? '',
      style: AppTextStyles.bodyLarge.copyWith(
        fontWeight: FontWeight.w600,
        color: Colors.black87,
        fontSize: 15,
        height: 1.3,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildMessage() {
    final message = notification['message'] ?? '';
    final baseStyle = AppTextStyles.bodyMedium.copyWith(
      color: Colors.grey.shade700,
      fontSize: 14,
      height: 1.5,
    );
    // Parsing untuk bold nama: "Dari: Budi Santoso" atau baris yang hanya nama (setelah "oleh pemeriksa")
    final spans = _parseMessageWithBoldName(message, baseStyle);
    if (spans == null) {
      return Text(
        message,
        style: baseStyle,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(children: spans),
      style: baseStyle,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// Parse message: bold nama setelah "Dari: " atau baris nama tunggal (dikembalikan).
  List<InlineSpan>? _parseMessageWithBoldName(String message, TextStyle baseStyle) {
    final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.bold, color: Colors.black87);
    final spans = <InlineSpan>[];
    // Pattern: "Dari: X" - bold X, format: "Dari: Nama" baris baru, lalu isi di bawahnya
    final dariMatch = RegExp(r'Dari:\s*([^\n:]+)').firstMatch(message);
    if (dariMatch != null) {
      final before = message.substring(0, dariMatch.start);
      final name = dariMatch.group(1)!.trim();
      final afterStart = dariMatch.end;
      final after = afterStart < message.length ? message.substring(afterStart).trim() : '';
      if (before.isNotEmpty) spans.add(TextSpan(text: before, style: baseStyle));
      spans.add(TextSpan(text: 'Dari: ', style: baseStyle));
      spans.add(TextSpan(text: name, style: boldStyle));
      spans.add(const TextSpan(text: '\n'));
      if (after.isNotEmpty) spans.add(TextSpan(text: after.startsWith(':') ? after.substring(1).trim() : after, style: baseStyle));
      return spans;
    }
    // Pattern: baris baru diikuti nama lalu ":" (dikembalikan oleh pemeriksa)
    final lines = message.split('\n');
    if (lines.length >= 2) {
      final firstLine = lines[0];
      final secondLine = lines[1].trim();
      if (secondLine.isNotEmpty && !secondLine.toLowerCase().startsWith('dari')) {
        final colonIdx = secondLine.indexOf(':');
        final name = colonIdx > 0 ? secondLine.substring(0, colonIdx).trim() : secondLine;
        final rest = colonIdx > 0 ? secondLine.substring(colonIdx) : '';
        spans.add(TextSpan(text: '$firstLine\n', style: baseStyle));
        spans.add(TextSpan(text: name, style: boldStyle));
        spans.add(TextSpan(text: rest, style: baseStyle));
        if (lines.length > 2) {
          spans.add(TextSpan(text: '\n${lines.sublist(2).join('\n')}', style: baseStyle));
        }
        return spans;
      }
    }
    return null;
  }

  Widget _buildFooter() {
    return Row(
      children: [
        Icon(
          Icons.access_time_rounded,
          size: 12,
          color: Colors.grey.shade500,
        ),
        const SizedBox(width: 4),
        Text(
          notification['time'] ?? '',
          style: AppTextStyles.bodySmall.copyWith(
            color: Colors.grey.shade500,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Color _getModuleColor(String moduleName) {
    switch (moduleName) {
      case 'NUSARISET':
        return Colors.blue;
      case 'NUSAHUMA':
        return Colors.green;
      case 'NUSAREKA':
        return Colors.orange;
      case 'NUSAPROC':
        return Colors.purple;
      case 'NUSAFINA':
        return Colors.red;
      default:
        return Colors.blue.shade600;
    }
  }

  String _getModuleIconPath(String moduleName) {
    switch (moduleName) {
      case 'NUSARISET':
        return 'assets/images/icon-nusariset.png';
      case 'NUSAHUMA':
        return 'assets/images/icon-nusahuma.png';
      case 'NUSAREKA':
        return 'assets/images/icon-nusareka.png';
      case 'NUSAPROC':
        return 'assets/images/icon-nusaproc.png';
      case 'NUSAFINA':
        return 'assets/images/icon-nusafina.png';
      default:
        return 'assets/images/icon-nusariset.png';
    }
  }
}
