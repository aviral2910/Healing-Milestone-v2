import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/network/api_client.dart';
import 'create_vehicle_tag_screen.dart';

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
    if (!_hasPrivacyShield) return 'Free Direct Mode';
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

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  Future<void> _loadTags() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _tags = [];
        _privacyPlan = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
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
      if (!mounted) return;
      setState(() {
        _tags = raw is List
            ? raw.whereType<Map<String, dynamic>>().toList()
            : [];
        _privacyPlan =
            planRaw is Map<String, dynamic> ? planRaw : _privacyPlan;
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
      await _loadTags();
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
      await ref.read(apiClientProvider).dio.delete('/api/tags-qr/$code');
      await _loadTags();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not delete QR. Please try again.');
      }
    }
  }

  Future<void> _openCreateWizard() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CreateVehicleTagScreen(),
      ),
    );
    if (created == true) {
      await _loadTags();
    }
  }

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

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
      await _loadTags();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not release sticker. Please try again.');
      }
    }
  }

  Future<void> _openEditSheet(Map<String, dynamic> tag) async {
    final code = (tag['tagCode'] ?? '') as String;
    final vehicleNumCtrl = TextEditingController(
      text: (tag['vehicleNumber'] ?? '') as String,
    );
    final labelCtrl =
        TextEditingController(text: (tag['vehicleLabel'] ?? '') as String);
    final phoneCtrl =
        TextEditingController(text: (tag['whatsappNumber'] ?? '') as String);
    bool privacyMode = !((tag['showPhone'] as bool?) ?? false);
    bool saving = false;
    String? sheetError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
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
              Text(
                ((tag['vehicleNumber'] ?? '') as String).isEmpty
                    ? 'Reassign Sticker ($code)'
                    : 'Edit Tag ($code)',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: vehicleNumCtrl,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) {
                  if (sheetError != null) {
                    setSheetState(() => sheetError = null);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Vehicle Number *',
                  hintText: 'e.g. KA01AB1234',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nickname / Vehicle Name (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (sheetError != null) {
                    setSheetState(() => sheetError = null);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'WhatsApp / Phone Number *',
                  border: OutlineInputBorder(),
                ),
              ),
              if (sheetError != null) ...[
                const SizedBox(height: 8),
                Text(
                  sheetError!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Privacy via Healing Milestones'),
                subtitle: const Text('Hide my actual number from scanners'),
                value: privacyMode,
                onChanged: (v) => setSheetState(() => privacyMode = v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final normalized =
                              _normalizeVehicleNumber(vehicleNumCtrl.text);
                          if (!_vehicleNumberRe.hasMatch(normalized)) {
                            setSheetState(() {
                              sheetError =
                                  'Enter a valid vehicle number (e.g. KA01AB1234).';
                            });
                            return;
                          }
                          final phoneDigits =
                              phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                          if (phoneDigits.length < 10) {
                            setSheetState(() {
                              sheetError =
                                  'Enter a valid 10-digit WhatsApp / phone number.';
                            });
                            return;
                          }
                          final isReassign =
                              ((tag['vehicleNumber'] ?? '') as String).isEmpty;
                          setSheetState(() => saving = true);
                          try {
                            await ref.read(apiClientProvider).dio.patch(
                              '/api/tags-qr/$code',
                              data: {
                                'vehicleNumber': normalized,
                                'vehicleLabel': labelCtrl.text.trim(),
                                'whatsappNumber': phoneCtrl.text.trim(),
                                'showPhone': !privacyMode,
                                if (isReassign) 'isActive': true,
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _loadTags();
                          } catch (_) {
                            setSheetState(() {
                              saving = false;
                              sheetError = 'Could not update tag.';
                            });
                          }
                        },
                  child: const Text('Save Changes'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _patchTag(String tagCode, Map<String, dynamic> data) async {
    try {
      await ref
          .read(apiClientProvider)
          .dio
          .patch('/api/tags-qr/$tagCode', data: data);
      await _loadTags();
    } catch (_) {}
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
              onRefresh: _loadTags,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  if (_privacyPlan != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  gradient: _hasPrivacyShield
                                      ? const LinearGradient(
                                          colors: [
                                            Color(0xFFD4AF37),
                                            Color(0xFFF3D878),
                                            Color(0xFFC89B2B),
                                          ],
                                        )
                                      : null,
                                  color: _hasPrivacyShield
                                      ? null
                                      : theme.dividerColor.withValues(alpha: 0.3),
                                ),
                                child: Text(
                                  _planDisplayName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _hasPrivacyShield
                                        ? Colors.black
                                        : theme.textTheme.bodyMedium?.color,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_hasPrivacyShield)
                                Text(
                                  'Lifetime Privacy',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.greenAccent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Vehicle Slots: ${_privacyPlan?['usedQrSlots'] ?? 0} / ${_privacyPlan?['maxQrSlots'] ?? 2}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (_hasPrivacyShield)
                                Text(
                                  'Masked Calls: ${_privacyPlan?['totalCallsRemaining'] ?? 0}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: const Color(0xFFD4AF37),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openCreateWizard,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Vehicle / Family Tag'),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_tags.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No vehicle tags yet. Tap "Generate New Tag" above to create your first tag.',
                          style: theme.textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else ...[
                    ..._tags
                        .where(
                          (tag) =>
                              (tag['isAssigned'] as bool? ?? true) &&
                              ((tag['vehicleNumber'] ?? '') as String)
                                  .isNotEmpty,
                        )
                        .map((tag) {
                      final code = (tag['tagCode'] ?? '') as String;
                      final vehicleNumber =
                          (tag['vehicleNumber'] ?? '') as String;
                      final label = (tag['vehicleLabel'] ?? '') as String;
                      final displayTitle = vehicleNumber.isNotEmpty
                          ? vehicleNumber
                          : (label.isNotEmpty ? label : code);
                      final isActive = (tag['isActive'] as bool?) ?? true;
                      final dndActive = (tag['dndActive'] as bool?) ?? false;
                      final dndUntil = tag['dndUntil'] as String?;
                      final showPhone = (tag['showPhone'] as bool?) ?? false;
                      final alerts =
                          (tag['alerts'] as List<dynamic>? ?? const []);
                      final url = 'https://healingmilestones.in/tag/$code';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: theme.dividerColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: QrImageView(data: url, size: 84),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  displayTitle,
                                                  style: theme
                                                      .textTheme.titleMedium,
                                                ),
                                                if (vehicleNumber.isNotEmpty &&
                                                    label.isNotEmpty)
                                                  Container(
                                                    margin: const EdgeInsets.only(
                                                      top: 4,
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        20,
                                                      ),
                                                      gradient: LinearGradient(
                                                        colors: [
                                                          const Color(0xFFD4AF37)
                                                              .withValues(
                                                            alpha: 0.22,
                                                          ),
                                                          const Color(0xFFF3D878)
                                                              .withValues(
                                                            alpha: 0.14,
                                                          ),
                                                        ],
                                                      ),
                                                      border: Border.all(
                                                        color: const Color(
                                                          0xFFD4AF37,
                                                        ).withValues(
                                                          alpha: 0.45,
                                                        ),
                                                      ),
                                                    ),
                                                    child: Text(
                                                      label,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            Color(0xFFF5DC84),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Edit tag',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 18,
                                            ),
                                            onPressed: () =>
                                                _openEditSheet(tag),
                                          ),
                                          IconButton(
                                            tooltip: 'Release / Unlink sticker',
                                            icon: const Icon(
                                              Icons.link_off_rounded,
                                              size: 18,
                                            ),
                                            onPressed: () => _releaseTag(
                                              code,
                                              displayTitle,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        code,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(color: primary),
                                      ),
                                      SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        title: Text(
                                          isActive ? 'Active' : 'Paused',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        value: isActive,
                                        onChanged: (v) =>
                                            _patchTag(code, {'isActive': v}),
                                      ),
                                      SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        title: Text(
                                          dndActive
                                              ? 'DND Mode • until ${_formatDndUntil(dndUntil)}'
                                              : 'DND Mode',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: dndActive
                                                ? Colors.indigoAccent
                                                : null,
                                            fontWeight: dndActive
                                                ? FontWeight.w700
                                                : null,
                                          ),
                                        ),
                                        value: dndActive,
                                        onChanged: _savingDnd
                                            ? null
                                            : (turnOn) {
                                                if (turnOn) {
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
                                      SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        title: Text(
                                          !showPhone
                                              ? 'Privacy Shield ON'
                                              : 'Direct Mode (Number Visible)',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        value: !showPhone,
                                        onChanged: (hide) {
                                          if (hide && !_hasPrivacyShield) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Privacy Shield is not active on this account.',
                                                ),
                                              ),
                                            );
                                            return;
                                          }
                                          _patchTag(
                                            code,
                                            {'showPhone': !hide},
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (alerts.isNotEmpty) ...[
                              const Divider(height: 20),
                              Text(
                                'Recent Alerts (${alerts.length})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...alerts.take(4).map((a) {
                                final m = a as Map<String, dynamic>;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• ${m['reasonLabel'] ?? m['reason']}${m['message'] != null ? ' — "${m['message']}"' : ''}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      );
                    }),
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
}
