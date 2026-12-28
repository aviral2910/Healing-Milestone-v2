import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import 'create_vehicle_tag_screen.dart';
import '../widgets/ice_contact_editor.dart';
import '../widgets/safe_caller_contact_card.dart';
import 'vehicle_tag_scan_screen.dart';

class VehicleQrScreen extends ConsumerStatefulWidget {
  const VehicleQrScreen({super.key});

  @override
  ConsumerState<VehicleQrScreen> createState() => _VehicleQrScreenState();
}

class _VehicleQrScreenState extends ConsumerState<VehicleQrScreen>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _savingDnd = false;
  String? _error;
  List<Map<String, dynamic>> _tags = [];
  Map<String, dynamic>? _privacyPlan;
  final Set<String> _expandedAlerts = {};
  bool _callerCardExpanded = false;
  Set<String> _dismissedOrderIds = {};
  String _activeTab = 'vehicles'; // 'vehicles' | 'alerts' | 'unassigned'
  bool _searchPanelOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  bool _searching = false;
  String? _searchError;
  Map<String, dynamic>? _searchResult;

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
    WidgetsBinding.instance.addObserver(this);
    _loadDismissedOrderIds();
    _loadTags();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchVehicle() async {
    final cleaned = _searchCtrl.text.trim();
    if (cleaned.length < 4) {
      setState(() {
        _searchError =
            'Enter at least 4 characters (e.g. KA01AB1234 or HM...).';
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _searchResult = null;
    });
    try {
      final res = await ref.read(apiClientProvider).dio.get(
        '/api/tags-qr/search',
        queryParameters: {'q': cleaned},
      );
      if (!mounted) return;
      final data = res.data is Map<String, dynamic>
          ? Map<String, dynamic>.from(res.data as Map<String, dynamic>)
          : <String, dynamic>{};
      setState(() {
        _searchResult = {...data, 'query': cleaned.toUpperCase()};
        _searching = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      setState(() {
        _searching = false;
        _searchError = detail ?? 'Could not search right now.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = 'Vehicle search failed. Please try again.';
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        FirebaseAuth.instance.currentUser != null) {
      _loadTags(silent: true);
    }
  }

  Future<void> _loadDismissedOrderIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('hm_dismissed_sticker_banners') ?? const [];
      if (mounted) {
        setState(() => _dismissedOrderIds = list.toSet());
      }
    } catch (_) {}
  }

  Future<void> _dismissOrderBanner(String orderId) async {
    final next = {..._dismissedOrderIds, orderId};
    setState(() => _dismissedOrderIds = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('hm_dismissed_sticker_banners', next.toList());
    } catch (_) {}
  }

  String _formatOrderBannerTitle(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'QR Sticker Pack';
    final cleaned = raw.replaceAll(RegExp(r'\s*\([0-9A-Z,\s]+\)\s*$', caseSensitive: false), '').trim();
    return cleaned.isNotEmpty ? cleaned : raw.trim();
  }

  Map<String, dynamic>? get _recentStickerOrder {
    final rawOrders = _privacyPlan?['orders'];
    if (rawOrders is! List) return null;
    for (final item in rawOrders) {
      if (item is! Map) continue;
      final o = Map<String, dynamic>.from(item);
      final orderKind = (o['orderKind'] ?? '').toString();
      final category = (o['category'] ?? '').toString().toLowerCase();
      final isSticker = orderKind.startsWith('sticker_') ||
          category == 'physical' ||
          category == 'sticker';
      final pay = (o['paymentStatus'] ?? '').toString().toLowerCase();
      final ful = (o['fulfillmentStatus'] ?? '').toString().toLowerCase();
      final id = (o['id'] ?? '').toString();
      if (isSticker &&
          pay != 'failed' &&
          ful != 'cancelled' &&
          id.isNotEmpty &&
          !_dismissedOrderIds.contains(id)) {
        return o;
      }
    }
    return null;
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
                                          'VEHICLES PROTECTED',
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
                                      style: GoogleFonts.outfit(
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
                                    style: GoogleFonts.outfit(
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
                                                style: GoogleFonts.outfit(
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

  Future<void> _openAddVehicleOrStickerSheet() async {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Material(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Add Vehicle or Link Sticker',
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Choose whether you already hold a physical sticker or want to register a new vehicle.',
                  style: GoogleFonts.outfit(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Material(
                  color: const Color(0xFF10B981).withValues(alpha: 0.09),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: const Color(0xFF10B981).withValues(alpha: 0.38),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _openQrScanner();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Color(0xFF10B981),
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Scan Physical Sticker',
                                  style: GoogleFonts.outfit(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Got a sticker from us, a distributor, or a friend? Scan to add a new vehicle or link/replace on an existing one.',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.8,
                                    height: 1.35,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Material(
                  color: primary.withValues(alpha: 0.10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: primary.withValues(alpha: 0.4),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _openCreateWizard();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: AppTheme.primaryGradient(context),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              Icons.directions_car_outlined,
                              color: theme.colorScheme.onPrimary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Add New Vehicle (Free QR)',
                                  style: GoogleFonts.outfit(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'No sticker in hand yet? Register a car or bike now — print free or link a vinyl sticker later.',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.8,
                                    height: 1.35,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openQrScanner({String? forVehicle}) async {
    final prettyTarget =
        (forVehicle != null && forVehicle.trim().isNotEmpty)
            ? _formatIndianPlate(forVehicle)
            : null;
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _VehicleQrScannerScreen(
          targetVehicleLabel: prettyTarget,
        ),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VehicleTagScanScreen(
          tagCode: code,
          forVehicle: forVehicle,
        ),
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
                      style: GoogleFonts.outfit(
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
                            style: GoogleFonts.outfit(fontSize: 12),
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
                                if (!isIceConfigValid(
                                  showIce: showIce,
                                  name: iceNameCtrl.text,
                                  phone: icePhoneCtrl.text,
                                  driverPhone: phoneCtrl.text,
                                )) {
                                  setSheetState(() {
                                    sheetError = areIcePhonesSame(
                                      phoneCtrl.text,
                                      icePhoneCtrl.text,
                                    )
                                        ? "Emergency (ICE) contact number cannot be the same as this vehicle driver's contact number."
                                        : 'Enter both emergency contact name and a valid 10-digit phone number (or turn off the ICE toggle).';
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
        title: Text(
          (!_loading && user != null && _tags.isEmpty)
              ? 'Vehicle Safety Tag'
              : 'My Vehicle QR',
        ),
        actions: [
          if (user != null && _tags.isNotEmpty) ...[
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              tooltip: 'Scan Vehicle QR',
              onPressed: _openQrScanner,
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded),
              tooltip: 'Add Vehicle / Sticker',
              onPressed: _openAddVehicleOrStickerSheet,
            ),
          ],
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
              child: (!_loading && _tags.isEmpty)
                  ? LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (constraints.maxHeight - 52)
                                .clamp(0.0, double.infinity),
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_searchPanelOpen) ...[
                                    _buildAlertCarPanel(theme, primary),
                                    const SizedBox(height: 16),
                                  ],
                                  if (_recentStickerOrder != null) ...[
                                    _buildStickerOrderBanner(
                                      theme,
                                      _recentStickerOrder!,
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  if (_error != null) ...[
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 14),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.error
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: theme.colorScheme.error
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: Text(
                                        _error!,
                                        style: GoogleFonts.outfit(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                    ),
                                  ],
                                  // Single Focused Web-Style Welcome Card
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.fromLTRB(
                                      24,
                                      28,
                                      24,
                                      24,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(28),
                                      border: Border.all(
                                        color: primary.withValues(alpha: 0.30),
                                      ),
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: theme.brightness ==
                                                Brightness.dark
                                            ? [
                                                const Color(0xFF18181B),
                                                const Color(0xFF09090B),
                                              ]
                                            : [
                                                theme.colorScheme.surface,
                                                theme.colorScheme.surface,
                                              ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: theme.brightness ==
                                                    Brightness.dark
                                                ? 0.45
                                                : 0.08,
                                          ),
                                          blurRadius: 36,
                                          offset: const Offset(0, 14),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        Container(
                                          width: 56,
                                          height: 56,
                                          decoration: BoxDecoration(
                                            color:
                                                primary.withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            border: Border.all(
                                              color: primary.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.directions_car_outlined,
                                            size: 28,
                                            color: primary,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'VEHICLE SAFETY & DRIVER ALERT',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.4,
                                            color: primary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          "Let's protect your first vehicle",
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.5,
                                            height: 1.15,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Takes 30 seconds · Free to set up',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 24),
                                        // Gold Gradient Primary CTA Pill
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(30),
                                            gradient: AppTheme.primaryGradient(
                                              context,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: primary
                                                    .withValues(alpha: 0.28),
                                                blurRadius: 22,
                                                offset: const Offset(0, 8),
                                              ),
                                            ],
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(30),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                              onTap: _openCreateWizard,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                  vertical: 14.5,
                                                ),
                                                child: Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      Icons.add_rounded,
                                                      size: 19,
                                                      color: theme.colorScheme
                                                          .onPrimary,
                                                    ),
                                                    const SizedBox(width: 7),
                                                    Text(
                                                      'Add My Car / Bike',
                                                      style: GoogleFonts.outfit(
                                                        fontSize: 14.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: theme.colorScheme
                                                            .onPrimary,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 7),
                                                    Icon(
                                                      Icons
                                                          .arrow_forward_rounded,
                                                      size: 16,
                                                      color: theme.colorScheme
                                                          .onPrimary,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        // Secondary Clean Pill CTA
                                        SizedBox(
                                          width: double.infinity,
                                          child: OutlinedButton.icon(
                                            onPressed: _openQrScanner,
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor: theme
                                                  .colorScheme.onSurface
                                                  .withValues(alpha: 0.04),
                                              foregroundColor:
                                                  theme.colorScheme.onSurface,
                                              side: BorderSide(
                                                color: theme.dividerColor,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 18,
                                                vertical: 14,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(30),
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.qr_code_2_rounded,
                                              size: 18,
                                              color: Color(0xFF34D399),
                                            ),
                                            label: Text(
                                              'I Already Have a Sticker (Scan QR)',
                                              style: GoogleFonts.outfit(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'After setup, print free at home or link a waterproof vinyl sticker anytime.',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.outfit(
                                            fontSize: 11.5,
                                            height: 1.45,
                                            color: theme
                                                .colorScheme.onSurfaceVariant
                                                .withValues(alpha: 0.78),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  // Quiet 1-Line Secondary Links (matching Web)
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 12,
                                    runSpacing: 6,
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: _openShieldManagerSheet,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            'Privacy Shield Status',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '·',
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: () => setState(() {
                                          _searchPanelOpen = !_searchPanelOpen;
                                        }),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            'Alert another car',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '·',
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: _openActivityHistorySheet,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            'Call & Alert Log',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : _buildReturningDashboard(theme, primary),
            ),
    );
  }

  Widget _buildReturningDashboard(ThemeData theme, Color primary) {
    final isDark = theme.brightness == Brightness.dark;
    final assignedTags = _tags
        .where(
          (tag) =>
              (tag['isAssigned'] as bool? ?? true) &&
              ((tag['vehicleNumber'] ?? '') as String).isNotEmpty,
        )
        .toList();
    final unassignedTags = _tags
        .where(
          (tag) =>
              tag['isAssigned'] == false ||
              ((tag['vehicleNumber'] ?? '') as String).isEmpty,
        )
        .toList();
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final t in assignedTags) {
      final key =
          ((t['vehicleNumber'] ?? t['tagCode'] ?? '') as String).trim().toUpperCase();
      groups.putIfAbsent(key, () => []).add(t);
    }
    final allAlerts = _allActivityItems();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 44),
      children: [
        // Top Header Action Row (exact Web layout: Alert Car + Add Vehicle / Sticker)
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _searchPanelOpen = !_searchPanelOpen;
              }),
              style: OutlinedButton.styleFrom(
                backgroundColor: _searchPanelOpen
                    ? primary.withValues(alpha: 0.14)
                    : theme.colorScheme.surface,
                foregroundColor: _searchPanelOpen
                    ? primary
                    : theme.colorScheme.onSurface,
                side: BorderSide(
                  color: _searchPanelOpen
                      ? primary.withValues(alpha: 0.6)
                      : theme.dividerColor,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              icon: Icon(Icons.search_rounded, size: 16, color: primary),
              label: Text(
                'Alert Car',
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: AppTheme.primaryGradient(context),
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(30),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _openAddVehicleOrStickerSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11.5,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 17,
                            color: theme.colorScheme.onPrimary,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Add Vehicle / Sticker',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

        if (_searchPanelOpen) ...[
          const SizedBox(height: 12),
          _buildAlertCarPanel(theme, primary),
        ],

        if (_recentStickerOrder != null) ...[
          const SizedBox(height: 12),
          _buildStickerOrderBanner(theme, _recentStickerOrder!),
        ],

        const SizedBox(height: 14),
        // Web-Style Privacy Shield & Vehicles Summary Bar (Option A Store-Safe)
        _buildSummaryCard(
          theme: theme,
          primary: primary,
          isDark: isDark,
          vehicleGroupCount: groups.length,
          activityCount: allAlerts.length,
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.colorScheme.error.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              _error!,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],

        const SizedBox(height: 18),
        if (_loading)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: CircularProgressIndicator(color: primary),
            ),
          )
        else ...[
          // 3-Tab Switcher matching Web
          _buildTabBar(
            theme: theme,
            primary: primary,
            vehicleCount: groups.length,
            alertCount: allAlerts.length,
            unassignedCount: unassignedTags.length,
          ),
          const SizedBox(height: 16),

          if (_activeTab == 'vehicles') ...[
            if (groups.isEmpty)
              _buildEmptyTabCard(
                theme: theme,
                primary: primary,
                icon: Icons.directions_car_outlined,
                title: 'No Assigned Vehicles',
                subtitle:
                    'Add a vehicle or reassign one of your unassigned stickers to get started.',
                ctaLabel: 'Add Vehicle / Sticker',
                onCta: _openAddVehicleOrStickerSheet,
              )
            else
              ...groups.entries.toList().asMap().entries.map((indexed) {
                return _buildVehicleCard(
                  theme: theme,
                  primary: primary,
                  isDark: isDark,
                  groupIdx: indexed.key,
                  groupKey: indexed.value.key,
                  qrs: indexed.value.value,
                );
              }),
          ] else if (_activeTab == 'alerts') ...[
            _buildAlertsInboxTab(theme, primary, allAlerts),
          ] else ...[
            _buildUnassignedTab(theme, primary, unassignedTags),
          ],
        ],
      ],
    );
  }

  Widget _buildAlertCarPanel(ThemeData theme, Color primary) {
    final isDark = theme.brightness == Brightness.dark;
    final found = _searchResult?['found'] == true;
    final foundCode = (_searchResult?['tagCode'] as String?)?.trim() ?? '';
    final foundLabel =
        (_searchResult?['vehicleLabel'] as String?)?.trim().isNotEmpty == true
            ? (_searchResult!['vehicleLabel'] as String).trim()
            : ((_searchResult?['query'] as String?) ?? 'Vehicle');

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141417) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: primary.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  "Alert someone else's parked vehicle (by plate or QR)",
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _searchPanelOpen = false),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _searchVehicle(),
                  onChanged: (_) {
                    if (_searchError != null) {
                      setState(() => _searchError = null);
                    }
                  },
                  style: GoogleFonts.robotoMono(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Plate (KA01AB1234) or HM code',
                    hintStyle: GoogleFonts.outfit(
                      fontSize: 12.5,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.7),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF09090B)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.04),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: theme.dividerColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: primary, width: 1.2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _searching ? null : _searchVehicle,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: _searching
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onPrimary,
                        ),
                      )
                    : Text(
                        'Find',
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openQrScanner,
              style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                backgroundColor: primary.withValues(alpha: 0.08),
                side: BorderSide(color: primary.withValues(alpha: 0.35)),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
              label: Text(
                'Scan Vehicle QR Instead',
                style: GoogleFonts.outfit(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (_searchError != null) ...[
            const SizedBox(height: 8),
            Text(
              _searchError!,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFFBBF24),
              ),
            ),
          ],
          if (_searchResult != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF09090B)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.dividerColor),
              ),
              child: found && foundCode.isNotEmpty
                  ? Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                foundLabel,
                                style: GoogleFonts.outfit(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Tag $foundCode · Ready to alert',
                                style: GoogleFonts.outfit(
                                  fontSize: 11.5,
                                  color: primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    VehicleTagScanScreen(tagCode: foundCode),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                          ),
                          child: Text(
                            'Alert Owner',
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'No Healing Milestones tag found for "${_searchResult!['query']}".',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required ThemeData theme,
    required Color primary,
    required bool isDark,
    required int vehicleGroupCount,
    required int activityCount,
  }) {
    final usedVehicles =
        (_privacyPlan?['usedQrSlots'] as num?)?.toInt() ?? vehicleGroupCount;
    final maxVehicles = (_privacyPlan?['maxQrSlots'] as num?)?.toInt() ?? 2;
    final freeLeft = maxVehicles - usedVehicles;
    final callsLeft =
        (_privacyPlan?['totalCallsRemaining'] as num?)?.toInt() ?? 0;
    final threshold = vehicleGroupCount > 2 ? vehicleGroupCount : 2;
    final isLowCalls = _hasPrivacyShield && callsLeft < threshold;
    final callerNum =
        ((_privacyPlan?['maskedCallerNumber'] as String?) ?? '').trim();
    final callerVcard =
        ((_privacyPlan?['callerVcardUrl'] as String?) ?? '').trim();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101013) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: primary.withValues(alpha: 0.26)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.06),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: Plan Identity + Store-Safe Actions (matching Web)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  primary.withValues(alpha: isDark ? 0.13 : 0.09),
                  primary.withValues(alpha: isDark ? 0.04 : 0.02),
                  Colors.transparent,
                ],
              ),
              border: Border(
                bottom: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: _openShieldManagerSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          gradient: _hasPrivacyShield
                              ? AppTheme.primaryGradient(context)
                              : null,
                          color: _hasPrivacyShield
                              ? null
                              : (isDark
                                  ? const Color(0xFF18181B)
                                  : theme.colorScheme.onSurface
                                      .withValues(alpha: 0.06)),
                          border: _hasPrivacyShield
                              ? null
                              : Border.all(color: theme.dividerColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _hasPrivacyShield
                                  ? Icons.verified_user_rounded
                                  : Icons.shield_outlined,
                              size: 14,
                              color: _hasPrivacyShield
                                  ? theme.colorScheme.onPrimary
                                  : primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _hasPrivacyShield ? _planDisplayName : 'Free Mode',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _hasPrivacyShield
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_hasPrivacyShield)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Phone Hidden · Lifetime Privacy',
                            style: GoogleFonts.outfit(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF34D399),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        'Real phone # visible on scan',
                        style: GoogleFonts.outfit(
                          fontSize: 11.2,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openShieldManagerSheet,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: primary.withValues(alpha: 0.11),
                          foregroundColor: primary,
                          side: BorderSide(
                            color: primary.withValues(alpha: 0.36),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        icon: const Icon(Icons.shield_outlined, size: 15),
                        label: Text(
                          'Shield & Calls',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openActivityHistorySheet,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: theme.colorScheme.onSurface
                              .withValues(alpha: 0.04),
                          foregroundColor: theme.colorScheme.onSurface,
                          side: BorderSide(color: theme.dividerColor),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        icon: Icon(
                          Icons.history_rounded,
                          size: 15,
                          color: primary,
                        ),
                        label: Text(
                          activityCount > 0
                              ? 'Call Log ($activityCount)'
                              : 'Call Log',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Row 2: Clean De-Jargoned 2-Section Stat Strip
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.75),
                    ),
                  ),
                  child: Column(
                    children: [
                      // Stat 1: Private Masked Calls
                      InkWell(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(18),
                        ),
                        onTap: _openShieldManagerSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'PRIVATE MASKED CALLS',
                                      style: GoogleFonts.outfit(
                                        fontSize: 9.8,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (_hasPrivacyShield) ...[
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        children: [
                                          Text(
                                            '$callsLeft',
                                            style: GoogleFonts.outfit(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w900,
                                              height: 1.0,
                                              color: primary,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'left',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Unanswered = Free · Never expires',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11,
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ] else ...[
                                      Row(
                                        children: [
                                          Text(
                                            'Off',
                                            style: GoogleFonts.outfit(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Phone # shown on scan',
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.outfit(
                                                fontSize: 11.8,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Manage Privacy Shield on healingmilestones.in/tag',
                                        style: GoogleFonts.outfit(
                                          fontSize: 10.8,
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: primary.withValues(alpha: 0.30),
                                  ),
                                ),
                                child: Text(
                                  _hasPrivacyShield ? 'Manage' : 'Details',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: theme.dividerColor.withValues(alpha: 0.65),
                      ),
                      // Stat 2: Vehicles Protected
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'VEHICLES PROTECTED',
                                    style: GoogleFonts.outfit(
                                      fontSize: 9.8,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        '$usedVehicles',
                                        style: GoogleFonts.outfit(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          height: 1.0,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'of $maxVehicles',
                                        style: GoogleFonts.outfit(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '· 2 QRs each',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11,
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.8),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  if (freeLeft > 0)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: _openCreateWizard,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 1,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'Room for $freeLeft more ${freeLeft == 1 ? 'vehicle' : 'vehicles'} — Add now',
                                              style: GoogleFonts.outfit(
                                                fontSize: 11.2,
                                                fontWeight: FontWeight.w700,
                                                color: primary,
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 12,
                                              color: primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else
                                    Text(
                                      'Limit reached · Manage on healingmilestones.in/tag',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        color: theme
                                            .colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.8),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Safe Caller ID Contact Card (only when Privacy Shield active)
                if (_hasPrivacyShield && callerNum.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SafeCallerContactCard(
                    key: ValueKey('safe_caller_$_callerCardExpanded'),
                    callerNumber: callerNum,
                    vcardUrl: callerVcard.isNotEmpty
                        ? callerVcard
                        : kDefaultCallerVcardUrl,
                    collapsible: true,
                    initiallyExpanded: _callerCardExpanded,
                  ),
                ],

                // Low Masked Calls Warning Banner (Option A Store-Safe)
                if (isLowCalls) ...[
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final isZero = callsLeft == 0;
                      final alertColor = isZero
                          ? theme.colorScheme.error
                          : const Color(0xFFF59E0B);
                      return Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: alertColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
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
                              size: 17,
                              color: alertColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isZero
                                    ? '0 masked calls left. Manage on healingmilestones.in/tag or switch a vehicle to Direct Mode.'
                                    : 'Low masked calls ($callsLeft left). Manage on healingmilestones.in/tag.',
                                style: GoogleFonts.outfit(
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w600,
                                  height: 1.38,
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar({
    required ThemeData theme,
    required Color primary,
    required int vehicleCount,
    required int alertCount,
    required int unassignedCount,
  }) {
    Widget tabPill(String id, String label, {IconData? icon}) {
      final active = _activeTab == id;
      return InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _activeTab = id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
          decoration: BoxDecoration(
            color: active ? primary : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: active ? primary : theme.dividerColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: active
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: active
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.7)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            tabPill('vehicles', 'My Vehicles ($vehicleCount)'),
            const SizedBox(width: 8),
            tabPill(
              'alerts',
              'Alerts Inbox ($alertCount)',
              icon: Icons.notifications_none_rounded,
            ),
            const SizedBox(width: 8),
            tabPill('unassigned', 'Unassigned Stickers ($unassignedCount)'),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleCard({
    required ThemeData theme,
    required Color primary,
    required bool isDark,
    required int groupIdx,
    required String groupKey,
    required List<Map<String, dynamic>> qrs,
  }) {
    final cardAccents = <Color>[
      primary,
      const Color(0xFF10B981),
      const Color(0xFF38BDF8),
      const Color(0xFFF59E0B),
    ];
    final accentColor = cardAccents[groupIdx % cardAccents.length];
    final tag = qrs.first;
    final code = (tag['tagCode'] ?? '') as String;
    final vehicleNumber = (tag['vehicleNumber'] ?? '') as String;
    final label = (tag['vehicleLabel'] ?? '') as String;
    final phone = (tag['whatsappNumber'] ?? '') as String;
    final formattedPlate =
        vehicleNumber.isNotEmpty ? _formatIndianPlate(vehicleNumber) : '';
    final displayTitle = label.isNotEmpty
        ? label
        : (formattedPlate.isNotEmpty ? formattedPlate : code);
    final isActive = qrs.any((q) => (q['isActive'] as bool?) ?? true);
    final dndActive = qrs.any((q) => (q['dndActive'] as bool?) ?? false);
    final dndUntil = qrs
        .map((q) => q['dndUntil'] as String?)
        .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
    final showPhone = (tag['showPhone'] as bool?) ?? false;
    final missingIce = tag['showIce'] != true ||
        ((tag['iceContactPhone'] as String?)?.trim().isEmpty ?? true);
    final allCodes = qrs
        .map((q) => (q['tagCode'] ?? '') as String)
        .where((c) => c.isNotEmpty)
        .toList();
    final allAlerts = qrs
        .expand((q) => (q['alerts'] as List<dynamic>? ?? const []))
        .toList();
    final isAlertsOpen = _expandedAlerts.contains(groupKey);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141417) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(
            alpha: isDark ? 0.14 : 0.11,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.07),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3.5,
              child: ColoredBox(color: accentColor),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 3.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Shaded Vehicle Header Band (matching Web)
                  Container(
                    padding: const EdgeInsets.fromLTRB(15, 14, 15, 13),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          accentColor.withValues(alpha: isDark ? 0.13 : 0.09),
                          accentColor.withValues(alpha: isDark ? 0.03 : 0.02),
                          Colors.transparent,
                        ],
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              margin: const EdgeInsets.only(top: 1),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: accentColor.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Icon(
                                Icons.directions_car_outlined,
                                size: 18,
                                color: accentColor,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        displayTitle,
                                        style: GoogleFonts.outfit(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: qrs.length >= 2
                                              ? primary.withValues(alpha: 0.16)
                                              : theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.08),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          '${qrs.length}/2 QRs',
                                          style: GoogleFonts.outfit(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: qrs.length >= 2
                                                ? primary
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (formattedPlate.isNotEmpty ||
                                      phone.isNotEmpty) ...[
                                    const SizedBox(height: 7),
                                    Wrap(
                                      spacing: 9,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (formattedPlate.isNotEmpty)
                                          Container(
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? const Color(0xFF09090B)
                                                  : theme.colorScheme.surface,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: theme
                                                    .colorScheme.onSurface
                                                    .withValues(alpha: 0.20),
                                              ),
                                            ),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5.5,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFF0EA5E9,
                                                      ).withValues(
                                                        alpha: isDark
                                                            ? 0.22
                                                            : 0.14,
                                                      ),
                                                      border: Border(
                                                        right: BorderSide(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurface
                                                              .withValues(
                                                            alpha: 0.16,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'IND',
                                                      style: GoogleFonts.outfit(
                                                        fontSize: 8,
                                                        fontWeight:
                                                            FontWeight.w900,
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
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    child: Text(
                                                      formattedPlate,
                                                      style: GoogleFonts
                                                          .robotoMono(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.6,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        if (phone.isNotEmpty)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.phone_outlined,
                                                size: 12.5,
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                phone,
                                                style: GoogleFonts.outfit(
                                                  fontSize: 11.8,
                                                  fontWeight: FontWeight.w600,
                                                  color: theme.colorScheme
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
                          ],
                        ),

                        // Compact Web-Style Control Pills Row right in Header
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _controlPill(
                              theme: theme,
                              icon: !showPhone
                                  ? Icons.shield_outlined
                                  : Icons.phone_outlined,
                              label: !showPhone
                                  ? 'Privacy Shield ON'
                                  : 'Privacy Shield OFF',
                              active: !showPhone,
                              activeColor: primary,
                              onTap: () {
                                final turnOn = showPhone;
                                if (turnOn && !_hasPrivacyShield) {
                                  _showPrivacyShieldInfoSheet();
                                  return;
                                }
                                _patchVehicleTags(
                                  allCodes,
                                  {'showPhone': !turnOn},
                                );
                              },
                            ),
                            _controlPill(
                              theme: theme,
                              icon: Icons.bedtime_outlined,
                              label: dndActive
                                  ? 'DND · until ${_formatDndUntil(dndUntil)}'
                                  : 'DND',
                              active: dndActive,
                              activeColor: const Color(0xFF818CF8),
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
                            _controlPill(
                              theme: theme,
                              icon: isActive
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.pause_circle_outline_rounded,
                              label: isActive ? 'Active' : 'Paused',
                              active: isActive,
                              activeColor: const Color(0xFF10B981),
                              onTap: () => _patchVehicleTags(
                                allCodes,
                                {'isActive': !isActive},
                              ),
                            ),
                            if (missingIce)
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => _openEditSheet(tag, focusIce: true),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.error
                                        .withValues(alpha: 0.11),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: theme.colorScheme.error
                                          .withValues(alpha: 0.38),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.medical_services_outlined,
                                        size: 13,
                                        color: theme.colorScheme.error,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '+ Add ICE',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => _openEditSheet(tag),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF09090B)
                                      : theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: theme.dividerColor),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      size: 13,
                                      color: primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Edit',
                                      style: GoogleFonts.outfit(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Card Body: Linked QR Tiles + Dashed 2nd Slot + Collapsible Alerts
                  Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...List.generate(qrs.length, (idx) {
                          final q = qrs[idx];
                          final qCode = (q['tagCode'] ?? '') as String;
                          final qUrl = 'https://healingmilestones.in/tag/$qCode';
                          return Container(
                            margin: EdgeInsets.only(
                              bottom: idx < qrs.length - 1 ? 10 : 0,
                            ),
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF09090B).withValues(alpha: 0.78)
                                  : theme.colorScheme.onSurface
                                      .withValues(alpha: 0.03),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: theme.dividerColor),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            VehicleTagScanScreen(tagCode: qCode),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: QrImageView(
                                      data: qUrl,
                                      size: 58,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'QR ${idx + 1}: $qCode',
                                        style: GoogleFonts.robotoMono(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: primary,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          _qrActionPill(
                                            theme: theme,
                                            icon: Icons.open_in_new_rounded,
                                            label: 'Preview',
                                            accentBg:
                                                primary.withValues(alpha: 0.14),
                                            fg: primary,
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
                                          ),
                                          _qrActionPill(
                                            theme: theme,
                                            icon: Icons.share_rounded,
                                            label: 'Share',
                                            fg: theme.colorScheme.onSurface,
                                            onTap: () async {
                                              await SharePlus.instance.share(
                                                ShareParams(
                                                  text:
                                                      'My Healing Milestones Vehicle Safety Tag ($displayTitle): $qUrl',
                                                  subject:
                                                      'Vehicle Safety QR · $displayTitle',
                                                ),
                                              );
                                            },
                                          ),
                                          _qrActionPill(
                                            theme: theme,
                                            icon: Icons.link_off_rounded,
                                            label: 'Unlink',
                                            fg: theme
                                                .colorScheme.onSurfaceVariant,
                                            onTap: () =>
                                                _releaseTag(qCode, displayTitle),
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

                        // Subtle Dashed 2nd Slot on 1/2 QRs Vehicle Cards
                        if (qrs.length == 1) ...[
                          const SizedBox(height: 10),
                          _DashedRoundedCard(
                            borderColor: theme.dividerColor
                                .withValues(alpha: 0.9),
                            backgroundColor: isDark
                                ? const Color(0xFF09090B).withValues(alpha: 0.45)
                                : theme.colorScheme.onSurface
                                    .withValues(alpha: 0.02),
                            onTap: () => _openQrScanner(
                              forVehicle: vehicleNumber,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.28),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.qr_code_scanner_rounded,
                                    color: primary,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Link / Replace Physical Sticker',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12.8,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Got a physical sticker? Scan to add as 2nd QR (front/rear) or replace QR 1.',
                                        style: GoogleFonts.outfit(
                                          fontSize: 11.2,
                                          height: 1.35,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Collapsible Recent Alerts Row (matching Web)
                        const SizedBox(height: 13),
                        Divider(
                          height: 1,
                          color: theme.dividerColor.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() {
                              if (isAlertsOpen) {
                                _expandedAlerts.remove(groupKey);
                              } else {
                                _expandedAlerts.add(groupKey);
                              }
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 15,
                                  color: primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Recent Alerts (${allAlerts.length})',
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  isAlertsOpen ? 'Hide' : 'Show',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                AnimatedRotation(
                                  turns: isAlertsOpen ? 0.5 : 0.0,
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 17,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: isAlertsOpen
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: allAlerts.isEmpty
                                      ? Text(
                                          'No alerts yet for this vehicle.',
                                          style: GoogleFonts.outfit(
                                            fontSize: 12,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        )
                                      : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: allAlerts.take(10).map((a) {
                                            final m = a as Map<String, dynamic>;
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 6,
                                              ),
                                              child: Text(
                                                '• ${m['reasonLabel'] ?? m['reason']}${m['message'] != null ? ' — "${m['message']}"' : ''}',
                                                style: GoogleFonts.outfit(
                                                  fontSize: 12,
                                                  height: 1.4,
                                                  color: theme.colorScheme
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
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qrActionPill({
    required ThemeData theme,
    required IconData icon,
    required String label,
    Color? accentBg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 5),
        decoration: BoxDecoration(
          color: accentBg ?? Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: accentBg == null
              ? Border.all(color: theme.dividerColor)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12.5, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertsInboxTab(
    ThemeData theme,
    Color primary,
    List<Map<String, dynamic>> allAlerts,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    if (allAlerts.isEmpty) {
      return _buildEmptyTabCard(
        theme: theme,
        primary: primary,
        icon: Icons.notifications_none_rounded,
        title: 'No Alerts Yet',
        subtitle:
            'When someone scans one of your vehicle QRs to alert or call you, it will show up here.',
      );
    }

    return Column(
      children: allAlerts.take(50).map((item) {
        final isCall = item['isCall'] == true;
        final code = (item['tagCode'] ?? '') as String;
        final vNum = (item['vehicleNumber'] ?? '') as String;
        final vLabel = (item['vehicleLabel'] ?? '') as String;
        final title = vLabel.isNotEmpty
            ? vLabel
            : (vNum.isNotEmpty ? _formatIndianPlate(vNum) : code);
        final reason =
            (item['reasonLabel'] ?? item['reason'] ?? 'Scan Alert').toString();
        final message = (item['message'] as String?)?.trim() ?? '';
        final ts = _formatActivityTimestamp(item['createdAt'] as String?);

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141417) : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.dividerColor),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: code.isNotEmpty
                ? () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => VehicleTagScanScreen(tagCode: code),
                      ),
                    );
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: (isCall ? const Color(0xFF10B981) : primary)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isCall
                          ? Icons.phone_in_talk_rounded
                          : Icons.notifications_active_outlined,
                      size: 18,
                      color: isCall ? const Color(0xFF10B981) : primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: GoogleFonts.outfit(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (ts.isNotEmpty)
                              Text(
                                ts,
                                style: GoogleFonts.outfit(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          reason,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isCall ? const Color(0xFF10B981) : primary,
                          ),
                        ),
                        if (message.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            message,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              height: 1.38,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildUnassignedTab(
    ThemeData theme,
    Color primary,
    List<Map<String, dynamic>> unassignedTags,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    if (unassignedTags.isEmpty) {
      return _buildEmptyTabCard(
        theme: theme,
        primary: primary,
        icon: Icons.qr_code_2_rounded,
        title: 'No Unassigned Stickers',
        subtitle:
            'If you unlink a sticker from a vehicle, it stays owned by your account here so you can reassign it anytime.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'Still owned by your account — reassign any sticker to a vehicle anytime.',
            style: GoogleFonts.outfit(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ...unassignedTags.map((tag) {
          final code = (tag['tagCode'] ?? '') as String;
          final url = 'https://healingmilestones.in/tag/$code';
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141417) : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: primary.withValues(alpha: 0.30)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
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
                        style: GoogleFonts.robotoMono(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Unassigned · Ready to reuse',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () => _openEditSheet(tag),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: Text(
                    'Reassign',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete unassigned QR',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () => _deleteUnassignedTag(code),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildEmptyTabCard({
    required ThemeData theme,
    required Color primary,
    required IconData icon,
    required String title,
    required String subtitle,
    String? ctaLabel,
    VoidCallback? onCta,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141417) : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          Icon(icon, size: 38, color: primary.withValues(alpha: 0.85)),
          const SizedBox(height: 10),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 12.5,
              height: 1.45,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (ctaLabel != null && onCta != null) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onCta,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: theme.colorScheme.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: Text(
                ctaLabel,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStickerOrderBanner(
    ThemeData theme,
    Map<String, dynamic> order,
  ) {
    final orderId = (order['id'] ?? '').toString();
    final label = _formatOrderBannerTitle(order['label'] as String?);
    const emerald = Color(0xFF10B981);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: emerald.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: emerald.withValues(alpha: 0.36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.local_shipping_outlined,
                  size: 18,
                  color: emerald,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Physical Sticker Ordered ($label)',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: emerald,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Received it? Scan the sticker to attach it to your vehicle (keep both QRs or replace your temporary QR in 1 tap).',
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        height: 1.38,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onPressed: () => _dismissOrderBanner(orderId),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openQrScanner,
              style: ElevatedButton.styleFrom(
                backgroundColor: emerald,
                foregroundColor: Colors.black,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
              label: Text(
                'Scan to Link Sticker',
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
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

class _DashedRoundedCard extends StatelessWidget {
  final Color borderColor;
  final Color backgroundColor;
  final VoidCallback onTap;
  final Widget child;

  const _DashedRoundedCard({
    required this.borderColor,
    required this.backgroundColor,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRRectPainter(color: borderColor, radius: 18),
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRRectPainter({
    required this.color,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );

    const dashLen = 6.0;
    const gapLen = 4.5;
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final end = (dist + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _VehicleQrScannerScreen extends StatefulWidget {
  final String? targetVehicleLabel;

  const _VehicleQrScannerScreen({this.targetVehicleLabel});

  @override
  State<_VehicleQrScannerScreen> createState() =>
      _VehicleQrScannerScreenState();
}

class _VehicleQrScannerScreenState extends State<_VehicleQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;
  String? _invalidNotice;
  DateTime? _lastNoticeAt;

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
        if (RegExp(r'^HM[A-Z0-9]{3,20}$').hasMatch(candidate)) {
          return candidate;
        }
      }
    }
    final upper = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (RegExp(r'^HM[A-Z0-9]{3,20}$').hasMatch(upper)) {
      return upper;
    }
    return null;
  }

  Future<void> _openManualCodeDialog() async {
    final ctrl = TextEditingController();
    String? dialogErr;
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Enter Sticker Code',
            style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Type the code printed below your sticker QR (starts with HM).',
                style: GoogleFonts.outfit(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: 'e.g. HM8492AB',
                  errorText: dialogErr,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final clean = _extractTagCode(ctrl.text);
                if (clean == null) {
                  setDialogState(
                    () => dialogErr = 'Enter a valid code starting with HM.',
                  );
                  return;
                }
                Navigator.pop(ctx, clean);
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (entered != null && entered.isNotEmpty && mounted) {
      _handled = true;
      Navigator.of(context).pop(entered);
    }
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Scan Vehicle QR',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
            if (widget.targetVehicleLabel != null)
              Text(
                'Linking to ${widget.targetVehicleLabel}',
                style: GoogleFonts.outfit(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: primary,
                ),
              ),
          ],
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
                if (val == null || val.trim().isEmpty) continue;
                final code = _extractTagCode(val);
                if (code != null) {
                  _handled = true;
                  Navigator.of(context).pop(code);
                  return;
                }
                final now = DateTime.now();
                if (_lastNoticeAt == null ||
                    now.difference(_lastNoticeAt!).inMilliseconds > 2200) {
                  _lastNoticeAt = now;
                  if (mounted) {
                    setState(() {
                      _invalidNotice =
                          'Not a Healing Milestones vehicle sticker QR. Scan the QR printed on your sticker.';
                    });
                  }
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
          if (_invalidNotice != null)
            Positioned(
              left: 24,
              right: 24,
              top: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _invalidNotice!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 36,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: primary.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    'Point your camera at a Healing Milestones Vehicle Safety QR sticker to activate, link, or alert the owner.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _openManualCodeDialog,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black.withValues(alpha: 0.68),
                    side: BorderSide(color: primary.withValues(alpha: 0.65)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  icon: Icon(Icons.keyboard_rounded, size: 17, color: primary),
                  label: Text(
                    'Enter HM Code Manually',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
