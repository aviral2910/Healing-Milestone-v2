import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/network/api_client.dart';
import 'create_vehicle_tag_screen.dart';
import '../widgets/ice_contact_editor.dart';
import '../widgets/safe_caller_contact_card.dart';
import 'vehicle_tag_scan_screen.dart';

class VehicleQrScreen extends ConsumerStatefulWidget {
  const VehicleQrScreen({super.key});

  @override
  ConsumerState<VehicleQrScreen> createState() => _VehicleQrScreenState();
}

class _VehicleQrScreenState extends ConsumerState<VehicleQrScreen> {
  bool _loading = true;
  bool _savingDnd = false;
  String? _error;
  List<Map<String, dynamic>> _tags = [];
  Map<String, dynamic>? _privacyPlan;
  final Set<String> _expandedAlerts = {};
  bool _callerCardExpanded = false;

  static const _dndOptions = <(int, String)>[
    (10, '10 min'),
    (20, '20 min'),
    (30, '30 min'),
    (40, '40 min'),
    (50, '50 min'),
    (60, '1 hr'),
    (120, '2 hrs'),
    (180, '3 hrs'),
    (360, '6 hrs'),
  ];

  bool get _hasPrivacyShield => (_privacyPlan?['isActive'] as bool?) ?? false;

  String get _planDisplayName {
    if (!_hasPrivacyShield) return 'Direct Mode';
    switch (_privacyPlan?['planType']) {
      case 'privacy_pro':
        return 'Shield Ultra';
      case 'privacy_plus':
        return 'Shield Pro';
      case 'privacy_starter':
        return 'Shield Plus';
      default:
        return 'Privacy Shield';
    }
  }

  bool _isCallActivity(Map<String, dynamic> alert) {
    final reason = ((alert['reason'] ?? '') as String).toLowerCase();
    if (reason == 'masked_call') return true;
    final msg = ((alert['message'] ?? '') as String).toLowerCase();
    return msg.contains('masked voice call') || msg.contains('masked call');
  }

  List<Map<String, dynamic>> _allActivityItems() {
    final items = <Map<String, dynamic>>[];
    for (final tag in _tags) {
      final tagCode = (tag['tagCode'] ?? '') as String;
      final vehicleNumber = (tag['vehicleNumber'] ?? '') as String;
      final vehicleLabel = (tag['vehicleLabel'] ?? '') as String;
      final alerts = (tag['alerts'] as List<dynamic>? ?? const []);
      for (final raw in alerts) {
        if (raw is! Map) continue;
        final alert = Map<String, dynamic>.from(raw);
        items.add({
          ...alert,
          'tagCode': tagCode,
          'vehicleNumber': vehicleNumber,
          'vehicleLabel': vehicleLabel,
          'isCall': _isCallActivity(alert),
        });
      }
    }
    items.sort((a, b) {
      final ta =
          DateTime.tryParse((a['createdAt'] as String?) ?? '')?.millisecondsSinceEpoch ?? 0;
      final tb =
          DateTime.tryParse((b['createdAt'] as String?) ?? '')?.millisecondsSinceEpoch ?? 0;
      return tb.compareTo(ta);
    });
    return items;
  }

