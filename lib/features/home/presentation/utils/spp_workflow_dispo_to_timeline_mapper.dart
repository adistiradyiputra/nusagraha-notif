import 'dart:convert';
import '../../domain/entities/spp_detail_item.dart';
import '../models/approval_history_models.dart';

class SppWorkflowDispoToTimelineMapper {
  /// Convert SPP workflow + dispo to ApprovalAuthority for timeline
  /// This combines workflow steps with dispo data to show complete timeline
  static List<ApprovalAuthority> toApprovalAuthorities(
    String workflowJson,
    List<SppDisposition> dispo, {
    List<SppDisposition>? dispoVoucher,
  }) {
    try {
      if (workflowJson.isEmpty) {
        return [];
      }

      final workflowList = json.decode(workflowJson) as List<dynamic>;
      
      // Create a map of dispo by urutan for quick lookup
      // Note: Multiple dispo might have same urutan, so we use a list
      // Always determine correct urutan from workflow based on authorization match
      // This ensures urutan always matches the workflow step, not the dispo urutan which might be wrong
      final dispoMap = <int, List<SppDisposition>>{};
      for (var d in dispo) {
        int? urutan;
        
        // Always find urutan from workflow based on authorization match
        // Normalize authorization_sign: "ttd" = "tandatangan", "paraf" = "paraf"
        String normalizeAuthSign(String sign) {
          final normalized = sign.toLowerCase().trim();
          if (normalized == 'ttd' || normalized == 'tandatangan') {
            return 'tandatangan';
          }
          return normalized;
        }
        
        final dKeyTo = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
        final dKeyNama = d.nama != null && d.nama!.trim().isNotEmpty
            ? '${d.nama!.trim()}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}'
            : null;
        for (var wfStep in workflowList) {
          final wfStepMap = wfStep as Map<String, dynamic>;
          final wfTo = wfStepMap['to']?.toString() ?? '';
          final wfNama = wfStepMap['nama']?.toString() ?? '';
          final wfAuth = wfStepMap['authorization']?.toString() ?? '';
          final wfAuthSign = wfStepMap['authorization_sign']?.toString() ?? '';
          final wfKeyTo = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
          final wfKeyNama = wfNama.isNotEmpty ? '${wfNama}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}' : null;
          final match = wfKeyTo == dKeyTo || wfKeyTo == dKeyNama
              || (wfKeyNama != null && (wfKeyNama == dKeyTo || wfKeyNama == dKeyNama));
          if (match) {
            final wfUrutan = wfStepMap['urutan'];
            urutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
            if (urutan != null) {
              break;
            }
          }
        }
        
        // If still null, use the one from dispo as fallback
        if (urutan == null && d.urutan != null) {
          urutan = d.urutan;
        }
        
        if (urutan != null) {
          dispoMap.putIfAbsent(urutan, () => []).add(d);
        }
      }
      
      // Helper function to normalize authorization_sign
      String normalizeAuthSign(String sign) {
        final normalized = sign.toLowerCase().trim();
        if (normalized == 'ttd' || normalized == 'tandatangan') {
          return 'tandatangan';
        }
        return normalized;
      }
      // Agar dispoVoucher (authorization "verifikasi") match workflow (voucher_authorization "Verifikator")
      String normalizeAuthRole(String auth) {
        final a = auth.toLowerCase().trim();
        if (a == 'verifikasi' || a == 'verifikator') return 'verifikator';
        return a;
      }
      
      // Create a map by combination of 'to', 'authorization', and 'authorization_sign' for matching
      // Also add key from d.nama agar step workflow yang pakai nama bisa ketemu dispo yang pakai to/id
      final dispoByKeyMap = <String, SppDisposition>{};
      for (var d in dispo) {
        final keyTo = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
        if (!dispoByKeyMap.containsKey(keyTo)) {
          dispoByKeyMap[keyTo] = d;
        }
        if (d.nama != null && d.nama!.trim().isNotEmpty) {
          final keyNama = '${d.nama!.trim()}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
          if (!dispoByKeyMap.containsKey(keyNama)) {
            dispoByKeyMap[keyNama] = d;
          }
        }
      }
      
      // Also create a map by 'to' field as fallback
      final dispoByToMap = <String, SppDisposition>{};
      for (var d in dispo) {
        if (d.to.isNotEmpty && !dispoByToMap.containsKey(d.to)) {
          dispoByToMap[d.to] = d;
        }
      }
      
      // Create maps for dispoVoucher (for voucher workflow steps)
      final dispoVoucherList = dispoVoucher ?? [];
      final dispoVoucherByKeyMap = <String, SppDisposition>{};
      final dispoVoucherByToMap = <String, SppDisposition>{};
      for (var d in dispoVoucherList) {
        final authNorm = normalizeAuthRole(d.authorization);
        final keyTo = '${d.to}_${authNorm}_${normalizeAuthSign(d.authorizationSign)}';
        if (!dispoVoucherByKeyMap.containsKey(keyTo)) {
          dispoVoucherByKeyMap[keyTo] = d;
        }
        if (d.nama != null && d.nama!.trim().isNotEmpty) {
          final keyNama = '${d.nama!.trim()}_${authNorm}_${normalizeAuthSign(d.authorizationSign)}';
          if (!dispoVoucherByKeyMap.containsKey(keyNama)) {
            dispoVoucherByKeyMap[keyNama] = d;
          }
        }
        if (d.to.isNotEmpty && !dispoVoucherByToMap.containsKey(d.to)) {
          dispoVoucherByToMap[d.to] = d;
        }
      }
      
      // Process each workflow step
      return workflowList.map((step) {
        final stepMap = step as Map<String, dynamic>;
        final urutan = stepMap['urutan'];
        final stepUrutan = urutan is int ? urutan : (urutan is String ? int.tryParse(urutan) : null);
        final stepTo = stepMap['to']?.toString() ?? '';
        final stepNama = stepMap['nama']?.toString() ?? '';
        
        // Get step authorization and sign for matching
        final stepAuth = stepMap['authorization']?.toString() ?? '';
        final stepAuthSign = stepMap['authorization_sign']?.toString() ?? '';
        final voucherAuth = stepMap['voucher_authorization']?.toString() ?? '';
        final voucherAuthSign = stepMap['voucher_authorization_sign']?.toString() ?? '';
        
        // Helper function to normalize authorization_sign (defined at class level, but we'll use inline for now)
        String normalizeAuthSign(String sign) {
          final normalized = sign.toLowerCase().trim();
          if (normalized == 'ttd' || normalized == 'tandatangan') {
            return 'tandatangan';
          }
          return normalized;
        }
        
        // Determine if this step uses voucher authorization
        // A step uses voucher authorization if:
        // 1. authorization_sign is "-", empty, or "null" AND voucher_authorization is not empty/null/-
        // 2. OR authorization is "-", empty, or "null" AND voucher_authorization is not empty/null/-
        final usesVoucherAuth = (
            (stepAuthSign == '-' || stepAuthSign.isEmpty || stepAuthSign == 'null') ||
            (stepAuth == '-' || stepAuth.isEmpty || stepAuth == 'null')
          ) &&
          (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-');
        
        // Find matching dispo by urutan first, then by combination of to+authorization+sign, then by 'to'
        // For voucher workflow steps, also check dispoVoucher
        SppDisposition? matchingDispo;
        
        // First, try to find in regular dispo
        if (stepUrutan != null && dispoMap.containsKey(stepUrutan)) {
          // If multiple dispo with same urutan, try to find the best match
          final dispoList = dispoMap[stepUrutan]!;
          
          // Try to find exact match by authorization and authorization_sign first
          SppDisposition? exactMatch;
          if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
            final normalizedStepAuthSign = normalizeAuthSign(stepAuthSign);
            for (var d in dispoList) {
              final dAuth = d.authorization.toLowerCase();
              final dAuthSign = normalizeAuthSign(d.authorizationSign);
              if (dAuth == stepAuth.toLowerCase() && dAuthSign == normalizedStepAuthSign) {
                exactMatch = d;
                break;
              }
            }
          }
          
          if (exactMatch != null) {
            matchingDispo = exactMatch;
          } else {
            // If no exact match by authorization + authorization_sign, 
            // also check if 'to' or nama matches (workflow bisa pakai nama, dispo bisa pakai id di 'to')
            final matchingByTo = dispoList.where((d) {
              if (d.to == stepTo) return true;
              if (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim())) return true;
              if (stepTo.isNotEmpty && d.nama?.trim() == stepTo.trim()) return true;
              return false;
            }).toList();
            if (matchingByTo.isNotEmpty) {
              // Prefer completed (status '2') dispo, then sort by time
              final completedDispos = matchingByTo.where((d) => d.status == '2').toList();
              if (completedDispos.isNotEmpty) {
                completedDispos.sort((a, b) {
                  final aTime = a.updatedAt ?? a.createdAt;
                  final bTime = b.updatedAt ?? b.createdAt;
                  return bTime.compareTo(aTime); // Descending order (newest first)
                });
                matchingDispo = completedDispos.first;
              } else {
                // If no completed, get the LATEST one (most recent created_at or updated_at)
                matchingByTo.sort((a, b) {
                  final aTime = a.updatedAt ?? a.createdAt;
                  final bTime = b.updatedAt ?? b.createdAt;
                  return bTime.compareTo(aTime); // Descending order (newest first)
                });
                matchingDispo = matchingByTo.first;
              }
            }
            // If still no match, don't use any dispo from this urutan
            // This ensures each step only uses dispo that matches its authorization
          }
        } else {
          // Try to match by combination of to + authorization + authorization_sign
          // Use lowercase for case-insensitive matching and normalize "ttd" to "tandatangan"
          if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
            final matchKey = '${stepTo}_${stepAuth.toLowerCase()}_${normalizeAuthSign(stepAuthSign)}';
            if (dispoByKeyMap.containsKey(matchKey)) {
              matchingDispo = dispoByKeyMap[matchKey];
            }
            // Fallback: match by nama (workflow nama/to vs dispo.nama atau dispo.to) — agar waktu terima & approved tampil di mobile bila web beda format
            if (matchingDispo == null && (stepNama.isNotEmpty || stepTo.isNotEmpty)) {
              final stepAuthLower = stepAuth.toLowerCase();
              final stepAuthSignNorm = normalizeAuthSign(stepAuthSign);
              SppDisposition? byNameMatch;
              for (var d in dispo) {
                final nameOrToMatch = (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim()))
                    || (stepTo.isNotEmpty && (d.to.trim() == stepTo.trim() || d.nama?.trim() == stepTo.trim()));
                if (!nameOrToMatch) continue;
                final dAuth = d.authorization.toLowerCase();
                final dSign = normalizeAuthSign(d.authorizationSign);
                if (dAuth != stepAuthLower || dSign != stepAuthSignNorm) continue;
                if (byNameMatch == null || (d.status == '2' && byNameMatch.status != '2')) byNameMatch = d;
                else if (d.status == '2' && byNameMatch.status == '2') {
                  final dTime = d.updatedAt ?? d.createdAt;
                  final bTime = byNameMatch.updatedAt ?? byNameMatch.createdAt;
                  if (dTime.isAfter(bTime)) byNameMatch = d;
                }
              }
              if (byNameMatch != null) matchingDispo = byNameMatch;
            }
          }
          
          // Don't use fallback by 'to' only - this causes bugs where different steps
          // with same 'to' but different authorization use the same dispo
          // Each step must have exact match by authorization + authorization_sign + to
        }
        
        // If not found in regular dispo, try dispoVoucher
        // This is especially important for workflow steps that use voucher_authorization
        if (matchingDispo == null && dispoVoucherList.isNotEmpty) {
          // If this step uses voucher authorization, try to match by voucher authorization
          if (usesVoucherAuth) {
            if (voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-') {
              final voucherMatchKey = '${stepTo}_${normalizeAuthRole(voucherAuth)}_${normalizeAuthSign(voucherAuthSign)}';
              if (dispoVoucherByKeyMap.containsKey(voucherMatchKey)) {
                matchingDispo = dispoVoucherByKeyMap[voucherMatchKey];
              }
              // Fallback: cari di dispoVoucher by nama/to + voucher auth (Indra dari dispoVoucher)
              if (matchingDispo == null && (stepNama.isNotEmpty || stepTo.isNotEmpty)) {
                final voucherAuthNorm = normalizeAuthRole(voucherAuth);
                final voucherSignNorm = normalizeAuthSign(voucherAuthSign);
                SppDisposition? byVoucherNameMatch;
                for (var d in dispoVoucherList) {
                  final nameOrToMatch = (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim()))
                      || (stepTo.isNotEmpty && (d.to.trim() == stepTo.trim() || d.nama?.trim() == stepTo.trim()));
                  if (!nameOrToMatch) continue;
                  if (normalizeAuthRole(d.authorization) != voucherAuthNorm || normalizeAuthSign(d.authorizationSign) != voucherSignNorm) continue;
                  if (byVoucherNameMatch == null || (d.status == '2' && byVoucherNameMatch.status != '2')) byVoucherNameMatch = d;
                  else if (d.status == '2' && byVoucherNameMatch.status == '2') {
                    final dTime = d.updatedAt ?? d.createdAt;
                    final mTime = byVoucherNameMatch.updatedAt ?? byVoucherNameMatch.createdAt;
                    if (dTime.isAfter(mTime)) byVoucherNameMatch = d;
                  }
                }
                if (byVoucherNameMatch != null) matchingDispo = byVoucherNameMatch;
              }
            }
            
            // Also try to match by 'to' only if voucher auth is "-" or empty
            if (matchingDispo == null && (voucherAuth == '-' || voucherAuth.isEmpty || voucherAuth == 'null')) {
              // For cases like Rio Rianto where authorization is "-", try to find by 'to' and status
              final stepDispos = dispoVoucherList.where((d) => d.to == stepTo).toList();
              if (stepDispos.isNotEmpty) {
                // Prefer completed (status '2') if available
                final completed = stepDispos.where((d) => d.status == '2').toList();
                if (completed.isNotEmpty) {
                  completed.sort((a, b) {
                    final aTime = a.updatedAt ?? a.createdAt;
                    final bTime = b.updatedAt ?? b.createdAt;
                    return bTime.compareTo(aTime);
                  });
                  matchingDispo = completed.first;
                } else {
                  // Use the most recent one
                  stepDispos.sort((a, b) {
                    final aTime = a.updatedAt ?? a.createdAt;
                    final bTime = b.updatedAt ?? b.createdAt;
                    return bTime.compareTo(aTime);
                  });
                  matchingDispo = stepDispos.first;
                }
              }
            }
          }
          
          // Also try to match by regular authorization in dispoVoucher (for cases where dispoVoucher has the data)
          if (matchingDispo == null && stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
            final matchKey = '${stepTo}_${stepAuth.toLowerCase()}_${normalizeAuthSign(stepAuthSign)}';
            // Check if any dispoVoucher matches
            for (var d in dispoVoucherList) {
              final dKey = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
              if (dKey == matchKey) {
                matchingDispo = d;
                break;
              }
            }
            // Fallback: match dispoVoucher by nama (sama seperti di regular dispo)
            if (matchingDispo == null && (stepNama.isNotEmpty || stepTo.isNotEmpty)) {
              final stepAuthLower = stepAuth.toLowerCase();
              final stepAuthSignNorm = normalizeAuthSign(stepAuthSign);
              SppDisposition? byNameMatch;
              for (var d in dispoVoucherList) {
                final nameOrToMatch = (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim()))
                    || (stepTo.isNotEmpty && (d.to.trim() == stepTo.trim() || d.nama?.trim() == stepTo.trim()));
                if (!nameOrToMatch) continue;
                final dAuth = d.authorization.toLowerCase();
                final dSign = normalizeAuthSign(d.authorizationSign);
                if (dAuth != stepAuthLower || dSign != stepAuthSignNorm) continue;
                if (byNameMatch == null || (d.status == '2' && byNameMatch.status != '2')) byNameMatch = d;
                else if (d.status == '2' && byNameMatch.status == '2') {
                  final dTime = d.updatedAt ?? d.createdAt;
                  final bTime = byNameMatch.updatedAt ?? byNameMatch.createdAt;
                  if (dTime.isAfter(bTime)) byNameMatch = d;
                }
              }
              if (byNameMatch != null) matchingDispo = byNameMatch;
            }
          }
          
