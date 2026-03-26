import 'dart:convert';

import '../../domain/entities/hps_detail_item.dart';
import '../../domain/entities/hps_submit_disposition_request.dart';

class HpsSubmitDispositionBuilder {
  static HpsSubmitDispositionRequest build({
    required HpsDetailItem detail,
    required bool isApproved,
    required String? remarks,
  }) {
    // Pick latest pending dispo (status == '1')
    final pending = detail.dispo.where((d) => d.status == '1').toList();
    if (pending.isEmpty) {
      throw Exception('Tidak ada dispo HPS yang pending');
    }

    DateTime effectiveTime(HpsDisposition d) {
      final u = d.updatedAt;
      if (u != null && u.isAfter(d.createdAt)) return u;
      return d.createdAt;
    }

    pending.sort((a, b) => effectiveTime(b).compareTo(effectiveTime(a)));
    final currentDispo = pending.first;

    String normalizeAuthSign(String sign) {
      final s = sign.toLowerCase().trim();
      if (s == 'ttd' || s == 'tandatangan') return 'tandatangan';
      if (s == 'paraf') return 'paraf';
      return s;
    }

    // Derive current urutan from workflow by matching key:
    // to + hps_authorization + hps_authorization_sign  <-> dispo.to + dispo.authorization + dispo.authorizationSign
    if (detail.document.workflow.trim().isEmpty) {
      throw Exception('Workflow HPS tidak ditemukan');
    }

    int? currentUrutan;
    final wfList = json.decode(detail.document.workflow) as List<dynamic>;
    final currentKey =
        '${currentDispo.to}_${currentDispo.authorization.toLowerCase().trim()}_${normalizeAuthSign(currentDispo.authorizationSign)}';

    for (final wfStep in wfList) {
      final wf = wfStep as Map<String, dynamic>;
      final wfTo = (wf['to']?.toString() ?? '').trim();
      final wfAuth = (wf['hps_authorization']?.toString() ?? '').trim();
      final wfAuthSign = (wf['hps_authorization_sign']?.toString() ?? '').trim();
      final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';

      if (wfKey == currentKey) {
        final u = wf['urutan'];
        currentUrutan = u is int ? u : int.tryParse(u?.toString() ?? '');
        break;
      }
    }

    currentUrutan ??= currentDispo.urutan;
    if (currentUrutan == null) {
      throw Exception('Tidak dapat menentukan urutan dari dispo/workflow HPS');
    }

    final infoForReject = (remarks != null && remarks.trim().isNotEmpty) ? remarks.trim() : '-';

    if (!isApproved) {
      return HpsSubmitDispositionRequest(
        documentType: 'hps',
        documentId: currentDispo.documentId.toString(),
        id: currentDispo.id,
        urutan: currentUrutan.toString(),
        status: '0',
        info: infoForReject,
        to: detail.document.maker,
        authorization: 'Menerima kembali',
        authorizationSign: '',
      );
    }

    final nextUrutan = currentUrutan + 1;
    Map<String, dynamic>? nextStep;
    for (final step in wfList) {
      final wf = step as Map<String, dynamic>;
      final u = wf['urutan'];
      final uInt = u is int ? u : int.tryParse(u?.toString() ?? '');
      if (uInt == nextUrutan) {
        nextStep = wf;
        break;
      }
    }

    if (nextStep == null) {
      throw Exception('Tidak ada step berikutnya di workflow HPS (urutan: $nextUrutan)');
    }

    final to = nextStep['to']?.toString() ?? '';
    if (to.isEmpty || to == 'null') {
      throw Exception('Step berikutnya (urutan: $nextUrutan) tidak memiliki field "to" yang valid');
    }

    final auth = nextStep['hps_authorization']?.toString() ?? '';
    final sign = nextStep['hps_authorization_sign']?.toString() ?? '';

    return HpsSubmitDispositionRequest(
      documentType: 'hps',
      documentId: currentDispo.documentId.toString(),
      id: currentDispo.id,
      urutan: nextUrutan.toString(),
      status: '2',
      info: (remarks != null && remarks.trim().isNotEmpty) ? remarks.trim() : null,
      to: to,
      authorization: auth,
      authorizationSign: sign,
    );
  }
}