  Map<String, List<Map<String, dynamic>>> _groupedAssignedVehicles() {
    final assigned = _tags
        .where(
          (tag) =>
              (tag['isAssigned'] as bool? ?? true) &&
              ((tag['vehicleNumber'] ?? '') as String).isNotEmpty,
        )
        .toList();
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final t in assigned) {
      final key =
          ((t['vehicleNumber'] ?? t['tagCode'] ?? '') as String).trim().toUpperCase();
      groups.putIfAbsent(key, () => []).add(t);
    }
    return groups;
  }

  String _formatActivityTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} · $hour12:$min $ampm';
  }

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  Future<void> _loadTags({bool silent = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _tags = [];
        _privacyPlan = null;
      });
      return;
    }
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final dio = ref.read(apiClientProvider).dio;
      final results = await Future.wait([
        dio.get('/api/tags-qr/mine'),
        dio.get('/api/tags-qr/privacy-plan').catchError((_) => Response(
              requestOptions: RequestOptions(path: '/api/tags-qr/privacy-plan'),
              data: null,
            )),
      ]);
      final raw = results[0].data?['tags'];
      final planRaw = results[1].data;
      final nextPlan =
          planRaw is Map<String, dynamic> ? planRaw : _privacyPlan;
      final isPrivacyActive = (nextPlan?['isActive'] as bool?) ?? false;
      final callerNum =
          ((nextPlan?['maskedCallerNumber'] as String?) ?? '').trim();
      var shouldAutoExpand = false;
      if (isPrivacyActive && callerNum.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        const key = 'safe_caller_first_seen_v1';
        if (!(prefs.getBool(key) ?? false)) {
          shouldAutoExpand = true;
          await prefs.setBool(key, true);
        }
      }
      if (!mounted) return;
      setState(() {
        _tags = raw is List
            ? raw.whereType<Map<String, dynamic>>().toList()
            : [];
        _privacyPlan = nextPlan;
        if (shouldAutoExpand) {
          _callerCardExpanded = true;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load vehicle tags.';
      });
    }
  }

  String _formatDndUntil(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $ampm';
  }

  Future<void> _setVehicleDnd({
    required String tagCode,
    String? vehicleNumber,
    required int durationMinutes,
  }) async {
    if (_savingDnd) return;
    setState(() {
      _savingDnd = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).dio.post(
        '/api/tags-qr/vehicle-dnd',
        data: {
          if (vehicleNumber != null && vehicleNumber.isNotEmpty)
            'vehicleNumber': vehicleNumber,
          'tagCode': tagCode,
          'durationMinutes': durationMinutes,
        },
      );
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not update DND Mode. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _savingDnd = false);
    }
  }

  Future<void> _openDndSheet({
    required String tagCode,
    String? vehicleNumber,
    required String displayTitle,
  }) async {
    int selectedMinutes = 30;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selectedLabel = _dndOptions
              .firstWhere(
                (o) => o.$1 == selectedMinutes,
                orElse: () => (30, '30 min'),
              )
              .$2;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.nightlight_round, color: Colors.indigoAccent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enable DND Mode',
                            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            displayTitle,
                            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                  color: Colors.indigoAccent,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Temporarily pauses parking alerts & calls for all QRs on this vehicle. Auto-resumes automatically (Emergency ICE stays visible).',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.4,
                  children: _dndOptions.map((opt) {
                    final active = selectedMinutes == opt.$1;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          setSheetState(() => selectedMinutes = opt.$1),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: active
                              ? Colors.indigoAccent.withValues(alpha: 0.22)
                              : Theme.of(ctx).cardColor,
                          border: Border.all(
                            color: active
                                ? Colors.indigoAccent
                                : Theme.of(ctx).dividerColor,
                          ),
                        ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: active ? Colors.indigoAccent : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _savingDnd
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            await _setVehicleDnd(
                              tagCode: tagCode,
                              vehicleNumber: vehicleNumber,
                              durationMinutes: selectedMinutes,
                            );
                          },
                    icon: const Icon(Icons.nightlight_round, size: 18),
                    label: Text('Turn On DND ($selectedLabel)'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteUnassignedTag(String code) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Unassigned QR?'),
        content: Text(
          'This will permanently remove $code from your account. You can only delete unassigned QRs.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).dio.post('/api/tags-qr/$code/discard');
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not delete QR. Please try again.');
      }
    }
  }

  void _showPrivacyShieldInfoSheet() {
    _openShieldManagerSheet();
  }

  Future<void> _openShieldManagerSheet() async {
    bool refreshing = false;
    bool bulkSaving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetTheme = Theme.of(ctx);
          final primary = sheetTheme.colorScheme.primary;
          final isShieldActive = _hasPrivacyShield;
          final totalCalls =
              (_privacyPlan?['totalCallsRemaining'] as num?)?.toInt() ?? 0;
          final includedCalls =
              (_privacyPlan?['planCallsRemaining'] as num?)?.toInt() ?? 0;
          final extraCalls =
              (_privacyPlan?['bonusCallsRemaining'] as num?)?.toInt() ?? 0;
          final usedSlots =
              (_privacyPlan?['usedQrSlots'] as num?)?.toInt() ?? 0;
          final maxSlots = (_privacyPlan?['maxQrSlots'] as num?)?.toInt() ?? 2;
          final vehicles = _groupedAssignedVehicles();
          final vehicleCount = vehicles.length;
          final lowThreshold = vehicleCount > 2 ? vehicleCount : 2;
          final isLowCalls = isShieldActive && totalCalls < lowThreshold;

          Future<void> refreshInSheet() async {
            if (refreshing) return;
            setSheetState(() => refreshing = true);
            await _loadTags(silent: true);
            if (ctx.mounted) {
              setSheetState(() => refreshing = false);
            }
          }

          Future<void> setAllVehiclesShield(bool turnOn) async {
            if (!isShieldActive || bulkSaving || vehicles.isEmpty) return;
            final allCodes = vehicles.values
                .expand((qrs) => qrs)
                .map((q) => (q['tagCode'] ?? '') as String)
                .where((c) => c.isNotEmpty)
                .toList();
            if (allCodes.isEmpty) return;
            setSheetState(() => bulkSaving = true);
            final future = _patchVehicleTags(allCodes, {'showPhone': !turnOn});
            setSheetState(() {});
            await future;
            if (ctx.mounted) {
              setSheetState(() => bulkSaving = false);
            }
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.88,
            ),
            child: Material(
              color: sheetTheme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                      child: Column(
                        children: [
                          Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: sheetTheme.colorScheme.onSurface
                                  .withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  isShieldActive
                                      ? Icons.shield_rounded
                                      : Icons.shield_outlined,
                                  color: primary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Privacy Shield & Calls',
                                      style: GoogleFonts.outfit(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isShieldActive
                                                ? const Color(0xFF22C55E)
                                                : sheetTheme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isShieldActive
                                              ? '$_planDisplayName · Active'
                                              : 'Standard Direct Mode',
                                          style: GoogleFonts.outfit(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isShieldActive
                                                ? const Color(0xFF22C55E)
                                                : sheetTheme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Refresh Status',
                                onPressed: refreshing ? null : refreshInSheet,
                                icon: refreshing
                                    ? SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: primary,
                                        ),
                                      )
                                    : const Icon(Icons.refresh_rounded),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: sheetTheme.dividerColor),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 2-card Usage Summary
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: sheetTheme.colorScheme.onSurface
                                          .withValues(alpha: 0.04),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isShieldActive
                                            ? primary.withValues(alpha: 0.35)
                                            : sheetTheme.dividerColor,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'MASKED CALLS',
                                          style: GoogleFonts.outfit(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.8,
                                            color: sheetTheme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          isShieldActive
                                              ? '$totalCalls left'
                                              : 'Direct',
                                          style: GoogleFonts.outfit(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w800,
                                            color: isShieldActive
                                                ? primary
                                                : sheetTheme
                                                    .colorScheme.onSurface,
                                          ),
                                        ),
                                        if (isShieldActive &&
                                            extraCalls > 0) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Included $includedCalls · Extra $extraCalls',
                                            style: GoogleFonts.outfit(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: sheetTheme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: sheetTheme.colorScheme.onSurface
                                          .withValues(alpha: 0.04),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: sheetTheme.dividerColor,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'VEHICLE SLOTS',
                                          style: GoogleFonts.outfit(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.8,
                                            color: sheetTheme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '$usedSlots / $maxSlots',
                                          style: GoogleFonts.outfit(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '2 QRs / vehicle',
                                          style: GoogleFonts.outfit(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: sheetTheme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            if (isLowCalls) ...[
                              const SizedBox(height: 12),
                              Builder(
                                builder: (_) {
                                  final isZero = totalCalls == 0;
                                  final alertColor = isZero
                                      ? sheetTheme.colorScheme.error
                                      : const Color(0xFFF59E0B);
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: alertColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color:
                                            alertColor.withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isZero
                                              ? Icons.error_outline_rounded
                                              : Icons.warning_amber_rounded,
                                          size: 17,
                                          color: alertColor,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            isZero
                                                ? '0 masked calls left. Manage on healingmilestones.in/tag or switch to Direct Mode.'
                                                : 'Low calls ($totalCalls left). Manage on healingmilestones.in/tag.',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: alertColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],

                            // Vehicle-by-vehicle Shield controls
                            if (vehicles.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'VEHICLES',
                                      style: GoogleFonts.outfit(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.9,
                                        color: sheetTheme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  if (isShieldActive && vehicles.length > 1) ...[
                                    TextButton(
                                      onPressed: bulkSaving
                                          ? null
                                          : () => setAllVehiclesShield(true),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: Text(
                                        'All ON',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: bulkSaving
                                          ? null
                                          : () => setAllVehiclesShield(false),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        foregroundColor: sheetTheme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                      child: Text(
                                        'All OFF',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...vehicles.entries.map((entry) {
                                final qrs = entry.value;
                                final first = qrs.first;
                                final vNum =
                                    (first['vehicleNumber'] ?? '') as String;
                                final vLabel =
                                    (first['vehicleLabel'] ?? '') as String;
                                final showPhone =
                                    (first['showPhone'] as bool?) ?? false;
                                final shieldOn = isShieldActive && !showPhone;
                                final codes = qrs
                                    .map((q) => (q['tagCode'] ?? '') as String)
                                    .where((c) => c.isNotEmpty)
                                    .toList();
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: shieldOn
                                        ? primary.withValues(alpha: 0.08)
                                        : sheetTheme.colorScheme.onSurface
                                            .withValues(alpha: 0.035),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: shieldOn
                                          ? primary.withValues(alpha: 0.35)
                                          : sheetTheme.dividerColor,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        shieldOn
                                            ? Icons.shield_outlined
                                            : Icons.phone_outlined,
                                        size: 18,
                                        color: shieldOn
                                            ? primary
                                            : sheetTheme
                                                .colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              vLabel.isNotEmpty
                                                  ? '$vNum · $vLabel'
                                                  : vNum,
                                              style: GoogleFonts.outfit(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              shieldOn
                                                  ? 'Shield ON · Masked calls'
                                                  : 'Direct Mode',
                                              style: GoogleFonts.outfit(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: sheetTheme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isShieldActive)
                                        Switch.adaptive(
                                          value: !showPhone,
                                          activeThumbColor: primary,
                                          onChanged: bulkSaving
                                              ? null
                                              : (turnOn) async {
                                                  final future =
                                                      _patchVehicleTags(
                                                    codes,
                                                    {'showPhone': !turnOn},
                                                  );
                                                  setSheetState(() {});
                                                  await future;
                                                  if (ctx.mounted) {
                                                    setSheetState(() {});
                                                  }
                                                },
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: sheetTheme
                                                .colorScheme.onSurface
                                                .withValues(alpha: 0.06),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            'Direct',
                                            style: GoogleFonts.outfit(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: sheetTheme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              }),
                            ],

                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.language_rounded,
                                    size: 17,
                                    color: primary,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        style: GoogleFonts.outfit(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          height: 1.45,
                                          color: sheetTheme
                                              .colorScheme.onSurface,
                                        ),
                                        children: isShieldActive
                                            ? [
                                                const TextSpan(
                                                  text:
                                                      'Manage Privacy Shield, masked calls & slots on ',
                                                ),
                                                TextSpan(
                                                  text: 'healingmilestones.in/tag',
                                                  style: GoogleFonts.outfit(
                                                    fontWeight: FontWeight.w800,
                                                    color: primary,
                                                  ),
                                                ),
                                                const TextSpan(
                                                  text:
                                                      ' (web) — syncs automatically.',
                                                ),
                                              ]
                                            : [
                                                const TextSpan(
                                                  text:
                                                      'Hides your number & enables masked calls. Activate or manage on ',
                                                ),
                                                TextSpan(
                                                  text: 'healingmilestones.in/tag',
                                                  style: GoogleFonts.outfit(
                                                    fontWeight: FontWeight.w800,
                                                    color: primary,
                                                  ),
                                                ),
                                                const TextSpan(
                                                  text: ' (web), then tap Refresh.',
                                                ),
                                              ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(height: 1, color: sheetTheme.dividerColor),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: refreshing ? null : refreshInSheet,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: Text(
                                refreshing ? 'Syncing...' : 'Refresh Status',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: Text(
                                'Done',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openActivityHistorySheet({String initialFilter = 'all'}) async {
    String filter = initialFilter;
    final allItems = _allActivityItems();
    final callCount = allItems.where((e) => e['isCall'] == true).length;
    final alertCount = allItems.length - callCount;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetTheme = Theme.of(ctx);
          final primary = sheetTheme.colorScheme.primary;
          final filtered = allItems.where((e) {
            if (filter == 'calls') return e['isCall'] == true;
            if (filter == 'alerts') return e['isCall'] != true;
            return true;
          }).toList();

          Widget filterChip(String id, String label) {
            final selected = filter == id;
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setSheetState(() => filter = id),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? primary
                      : sheetTheme.colorScheme.onSurface
                          .withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected ? primary : sheetTheme.dividerColor,
                  ),
                ),
                child: Text(
                  label,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? sheetTheme.colorScheme.onPrimary
                        : sheetTheme.colorScheme.onSurface,
                  ),
                ),
              ),
            );
          }

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85,
            ),
            child: Material(
              color: sheetTheme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                      child: Column(
                        children: [
                          Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: sheetTheme.colorScheme.onSurface
                                  .withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.history_rounded,
                                  color: primary,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Calls & Safety Alerts',
                                      style: GoogleFonts.outfit(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    Text(
                                      'Masked calls and scan alerts across your vehicles',
                                      style: GoogleFonts.lora(
                                        fontSize: 11.5,
                                        color: sheetTheme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                filterChip('all', 'All (${allItems.length})'),
                                filterChip(
                                  'calls',
                                  'Masked Calls ($callCount)',
                                ),
                                filterChip(
                                  'alerts',
                                  'Parking & Alerts ($alertCount)',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: sheetTheme.dividerColor),
                    Flexible(
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 44,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    filter == 'calls'
                                        ? Icons.phone_in_talk_outlined
                                        : Icons.notifications_none_rounded,
                                    size: 38,
                                    color: sheetTheme
                                        .colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.6),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    filter == 'calls'
                                        ? 'No masked calls yet'
                                        : filter == 'alerts'
                                            ? 'No parking or safety alerts yet'
                                            : 'No call or alert history yet',
                                    style: GoogleFonts.outfit(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Whenever someone scans your vehicle QR to place a masked call or send an alert, it will appear here.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.lora(
                                      fontSize: 12.5,
                                      color: sheetTheme
                                          .colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 14, 20, 24),
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final item = filtered[idx];
                                final isCall = item['isCall'] == true;
                                final reason =
                                    ((item['reason'] ?? '') as String)
                                        .toLowerCase();
                                final isEmergency = reason.contains('emerg') ||
                                    reason.contains('accident');
                                final accentColor = isCall
                                    ? const Color(0xFF22C55E)
                                    : isEmergency
                                        ? sheetTheme.colorScheme.error
                                        : primary;
                                final title = (item['reasonLabel'] ??
                                        item['reason'] ??
                                        'Alert')
                                    .toString();
                                final msg = (item['message'] as String?)?.trim();
                                final vNum =
                                    (item['vehicleNumber'] as String?)?.trim() ??
                                        '';
                                final vLabel =
                                    (item['vehicleLabel'] as String?)?.trim() ??
                                        '';
                                final tagCode =
                                    (item['tagCode'] as String?)?.trim() ?? '';
                                final when = _formatActivityTimestamp(
                                  item['createdAt'] as String?,
                                );
                                final vehicleTitle = vNum.isNotEmpty
                                    ? (vLabel.isNotEmpty
                                        ? '$vNum · $vLabel'
                                        : vNum)
                                    : (vLabel.isNotEmpty ? vLabel : tagCode);

                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: sheetTheme.colorScheme.onSurface
                                        .withValues(alpha: 0.035),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: sheetTheme.dividerColor,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: accentColor.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          isCall
                                              ? Icons.phone_in_talk_rounded
                                              : isEmergency
                                                  ? Icons.emergency_outlined
                                                  : Icons
                                                      .notifications_active_outlined,
                                          size: 18,
                                          color: accentColor,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    title,
                                                    style: GoogleFonts.outfit(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                                if (when.isNotEmpty) ...[
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    when,
                                                    style: GoogleFonts.outfit(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: sheetTheme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                if (vehicleTitle.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 2.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: accentColor
                                                          .withValues(
                                                        alpha: 0.12,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        10,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      vehicleTitle,
                                                      style: GoogleFonts.outfit(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: accentColor,
                                                      ),
                                                    ),
                                                  ),
                                                if (tagCode.isNotEmpty)
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: sheetTheme
                                                          .colorScheme.onSurface
                                                          .withValues(
                                                        alpha: 0.06,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        10,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      tagCode,
                                                      style: GoogleFonts.outfit(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: sheetTheme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            if (msg != null &&
                                                msg.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                msg,
                                                style: GoogleFonts.lora(
                                                  fontSize: 12.5,
                                                  height: 1.4,
                                                  color: sheetTheme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openCreateWizard() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CreateVehicleTagScreen(),
      ),
    );
    if (created == true) {
      await _loadTags(silent: true);
    }
  }

  Future<void> _openQrScanner() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const _VehicleQrScannerScreen(),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehicleTagScanScreen(tagCode: code),
      ),
    );
    if (mounted) {
      await _loadTags(silent: true);
    }
  }

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _formatIndianPlate(String raw) {
    final clean = _normalizeVehicleNumber(raw);
    final std =
        RegExp(r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{4})$').firstMatch(clean);
    if (std != null) {
      return [std.group(1), std.group(2), std.group(3), std.group(4)]
          .where((p) => p != null && p.isNotEmpty)
          .join(' ');
    }
    final bh =
        RegExp(r'^(\d{2})(BH)(\d{4})([A-Z]{1,2})$').firstMatch(clean);
    if (bh != null) {
      return '${bh.group(1)} ${bh.group(2)} ${bh.group(3)} ${bh.group(4)}';
    }
    return raw.trim();
  }

  Future<void> _releaseTag(String code, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Release / Unlink Sticker?'),
        content: Text(
          'Releasing $displayName ($code) unlinks it from your vehicle and moves it to Unassigned Stickers. The QR code remains yours so you can reassign it anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Release Sticker'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).dio.post('/api/tags-qr/$code/release');
      await _loadTags(silent: true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not release sticker. Please try again.');
      }
    }
  }

  Widget _sheetField({
    required ThemeData theme,
    required TextEditingController controller,
    required String label,
    required String hint,
    TextCapitalization caps = TextCapitalization.none,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            textCapitalization: caps,
            keyboardType: keyboardType,
            onChanged: onChanged,
            style: GoogleFonts.outfit(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                fontSize: 13.5,
              ),
              isDense: true,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditSheet(
    Map<String, dynamic> tag, {
    bool focusIce = false,
  }) async {
    final code = (tag['tagCode'] ?? '') as String;
    final vehicleNumCtrl = TextEditingController(
      text: (tag['vehicleNumber'] ?? '') as String,
    );
    final labelCtrl =
        TextEditingController(text: (tag['vehicleLabel'] ?? '') as String);
    final phoneCtrl =
        TextEditingController(text: (tag['whatsappNumber'] ?? '') as String);
    final iceNameCtrl =
        TextEditingController(text: (tag['iceContactName'] ?? '') as String);
    final icePhoneCtrl =
        TextEditingController(text: (tag['iceContactPhone'] ?? '') as String);
    bool privacyMode = !((tag['showPhone'] as bool?) ?? false);
    bool showIce = focusIce ? true : ((tag['showIce'] as bool?) ?? false);
    bool saving = false;
    String? sheetError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetTheme = Theme.of(ctx);
          final accent = sheetTheme.colorScheme.primary;
          final isReassign = ((tag['vehicleNumber'] ?? '') as String).isEmpty;
          return Material(
            color: sheetTheme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: sheetTheme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      isReassign ? 'Reassign Sticker' : 'Edit Vehicle Tag',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isReassign
                          ? 'Link sticker $code to a car or bike.'
                          : 'Changes automatically sync across all QR stickers on this vehicle.',
                      style: GoogleFonts.lora(
                        fontSize: 12.5,
                        color: sheetTheme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _sheetField(
                      theme: sheetTheme,
                      controller: vehicleNumCtrl,
                      label: 'VEHICLE NUMBER *',
                      hint: 'e.g. UP32SL9030',
                      caps: TextCapitalization.characters,
                      onChanged: (_) {
                        if (sheetError != null) {
                          setSheetState(() => sheetError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _sheetField(
                      theme: sheetTheme,
                      controller: labelCtrl,
                      label: 'VEHICLE NAME (OPTIONAL)',
                      hint: "e.g. Garud or Dad's Car",
                    ),
                    const SizedBox(height: 12),
                    _sheetField(
                      theme: sheetTheme,
                      controller: phoneCtrl,
                      label: 'WHATSAPP / PHONE NUMBER *',
                      hint: '10-digit +91 mobile number',
                      keyboardType: TextInputType.phone,
                      onChanged: (_) {
                        if (sheetError != null) {
                          setSheetState(() => sheetError = null);
                        }
                      },
                    ),
                    if (sheetError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        sheetError!,
                        style: TextStyle(
                          color: sheetTheme.colorScheme.error,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Material(
                      color: sheetTheme.colorScheme.onSurface.withValues(
                        alpha: 0.04,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: sheetTheme.dividerColor),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Privacy Shield',
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            'Hide my actual number from scanners',
                            style: GoogleFonts.lora(fontSize: 12),
                          ),
                          value: privacyMode,
                          onChanged: (v) {
                            if (v && !_hasPrivacyShield) {
                              _showPrivacyShieldInfoSheet();
                              return;
                            }
                            setSheetState(() => privacyMode = v);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    IceContactEditor(
                      showIce: showIce,
                      onToggleShowIce: (v) => setSheetState(() => showIce = v),
                      nameController: iceNameCtrl,
                      phoneController: icePhoneCtrl,
                      driverPhone: phoneCtrl.text,
                      suggestions: collectIceSuggestions(
                        _tags,
                        currentDriverPhone: phoneCtrl.text,
                        excludeTagCode: code,
                      ),
                      onChanged: () => setSheetState(() {
                        if (sheetError != null) sheetError = null;
                      }),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: sheetTheme.colorScheme.onPrimary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        onPressed: saving
                            ? null
                            : () async {
                                final normalized = _normalizeVehicleNumber(
                                  vehicleNumCtrl.text,
                                );
                                if (!_vehicleNumberRe.hasMatch(normalized)) {
                                  setSheetState(() {
                                    sheetError =
                                        'Enter a valid vehicle number (e.g. KA01AB1234).';
                                  });
                                  return;
                                }
                                final phoneDigits = phoneCtrl.text.replaceAll(
                                  RegExp(r'\D'),
                                  '',
                                );
                                if (phoneDigits.length < 10) {
                                  setSheetState(() {
                                    sheetError =
                                        'Enter a valid 10-digit WhatsApp / phone number.';
                                  });
                                  return;
                                }
                                if (showIce &&
                                    areIcePhonesSame(
                                      phoneCtrl.text,
                                      icePhoneCtrl.text,
                                    )) {
                                  setSheetState(() {
                                    sheetError =
                                        'Emergency (ICE) contact number cannot be the same as this vehicle driver\'s contact number.';
                                  });
                                  return;
                                }
                                setSheetState(() => saving = true);
                                try {
                                  await ref.read(apiClientProvider).dio.patch(
                                    '/api/tags-qr/$code',
                                    data: {
                                      'vehicleNumber': normalized,
                                      'vehicleLabel': labelCtrl.text.trim(),
                                      'whatsappNumber': phoneCtrl.text.trim(),
                                      'showPhone': !privacyMode,
                                      'showIce': showIce,
                                      'iceContactName': iceNameCtrl.text.trim(),
                                      'iceContactPhone':
                                          icePhoneCtrl.text.trim(),
                                      if (isReassign) 'isActive': true,
                                    },
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _loadTags(silent: true);
                                } catch (_) {
                                  setSheetState(() {
                                    saving = false;
                                    sheetError = 'Could not update tag.';
                                  });
                                }
                              },
                        child: Text(
                          saving ? 'Saving...' : 'Save Changes',
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _patchVehicleTags(
    List<String> tagCodes,
    Map<String, dynamic> data,
  ) async {
    if (tagCodes.isEmpty) return;
    final codeSet = tagCodes.map((c) => c.toUpperCase()).toSet();
    final previousTags =
        _tags.map((t) => Map<String, dynamic>.from(t)).toList();

    // Optimistic local state update — zero full-page loading flash!
    setState(() {
      _tags = _tags.map((t) {
        final c = ((t['tagCode'] ?? '') as String).toUpperCase();
        if (!codeSet.contains(c)) return t;
        return {...t, ...data};
      }).toList();
    });

    try {
      final dio = ref.read(apiClientProvider).dio;
      await Future.wait(
        tagCodes.map((c) => dio.patch('/api/tags-qr/$c', data: data)),
      );
      await _loadTags(silent: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _tags = previousTags);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update vehicle tag.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Vehicle QR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Scan Vehicle QR',
            onPressed: _openQrScanner,
          ),
          if (user != null)
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded),
              tooltip: 'Generate New Tag',
              onPressed: _openCreateWizard,
            ),
        ],
      ),
      body: user == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Please sign in to create or manage your Vehicle Safety QR tags.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              color: primary,
              onRefresh: _loadTags,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 44),
                children: [
                  // Luxury Membership & Region Hero Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: theme.dividerColor, width: 1),
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.75),
                        radius: 1.15,
                        colors: [
                          primary.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.14
                                : 0.08,
                          ),
                          theme.colorScheme.surface,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: _openShieldManagerSheet,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.3),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _hasPrivacyShield
                                          ? Icons.shield_outlined
                                          : Icons.qr_code_2_rounded,
                                      size: 13,
                                      color: primary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _planDisplayName.toUpperCase(),
                                      style: GoogleFonts.outfit(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.9,
                                        color: primary,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 13,
                                      color: primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.public_rounded,
                                    size: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'INDIA ONLY · +91',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Vehicle Safety Tags',
                          style: GoogleFonts.outfit(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Let anyone reach you privately about parking, lights, or emergencies without exposing your phone number.',
                          style: GoogleFonts.lora(
                            fontSize: 12.5,
                            height: 1.45,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_privacyPlan != null) ...[
                          const SizedBox(height: 16),
                          Material(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.035,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: theme.dividerColor.withValues(alpha: 0.7),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _openShieldManagerSheet,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        children: [
                                          Text(
                                            'VEHICLE SLOTS',
                                            style: GoogleFonts.outfit(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${_privacyPlan?['usedQrSlots'] ?? 0} / ${_privacyPlan?['maxQrSlots'] ?? 2}',
                                            style: GoogleFonts.outfit(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 26,
                                      color: theme.dividerColor,
                                    ),
                                    Expanded(
                                      child: Column(
                                        children: [
                                          Text(
                                            _hasPrivacyShield
                                                ? 'MASKED CALLS'
                                                : 'CALL MODE',
                                            style: GoogleFonts.outfit(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.9,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            _hasPrivacyShield
                                                ? '${_privacyPlan?['totalCallsRemaining'] ?? 0} left'
                                                : 'Direct',
                                            style: GoogleFonts.outfit(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: _hasPrivacyShield
                                                  ? primary
                                                  : theme.colorScheme.onSurface,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Low Masked Calls Warning Banner (< 2 calls or < 1 per vehicle)
                          Builder(
                            builder: (_) {
                              if (!_hasPrivacyShield) {
                                return const SizedBox.shrink();
                              }
                              final callsLeft =
                                  (_privacyPlan?['totalCallsRemaining'] as num?)
                                          ?.toInt() ??
                                      0;
                              final vehicleCount = _tags
                                  .map((t) =>
                                      (t['vehicleNumber'] as String?)?.trim() ??
                                      '')
                                  .where((v) => v.isNotEmpty)
                                  .toSet()
                                  .length;
                              final threshold =
                                  vehicleCount > 2 ? vehicleCount : 2;
                              if (callsLeft >= threshold) {
                                return const SizedBox.shrink();
                              }
                              final isZero = callsLeft == 0;
                              final alertColor = isZero
                                  ? theme.colorScheme.error
                                  : const Color(0xFFF59E0B);
                              return Container(
                                margin: const EdgeInsets.only(top: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: alertColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: alertColor.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      isZero
                                          ? Icons.error_outline_rounded
                                          : Icons.warning_amber_rounded,
                                      size: 18,
                                      color: alertColor,
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        isZero
                                            ? '0 masked calls left. Manage on healingmilestones.in/tag or switch to Direct Mode.'
                                            : 'Low masked calls ($callsLeft left). Manage on healingmilestones.in/tag.',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          height: 1.4,
                                          color: alertColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _openCreateWizard,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primary,
                              foregroundColor: theme.colorScheme.onPrimary,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: Text(
                              'Add Vehicle / Family Tag',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Builder(
                          builder: (_) {
                            final activityCount = _allActivityItems().length;
                            return Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _openShieldManagerSheet,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          theme.colorScheme.onSurface,
                                      side: BorderSide(
                                        color: theme.dividerColor,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                        horizontal: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    icon: Icon(
                                      Icons.shield_outlined,
                                      size: 16,
                                      color: primary,
                                    ),
                                    label: Text(
                                      'Shield & Calls',
                                      style: GoogleFonts.outfit(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _openActivityHistorySheet(),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          theme.colorScheme.onSurface,
                                      side: BorderSide(
                                        color: theme.dividerColor,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                        horizontal: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    icon: Icon(
                                      Icons.history_rounded,
                                      size: 16,
                                      color: primary,
                                    ),
                                    label: Text(
                                      activityCount > 0
                                          ? 'Call Log ($activityCount)'
                                          : 'Call & Alert Log',
                                      style: GoogleFonts.outfit(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  // Collapsible Safe Caller Contact Card (only when Privacy Shield is active)
                  if (((_privacyPlan?['isActive'] as bool?) ?? false) &&
                      (((_privacyPlan?['maskedCallerNumber'] as String?) ?? '')
                          .trim()
                          .isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    SafeCallerContactCard(
                      key: ValueKey('safe_caller_$_callerCardExpanded'),
                      callerNumber:
                          ((_privacyPlan?['maskedCallerNumber'] as String?) ??
                                  '')
                              .trim(),
                      vcardUrl:
                          ((_privacyPlan?['callerVcardUrl'] as String?) ?? '')
                                  .trim()
                                  .isNotEmpty
                              ? ((_privacyPlan?['callerVcardUrl'] as String?) ??
                                      '')
                                  .trim()
                              : kDefaultCallerVcardUrl,
                      collapsible: true,
                      initiallyExpanded: _callerCardExpanded,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_loading)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: CircularProgressIndicator(color: primary),
                      ),
                    )
                  else if (_tags.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.directions_car_outlined,
                            size: 38,
                            color: primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No vehicle tags yet',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap "Add Vehicle / Family Tag" above to create your first QR safety sticker.',
                            style: GoogleFonts.lora(
                              fontSize: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Group assigned QR tags by vehicleNumber so 2 QRs on the
                    // same car/bike appear together inside ONE unified card.
                    ...(() {
                      final assigned = _tags
                          .where(
                            (tag) =>
                                (tag['isAssigned'] as bool? ?? true) &&
                                ((tag['vehicleNumber'] ?? '') as String)
                                    .isNotEmpty,
                          )
                          .toList();
                      final groups = <String, List<Map<String, dynamic>>>{};
                      for (final t in assigned) {
                        final key = ((t['vehicleNumber'] ?? t['tagCode'] ?? '')
                                as String)
                            .trim()
                            .toUpperCase();
                        groups.putIfAbsent(key, () => []).add(t);
                      }
                      final cardAccents = <Color>[
                        primary,
                        const Color(0xFF10B981),
                        const Color(0xFF38BDF8),
                        const Color(0xFFF59E0B),
                      ];
                      final isDark = theme.brightness == Brightness.dark;
                      return groups.entries
                          .toList()
                          .asMap()
                          .entries
                          .map((indexedEntry) {
                        final groupIdx = indexedEntry.key;
                        final entry = indexedEntry.value;
                        final accentColor =
                            cardAccents[groupIdx % cardAccents.length];
                        final qrs = entry.value;
                        final tag = qrs.first;
                        final code = (tag['tagCode'] ?? '') as String;
                        final vehicleNumber =
                            (tag['vehicleNumber'] ?? '') as String;
                        final label = (tag['vehicleLabel'] ?? '') as String;
                        final phone = (tag['whatsappNumber'] ?? '') as String;
                        final formattedPlate = vehicleNumber.isNotEmpty
                            ? _formatIndianPlate(vehicleNumber)
                            : '';
                        final displayTitle = label.isNotEmpty
                            ? label
                            : (formattedPlate.isNotEmpty
                                ? formattedPlate
                                : code);
                        final isActive =
                            qrs.any((q) => (q['isActive'] as bool?) ?? true);
                        final dndActive =
                            qrs.any((q) => (q['dndActive'] as bool?) ?? false);
                        final dndUntil = qrs
                            .map((q) => q['dndUntil'] as String?)
                            .firstWhere(
                              (u) => u != null && u.isNotEmpty,
                              orElse: () => null,
                            );
                        final showPhone = (tag['showPhone'] as bool?) ?? false;
                        final allAlerts = qrs
                            .expand(
                              (q) => (q['alerts'] as List<dynamic>? ?? const []),
                            )
                            .toList();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 22),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.16 : 0.12,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.35 : 0.08,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(23),
                            child: Stack(
                              children: [
                                Positioned(
                                  left: 0,
                                  top: 0,
                                  bottom: 0,
                                  width: 4,
                                  child: ColoredBox(color: accentColor),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Shaded Vehicle Header Band
                                      Container(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          15,
                                          16,
                                          14,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight,
                                            colors: [
                                              accentColor.withValues(
                                                alpha: isDark ? 0.14 : 0.10,
                                              ),
                                              accentColor.withValues(
                                                alpha: isDark ? 0.03 : 0.02,
                                              ),
                                              Colors.transparent,
                                            ],
                                          ),
                                          border: Border(
                                            bottom: BorderSide(
                                              color: theme.dividerColor,
                                            ),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                Container(
                                                  width: 38,
                                                  height: 38,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        accentColor.withValues(
                                                      alpha: 0.15,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    border: Border.all(
                                                      color: accentColor
                                                          .withValues(
                                                        alpha: 0.35,
                                                      ),
                                                    ),
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .directions_car_filled_rounded,
                                                    size: 19,
                                                    color: accentColor,
                                                  ),
                                                ),
                                                const SizedBox(width: 11),
                                                Expanded(
                                                  child: Wrap(
                                                    spacing: 7,
                                                    runSpacing: 4,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        displayTitle,
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 18,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          letterSpacing: -0.3,
                                                        ),
                                                      ),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 8,
                                                          vertical: 2.5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface
                                                              .withValues(
                                                            alpha: 0.07,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(20),
                                                        ),
                                                        child: Text(
                                                          '${qrs.length}/2 QRs',
                                                          style: GoogleFonts
                                                              .outfit(
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    if (tag['showIce'] !=
                                                            true ||
                                                        ((tag['iceContactPhone']
                                                                    as String?)
                                                                ?.trim()
                                                                .isEmpty ??
                                                            true)) ...[
                                                      OutlinedButton.icon(
                                                        onPressed: () =>
                                                            _openEditSheet(
                                                          tag,
                                                          focusIce: true,
                                                        ),
                                                        style: OutlinedButton
                                                            .styleFrom(
                                                          foregroundColor: theme
                                                              .colorScheme
                                                              .error,
                                                          side: BorderSide(
                                                            color: theme
                                                                .colorScheme
                                                                .error
                                                                .withValues(
                                                              alpha: 0.45,
                                                            ),
                                                          ),
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 9,
                                                            vertical: 6,
                                                          ),
                                                          minimumSize:
                                                              Size.zero,
                                                          tapTargetSize:
                                                              MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                          shape:
                                                              RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              20,
                                                            ),
                                                          ),
                                                        ),
                                                        icon: const Icon(
                                                          Icons
                                                              .medical_services_outlined,
                                                          size: 13,
                                                        ),
                                                        label: Text(
                                                          '+ ICE',
                                                          style: GoogleFonts
                                                              .outfit(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                    ],
                                                    OutlinedButton.icon(
                                                      onPressed: () =>
                                                          _openEditSheet(tag),
                                                      style: OutlinedButton
                                                          .styleFrom(
                                                        foregroundColor: theme
                                                            .colorScheme
                                                            .onSurface,
                                                        side: BorderSide(
                                                          color: theme
                                                              .dividerColor,
                                                        ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 11,
                                                          vertical: 6,
                                                        ),
                                                        minimumSize: Size.zero,
                                                        tapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(20),
                                                        ),
                                                      ),
                                                      icon: const Icon(
                                                        Icons.edit_outlined,
                                                        size: 13.5,
                                                      ),
                                                      label: Text(
                                                        'Edit',
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                            if (formattedPlate.isNotEmpty ||
                                                phone.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Wrap(
                                                spacing: 10,
                                                runSpacing: 6,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  if (formattedPlate.isNotEmpty)
                                                    Container(
                                                      decoration: BoxDecoration(
                                                        color: isDark
                                                            ? const Color(
                                                                0xFF09090B,
                                                              )
                                                            : theme.colorScheme
                                                                .surface,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(7),
                                                        border: Border.all(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface
                                                              .withValues(
                                                            alpha: 0.22,
                                                          ),
                                                        ),
                                                      ),
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 6,
                                                                vertical: 3.5,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: const Color(
                                                                  0xFF0EA5E9,
                                                                ).withValues(
                                                                  alpha: isDark
                                                                      ? 0.22
                                                                      : 0.14,
                                                                ),
                                                                border: Border(
                                                                  right:
                                                                      BorderSide(
                                                                    color: theme
                                                                        .colorScheme
                                                                        .onSurface
                                                                        .withValues(
                                                                      alpha:
                                                                          0.16,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                              child: Text(
                                                                'IND',
                                                                style: GoogleFonts
                                                                    .outfit(
                                                                  fontSize: 8.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w900,
                                                                  letterSpacing:
                                                                      0.4,
                                                                  color: isDark
                                                                      ? const Color(
                                                                          0xFF7DD3FC,
                                                                        )
                                                                      : const Color(
                                                                          0xFF0369A1,
                                                                        ),
                                                                ),
                                                              ),
                                                            ),
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 8,
                                                                vertical: 2.5,
                                                              ),
                                                              child: Text(
                                                                formattedPlate,
                                                                style: GoogleFonts
                                                                    .outfit(
                                                                  fontSize: 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w900,
                                                                  letterSpacing:
                                                                      1.0,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  if (phone.isNotEmpty)
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons.phone_outlined,
                                                          size: 13,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          phone,
                                                          style: GoogleFonts
                                                              .outfit(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      // Card Body
                                      Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                              // Stacked QR tiles for this vehicle (1 or 2 QRs)
                              Column(
                                children: List.generate(qrs.length, (idx) {
                                  final q = qrs[idx];
                                  final qCode = (q['tagCode'] ?? '') as String;
                                  final qUrl =
                                      'https://healingmilestones.in/tag/$qCode';
                                  return Container(
                                    margin: EdgeInsets.only(
                                      bottom: idx < qrs.length - 1 ? 10 : 0,
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.035),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: theme.dividerColor,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        GestureDetector(
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    VehicleTagScanScreen(
                                                  tagCode: qCode,
                                                ),
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.all(5),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: QrImageView(
                                              data: qUrl,
                                              size: 62,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'QR ${idx + 1}',
                                                style: GoogleFonts.outfit(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.6,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                qCode,
                                                style: GoogleFonts.outfit(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  color: primary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    onTap: () {
                                                      Navigator.of(context).push(
                                                        MaterialPageRoute(
                                                          builder: (_) =>
                                                              VehicleTagScanScreen(
                                                            tagCode: qCode,
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: 2,
                                                      ),
                                                      child: Text(
                                                        'Preview',
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 10,
                                                    ),
                                                    child: Text(
                                                      '·',
                                                      style: TextStyle(
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ),
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    onTap: () => _releaseTag(
                                                      qCode,
                                                      displayTitle,
                                                    ),
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: 2,
                                                      ),
                                                      child: Text(
                                                        'Unlink',
                                                        style:
                                                            GoogleFonts.outfit(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: theme
                                                              .colorScheme
                                                              .error,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 14),
                              // Dedicated Privacy Shield ON/OFF Toggle Row
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: !showPhone
                                      ? primary.withValues(alpha: 0.1)
                                      : theme.colorScheme.onSurface
                                          .withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: !showPhone
                                        ? primary.withValues(alpha: 0.35)
                                        : theme.dividerColor,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      !showPhone
                                          ? Icons.shield_outlined
                                          : Icons.phone_outlined,
                                      size: 18,
                                      color: !showPhone
                                          ? primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            !showPhone
                                                ? 'Privacy Shield ON'
                                                : 'Privacy Shield OFF',
                                            style: GoogleFonts.outfit(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: !showPhone
                                                  ? primary
                                                  : theme.colorScheme.onSurface,
                                            ),
                                          ),
                                          Text(
                                            !showPhone
                                                ? 'Numbers hidden · Masked driver & ICE calls'
                                                : 'Direct call · Phone numbers visible on scan',
                                            style: GoogleFonts.lora(
                                              fontSize: 11,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: !showPhone,
                                      activeThumbColor: primary,
                                      onChanged: (turnOn) {
                                        if (turnOn && !_hasPrivacyShield) {
                                          _showPrivacyShieldInfoSheet();
                                          return;
                                        }
                                        _patchVehicleTags(
                                          qrs
                                              .map((q) =>
                                                  (q['tagCode'] ?? '') as String)
                                              .where((c) => c.isNotEmpty)
                                              .toList(),
                                          {'showPhone': !turnOn},
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Active & DND Controls (syncs all QRs on this vehicle)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _controlPill(
                                    theme: theme,
                                    icon: isActive
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.pause_circle_outline_rounded,
                                    label: isActive ? 'Active' : 'Paused',
                                    active: isActive,
                                    activeColor: const Color(0xFF22C55E),
                                    onTap: () => _patchVehicleTags(
                                      qrs
                                          .map((q) => (q['tagCode'] ?? '') as String)
                                          .where((c) => c.isNotEmpty)
                                          .toList(),
                                      {'isActive': !isActive},
                                    ),
                                  ),
                                  _controlPill(
                                    theme: theme,
                                    icon: Icons.bedtime_outlined,
                                    label: dndActive
                                        ? 'DND · ${_formatDndUntil(dndUntil)}'
                                        : 'DND Off',
                                    active: dndActive,
                                    activeColor: const Color(0xFFF59E0B),
                                    onTap: _savingDnd
                                        ? null
                                        : () {
                                            if (!dndActive) {
                                              _openDndSheet(
                                                tagCode: code,
                                                vehicleNumber: vehicleNumber,
                                                displayTitle: displayTitle,
                                              );
                                            } else {
                                              _setVehicleDnd(
                                                tagCode: code,
                                                vehicleNumber: vehicleNumber,
                                                durationMinutes: 0,
                                              );
                                            }
                                          },
                                  ),
                                ],
                              ),
                              if (allAlerts.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Divider(height: 1, color: theme.dividerColor),
                                const SizedBox(height: 6),
                                Builder(
                                  builder: (context) {
                                    final isAlertsOpen =
                                        _expandedAlerts.contains(entry.key);
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          onTap: () {
                                            setState(() {
                                              if (isAlertsOpen) {
                                                _expandedAlerts
                                                    .remove(entry.key);
                                              } else {
                                                _expandedAlerts.add(entry.key);
                                              }
                                            });
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons
                                                      .notifications_none_rounded,
                                                  size: 15,
                                                  color: primary,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'RECENT ALERTS (${allAlerts.length})',
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.9,
                                                    color: primary,
                                                  ),
                                                ),
                                                const Spacer(),
                                                AnimatedRotation(
                                                  turns:
                                                      isAlertsOpen ? 0.5 : 0.0,
                                                  duration: const Duration(
                                                    milliseconds: 200,
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .keyboard_arrow_down_rounded,
                                                    size: 19,
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        AnimatedSize(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          alignment: Alignment.topCenter,
                                          child: isAlertsOpen
                                              ? Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    top: 4,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: allAlerts
                                                        .take(10)
                                                        .map((a) {
                                                      final m = a
                                                          as Map<String,
                                                              dynamic>;
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          bottom: 6,
                                                        ),
                                                        child: Text(
                                                          '• ${m['reasonLabel'] ?? m['reason']}${m['message'] != null ? ' — "${m['message']}"' : ''}',
                                                          style:
                                                              GoogleFonts.lora(
                                                            fontSize: 12.5,
                                                            height: 1.4,
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      );
                                                    }).toList(),
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList();
                    })(),
                    if (_tags.any(
                      (tag) =>
                          tag['isAssigned'] == false ||
                          ((tag['vehicleNumber'] ?? '') as String).isEmpty,
                    )) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Unassigned / Released Stickers',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Still owned by your account — reassign any sticker to a vehicle anytime.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      ..._tags
                          .where(
                            (tag) =>
                                tag['isAssigned'] == false ||
                                ((tag['vehicleNumber'] ?? '') as String)
                                    .isEmpty,
                          )
                          .map((tag) {
                        final code = (tag['tagCode'] ?? '') as String;
                        final url = 'https://healingmilestones.in/tag/$code';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: QrImageView(data: url, size: 54),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      code,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        color: primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'Unassigned • Ready to reuse',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton(
                                onPressed: () => _openEditSheet(tag),
                                child: const Text('Reassign'),
                              ),
                              IconButton(
                                tooltip: 'Delete unassigned QR',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                ),
                                onPressed: () => _deleteUnassignedTag(code),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _controlPill({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required bool active,
    required Color activeColor,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.14)
              : theme.colorScheme.onSurface.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active
                ? activeColor.withValues(alpha: 0.4)
                : theme.dividerColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? activeColor : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: active ? activeColor : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 7),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 28,
              height: 16,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: active
                    ? activeColor
                    : theme.colorScheme.onSurface.withValues(alpha: 0.24),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment:
                    active ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleQrScannerScreen extends StatefulWidget {
  const _VehicleQrScannerScreen();

  @override
  State<_VehicleQrScannerScreen> createState() =>
      _VehicleQrScannerScreenState();
}

class _VehicleQrScannerScreenState extends State<_VehicleQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _extractTagCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final tagIdx = uri.pathSegments.indexWhere(
        (s) => s.toLowerCase() == 'tag',
      );
      if (tagIdx != -1 && tagIdx + 1 < uri.pathSegments.length) {
        final candidate = uri.pathSegments[tagIdx + 1].trim().toUpperCase();
        if (RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(candidate)) {
          return candidate;
        }
      }
    }
    final upper = trimmed.toUpperCase();
    if (RegExp(r'^[A-Z0-9]{4,20}$').hasMatch(upper)) {
      return upper;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Scan Vehicle QR',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on_rounded),
            tooltip: 'Toggle Flash',
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final val = barcode.rawValue;
                if (val == null) continue;
                final code = _extractTagCode(val);
                if (code != null) {
                  _handled = true;
                  Navigator.of(context).pop(code);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: primary, width: 2.5),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 44,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: primary.withValues(alpha: 0.4)),
              ),
              child: Text(
                'Point your camera at a Healing Milestones Vehicle Safety QR sticker to alert the owner or activate it.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