          // Don't use fallback by 'to' only in dispoVoucher - same reason as above
          // Each step must have exact match by authorization + authorization_sign + to
        }
        
        // Get role from workflow (already declared above, reuse)
        final authorization = stepAuth;
        final authorizationSign = stepAuthSign;
        
        // Determine role
        // If authorization_sign is "-" or null, prefer voucher_authorization
        String role;
        String signType;
        
        if (authorizationSign == '-' || authorizationSign.isEmpty || authorizationSign == 'null') {
          // Use voucher authorization if authorization_sign is "-" or empty
          role = voucherAuth.isNotEmpty && voucherAuth != 'null' && voucherAuth != '-'
              ? voucherAuth
              : authorization.isNotEmpty && authorization != '-' && authorization != 'null'
                  ? authorization
                  : '';
          signType = voucherAuthSign.isNotEmpty && voucherAuthSign != 'null' && voucherAuthSign != '-'
              ? voucherAuthSign
              : '';
        } else {
          // Use regular authorization
          role = authorization.isNotEmpty && authorization != 'null'
              ? authorization
              : voucherAuth.isNotEmpty && voucherAuth != 'null'
                  ? voucherAuth
                  : '';
          signType = authorizationSign;
        }
        
        // Add sign type if available
        if (signType.isNotEmpty && signType != 'null' && signType != '-') {
          role = '$role (${signType.toLowerCase()})';
        }
        
        // Get name from workflow
        final name = stepMap['nama']?.toString() ?? '';
        
        // Determine status from dispo if available
        bool isCompleted = false;
        bool isRejected = false;
        DateTime? receivedTime;
        DateTime? actionTime;
        
        // Find current pending dispo (status = '1')
        // Get the LATEST pending dispo (most recent updated_at)
        // Include both dispo and dispoVoucher
        final allDisposForPending = <SppDisposition>[...dispo];
        if (dispoVoucherList.isNotEmpty) {
          allDisposForPending.addAll(dispoVoucherList);
        }
        final pendingDispos = allDisposForPending.where((d) => d.status == '1').toList();
        SppDisposition? pendingDispo;
        int? pendingUrutan;
        
        if (pendingDispos.isNotEmpty) {
          // Sort by updated_at (most recent first), then by created_at
          pendingDispos.sort((a, b) {
            final aTime = a.updatedAt ?? a.createdAt;
            final bTime = b.updatedAt ?? b.createdAt;
            return bTime.compareTo(aTime); // Descending order (newest first)
          });
          
          // Try to find the correct pending urutan by matching with workflow
          // Find the highest urutan that has a pending dispo (status 1)
          // This ensures we get the actual pending step, not an old one
          int? highestPendingUrutan;
          SppDisposition? highestPendingDispo;
          
          for (var d in pendingDispos) {
            final pendingKey = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
            for (var wfStep in workflowList) {
              final wfStepMap = wfStep as Map<String, dynamic>;
              final wfTo = wfStepMap['to']?.toString() ?? '';
              final wfAuth = wfStepMap['authorization']?.toString() ?? '';
              final wfAuthSign = wfStepMap['authorization_sign']?.toString() ?? '';
              final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
              
              if (wfKey == pendingKey) {
                final wfUrutan = wfStepMap['urutan'];
                final matchedUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
                if (matchedUrutan != null) {
                  // Found a match, check if this is the highest urutan
                  if (highestPendingUrutan == null || matchedUrutan > highestPendingUrutan) {
                    highestPendingUrutan = matchedUrutan;
                    highestPendingDispo = d;
                  }
                }
              }
            }
          }
          
          // Use the highest pending urutan found
          if (highestPendingDispo != null && highestPendingUrutan != null) {
            pendingDispo = highestPendingDispo;
            pendingUrutan = highestPendingUrutan;
          } else if (pendingDispos.isNotEmpty) {
            // If no match found, use the most recent one as fallback
            pendingDispo = pendingDispos.first;
            // Try to get urutan from dispo or find from workflow
            if (pendingDispo.urutan != null) {
              pendingUrutan = pendingDispo.urutan;
            }
          }
        }
        
        if (matchingDispo != null) {
          // First, check matching dispo status directly - this is the most reliable
          // If matching dispo has status '2', it's completed regardless of urutan
          if (matchingDispo.status == '2') {
            isCompleted = true;
            isRejected = false;
            receivedTime = matchingDispo.createdAt;
            // Only set actionTime if updatedAt is different from createdAt (meaning action was taken)
            // If updatedAt is null or same as createdAt, it means no action yet
            if (matchingDispo.updatedAt != null && 
                matchingDispo.updatedAt != matchingDispo.createdAt) {
              actionTime = matchingDispo.updatedAt;
            } else {
              actionTime = matchingDispo.createdAt; // Use createdAt as fallback
            }
          } else if (matchingDispo.status == '0') {
            isCompleted = false;
            isRejected = true;
            receivedTime = matchingDispo.createdAt;
            actionTime = matchingDispo.updatedAt;
          } else {
            // Status is '1' (pending) or other
            isCompleted = false;
            isRejected = false;
            receivedTime = matchingDispo.createdAt;
            actionTime = null; // No action time for pending
          }
          
          // If stepUrutan is available, also check urutan-based logic as additional validation
          // But prioritize the matching dispo status above
          if (stepUrutan != null && pendingUrutan != null) {
            // If matching dispo says completed but urutan suggests otherwise, trust the dispo
            // But if matching dispo says pending and urutan suggests completed, check for other completed dispo
            if (!isCompleted && stepUrutan < pendingUrutan) {
              // Step urutan is before pending step, might be completed
              // Try to find a completed dispo for this step
              String normalizeAuthSign(String sign) {
                final normalized = sign.toLowerCase().trim();
                if (normalized == 'ttd' || normalized == 'tandatangan') {
                  return 'tandatangan';
                }
                return normalized;
              }
              
              final completedDispos = dispo.where((d) {
                // Always find urutan from workflow based on authorization match
                int? dUrutan;
                final dKey = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
                for (var wfStep in workflowList) {
                  final wfStepMap = wfStep as Map<String, dynamic>;
                  final wfTo = wfStepMap['to']?.toString() ?? '';
                  final wfAuth = wfStepMap['authorization']?.toString() ?? '';
                  final wfAuthSign = wfStepMap['authorization_sign']?.toString() ?? '';
                  final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
                  if (wfKey == dKey) {
                    final wfUrutan = wfStepMap['urutan'];
                    dUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
                    break;
                  }
                }
                
                // If still null, use the one from dispo as fallback
                if (dUrutan == null && d.urutan != null) {
                  dUrutan = d.urutan;
                }
                
                // Only return true if urutan matches AND status is '2' (completed)
                return dUrutan == stepUrutan && d.status == '2';
              }).toList();
              
              if (completedDispos.isNotEmpty) {
                // Found a completed dispo for this urutan, use it
                completedDispos.sort((a, b) {
                  final aTime = a.updatedAt ?? a.createdAt;
                  final bTime = b.updatedAt ?? b.createdAt;
                  return bTime.compareTo(aTime); // Descending order (newest first)
                });
                
                final completedDispo = completedDispos.first;
                isCompleted = true;
                isRejected = false;
                receivedTime = completedDispo.createdAt;
                if (completedDispo.updatedAt != null && 
                    completedDispo.updatedAt != completedDispo.createdAt) {
                  actionTime = completedDispo.updatedAt;
                } else {
                  actionTime = completedDispo.createdAt;
                }
              }
            } else if (stepUrutan == pendingUrutan && matchingDispo.status == '1') {
              // Step urutan is same as pending step → pending (status 1)
              isCompleted = false;
              isRejected = false;
              receivedTime = matchingDispo.createdAt;
              actionTime = null; // No action time for pending
            }
          }
        } else {
          // If no matching dispo, determine status based on urutan and pending urutan
          if (stepUrutan != null && pendingUrutan != null) {
            if (stepUrutan < pendingUrutan) {
              // Step urutan is before pending step → completed (status 2)
              isCompleted = true;
              isRejected = false;
              // Try to find dispo with status = '2' for this urutan (get the latest one)
              // Always use urutan from workflow, not from dispo
              String normalizeAuthSign(String sign) {
                final normalized = sign.toLowerCase().trim();
                if (normalized == 'ttd' || normalized == 'tandatangan') {
                  return 'tandatangan';
                }
                return normalized;
              }
              
              // Search in both dispo and dispoVoucher (always include both)
              final allDispos = <SppDisposition>[...dispo];
              if (dispoVoucherList.isNotEmpty) {
                allDispos.addAll(dispoVoucherList);
              }
              
              final completedDispos = allDispos.where((d) {
                // Always verify authorization matches - don't use dispo with different authorization
                if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
                  final dAuth = d.authorization.toLowerCase();
                  final dAuthSign = normalizeAuthSign(d.authorizationSign);
                  final stepAuthLower = stepAuth.toLowerCase();
                  final stepAuthSignNormalized = normalizeAuthSign(stepAuthSign);
                  
                  // Authorization must match exactly
                  if (dAuth != stepAuthLower || dAuthSign != stepAuthSignNormalized) {
                    return false;
                  }
                  
                  // Also verify 'to' matches
                  if (d.to != stepTo) {
                    return false;
                  }
                  
                  // Check if urutan from dispo matches (if available)
                  if (d.urutan != null && d.urutan == stepUrutan && d.status == '2') {
                    return true;
                  }
                }
                
                // Also try to find urutan from workflow based on authorization match
                int? dUrutan;
                final dKey = '${d.to}_${d.authorization.toLowerCase()}_${normalizeAuthSign(d.authorizationSign)}';
                for (var wfStep in workflowList) {
                  final wfStepMap = wfStep as Map<String, dynamic>;
                  final wfTo = wfStepMap['to']?.toString() ?? '';
                  // Check both regular authorization and voucher authorization
                  final wfAuth = wfStepMap['authorization']?.toString() ?? '';
                  final wfAuthSign = wfStepMap['authorization_sign']?.toString() ?? '';
                  final wfVoucherAuth = wfStepMap['voucher_authorization']?.toString() ?? '';
                  final wfVoucherAuthSign = wfStepMap['voucher_authorization_sign']?.toString() ?? '';
                  
                  // Try matching with regular authorization first
                  final wfKey = '${wfTo}_${wfAuth.toLowerCase()}_${normalizeAuthSign(wfAuthSign)}';
                  if (wfKey == dKey) {
                    final wfUrutan = wfStepMap['urutan'];
                    dUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
                    break;
                  }
                  
                  // Try matching with voucher authorization
                  final wfVoucherKey = '${wfTo}_${wfVoucherAuth.toLowerCase()}_${normalizeAuthSign(wfVoucherAuthSign)}';
                  if (wfVoucherKey == dKey) {
                    final wfUrutan = wfStepMap['urutan'];
                    dUrutan = wfUrutan is int ? wfUrutan : (wfUrutan is String ? int.tryParse(wfUrutan) : null);
                    break;
                  }
                }
                
                // If still null, use the one from dispo as fallback (but only if authorization already matches)
                if (dUrutan == null && d.urutan != null) {
                  // Only use dispo urutan if authorization matches (already verified above)
                  dUrutan = d.urutan;
                }
                
                // Only return true if urutan matches AND status is '2' (completed)
                // AND authorization already matches (verified at the beginning of this where clause)
                if (dUrutan == stepUrutan && d.status == '2') {
                  // Authorization match already verified at the beginning, so return true
                  return true;
                }
                return false;
              }).toList();
              
              // Sort by updated_at (most recent first), then by created_at
              completedDispos.sort((a, b) {
                final aTime = a.updatedAt ?? a.createdAt;
                final bTime = b.updatedAt ?? b.createdAt;
                return bTime.compareTo(aTime); // Descending order (newest first)
              });
              
              final completedDispo = completedDispos.isNotEmpty ? completedDispos.first : null;
              if (completedDispo != null) {
                receivedTime = completedDispo.createdAt;
                if (completedDispo.updatedAt != null && 
                    completedDispo.updatedAt != completedDispo.createdAt) {
                  actionTime = completedDispo.updatedAt;
                } else {
                  actionTime = completedDispo.createdAt;
                }
              }
            } else if (stepUrutan == pendingUrutan) {
              // Step urutan is same as pending step → pending (status 1)
              isCompleted = false;
              isRejected = false;
              if (pendingDispo != null) {
                receivedTime = pendingDispo.createdAt;
                actionTime = null; // No action time for pending
              } else {
                // Try to find dispo for this step by exact match (authorization + authorization_sign + to)
                final allDispos = <SppDisposition>[...dispo];
                if (dispoVoucherList.isNotEmpty) {
                  allDispos.addAll(dispoVoucherList);
                }
                // Must match by authorization + authorization_sign + to, not just 'to'
                if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
                  final stepAuthLower = stepAuth.toLowerCase();
                  final stepAuthSignNormalized = normalizeAuthSign(stepAuthSign);
                  final stepDispos = allDispos.where((d) {
                    final dAuth = d.authorization.toLowerCase();
                    final dAuthSign = normalizeAuthSign(d.authorizationSign);
                    return d.to == stepTo && 
                           dAuth == stepAuthLower && 
                           dAuthSign == stepAuthSignNormalized;
                  }).toList();
                  if (stepDispos.isNotEmpty) {
                    stepDispos.sort((a, b) {
                      final aTime = a.updatedAt ?? a.createdAt;
                      final bTime = b.updatedAt ?? b.createdAt;
                      return bTime.compareTo(aTime);
                    });
                    receivedTime = stepDispos.first.createdAt;
                  }
                }
              }
            } else {
              // Step urutan is after pending step → not started yet (pending)
              isCompleted = false;
              isRejected = false;
              // Still try to find dispo to get time if available, but must match by authorization
              final allDispos = <SppDisposition>[...dispo];
              if (dispoVoucherList.isNotEmpty) {
                allDispos.addAll(dispoVoucherList);
              }
              // Must match by authorization + authorization_sign + to/nama
              if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
                final stepAuthLower = stepAuth.toLowerCase();
                final stepAuthSignNormalized = normalizeAuthSign(stepAuthSign);
                final toOrNamaMatch = (SppDisposition d) =>
                    d.to == stepTo || d.nama?.trim() == stepTo.trim() ||
                    (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim()));
                final stepDispos = allDispos.where((d) {
                  final dAuth = d.authorization.toLowerCase();
                  final dAuthSign = normalizeAuthSign(d.authorizationSign);
                  return toOrNamaMatch(d) &&
                         dAuth == stepAuthLower &&
                         dAuthSign == stepAuthSignNormalized;
                }).toList();
                if (stepDispos.isNotEmpty) {
                  stepDispos.sort((a, b) {
                    final aTime = a.updatedAt ?? a.createdAt;
                    final bTime = b.updatedAt ?? b.createdAt;
                    return bTime.compareTo(aTime);
                  });
                  receivedTime = stepDispos.first.createdAt;
                }
              }
            }
          } else {
            // No pending urutan or step urutan, try to find matching dispo by exact match
            // Search in both dispo and dispoVoucher
            final allDispos = <SppDisposition>[...dispo];
            if (dispoVoucherList.isNotEmpty) {
              allDispos.addAll(dispoVoucherList);
            }
            
            // Must match by authorization + authorization_sign + to/nama
            if (stepAuth.isNotEmpty && stepAuth != 'null' && stepAuth != '-') {
              final stepAuthLower = stepAuth.toLowerCase();
              final stepAuthSignNormalized = normalizeAuthSign(stepAuthSign);
              final toOrNamaMatch = (SppDisposition d) =>
                  d.to == stepTo || d.nama?.trim() == stepTo.trim() ||
                  (stepNama.isNotEmpty && (d.nama?.trim() == stepNama.trim() || d.to.trim() == stepNama.trim()));
              final stepDispos = allDispos.where((d) {
                final dAuth = d.authorization.toLowerCase();
                final dAuthSign = normalizeAuthSign(d.authorizationSign);
                return toOrNamaMatch(d) &&
                       dAuth == stepAuthLower &&
                       dAuthSign == stepAuthSignNormalized;
              }).toList();
              
              if (stepDispos.isNotEmpty) {
                // Sort by status (completed first), then by time
                stepDispos.sort((a, b) {
                  if (a.status == '2' && b.status != '2') return -1;
                  if (a.status != '2' && b.status == '2') return 1;
                  final aTime = a.updatedAt ?? a.createdAt;
                  final bTime = b.updatedAt ?? b.createdAt;
                  return bTime.compareTo(aTime);
                });
                
                final foundDispo = stepDispos.first;
                isCompleted = foundDispo.status == '2';
                isRejected = foundDispo.status == '0';
                receivedTime = foundDispo.createdAt;
                if (foundDispo.status == '2' && foundDispo.updatedAt != null && 
                    foundDispo.updatedAt != foundDispo.createdAt) {
                  actionTime = foundDispo.updatedAt;
                } else if (foundDispo.status == '2') {
                  actionTime = foundDispo.createdAt;
                } else {
                  actionTime = null;
                }
              } else {
                // No matching dispo found, default to pending
                isCompleted = false;
                isRejected = false;
                // Don't set receivedTime - it will be null, which is fine
              }
            } else {
              // No authorization info, default to pending
              isCompleted = false;
              isRejected = false;
              // Don't set receivedTime - it will be null, which is fine
            }
          }
        }
        
        return ApprovalAuthority(
          role: role,
          name: name,
          isCompleted: isCompleted,
          isRejected: isRejected,
          receivedTime: receivedTime,
          actionTime: actionTime,
        );
      }).toList();
    } catch (e) {
      print('Error combining workflow and dispo for timeline: $e');
      return [];
    }
  }
}

