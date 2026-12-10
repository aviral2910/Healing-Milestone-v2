import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';

class CreateVehicleTagScreen extends ConsumerStatefulWidget {
  const CreateVehicleTagScreen({super.key});

  @override
  ConsumerState<CreateVehicleTagScreen> createState() =>
      _CreateVehicleTagScreenState();
}

class _CreateVehicleTagScreenState
    extends ConsumerState<CreateVehicleTagScreen> {
  int _step = 0;
  bool _submitting = false;
  bool _privacyMode = false;
  bool _hasPrivacyShield = false;
  String? _error;

  static const _familyPresets = [
    'My Car',
    'My Bike',
    "Dad's Car",
    "Mom / Wife's Scooter",
    'Family Vehicle',
  ];

  final _vehicleNumberCtrl = TextEditingController();
  final _labelCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _claimCtrl = TextEditingController();

  static final _vehicleNumberRe = RegExp(
    r'^([A-Z]{2}[0-9]{1,2}[A-Z]{0,3}[0-9]{4}|[0-9]{2}BH[0-9]{4}[A-Z]{1,2})$',
  );

  String _normalizeVehicleNumber(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  @override
  void initState() {
    super.initState();
    _loadPrivacyStatus();
  }

  Future<void> _loadPrivacyStatus() async {
    try {
      final res =
          await ref.read(apiClientProvider).dio.get('/api/tags-qr/privacy-plan');
      final isActive = (res.data?['isActive'] as bool?) ?? false;
      if (!mounted) return;
      setState(() {
        _hasPrivacyShield = isActive;
        _privacyMode = isActive;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _vehicleNumberCtrl.dispose();
    _labelCtrl.dispose();
    _phoneCtrl.dispose();
    _claimCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final vehicleNumber = _normalizeVehicleNumber(_vehicleNumberCtrl.text);
    if (!_vehicleNumberRe.hasMatch(vehicleNumber)) {
      setState(() {
        _error = 'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
      });
      return;
    }
    final phoneDigits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.length < 10) {
      setState(() {
        _error = 'Enter a valid 10-digit WhatsApp / phone number.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final code = _claimCtrl.text.trim().toUpperCase();
      final payload = {
        'vehicleNumber': vehicleNumber,
        if (_labelCtrl.text.trim().isNotEmpty)
          'vehicleLabel': _labelCtrl.text.trim(),
        'whatsappNumber': _phoneCtrl.text.trim(),
        'showPhone': !(_hasPrivacyShield && _privacyMode),
      };
      if (code.isNotEmpty) {
        await ref
            .read(apiClientProvider)
            .dio
            .post('/api/tags-qr/$code/claim', data: payload);
      } else {
        await ref
            .read(apiClientProvider)
            .dio
            .post('/api/tags-qr/create', data: payload);
      }
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? e.response?.data['detail']?.toString()
          : null;
      setState(() {
        _submitting = false;
        _error = detail ??
            'Could not save vehicle tag. Please check details or Vehicle Slot limit.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error =
            'Could not save vehicle tag. Please check details or Vehicle Slot limit.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('New Vehicle Tag')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Text(
              'STEP ${_step + 1} OF 3',
              style: theme.textTheme.labelSmall?.copyWith(
                color: primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: List.generate(3, (i) {
                return Expanded(
                  child: Container(
                    height: 5,
                    margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: i <= _step ? primary : theme.dividerColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 24),
            if (_step == 0) ...[
              Text(
                'Which vehicle is this tag for?',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Enter your registration number (mandatory) and an optional nickname.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _vehicleNumberCtrl,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: const InputDecoration(
                  labelText: 'Vehicle Number *',
                  hintText: 'e.g. KA01AB1234 or 22BH1234AA',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Who drives this? (Quick label for family vehicles)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _familyPresets.map((preset) {
                  final selected = _labelCtrl.text.trim() == preset;
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => _labelCtrl.text = preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: LinearGradient(
                          colors: selected
                              ? const [
                                  Color(0xFFD4AF37),
                                  Color(0xFFF3D878),
                                  Color(0xFFC89B2B),
                                ]
                              : [
                                  const Color(0xFFD4AF37).withValues(alpha: 0.16),
                                  const Color(0xFFF3D878).withValues(alpha: 0.10),
                                ],
                        ),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFFF3D878)
                              : const Color(0xFFD4AF37).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        preset,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: selected
                              ? Colors.black
                              : const Color(0xFFD4AF37),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _labelCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Nickname / Vehicle Name (Optional)',
                  hintText: "e.g. White Swift or Dad's Brezza",
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _claimCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Preprinted Sticker Code (Optional)',
                  hintText: 'e.g. HM8492A',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () {
                    final normalized =
                        _normalizeVehicleNumber(_vehicleNumberCtrl.text);
                    if (!_vehicleNumberRe.hasMatch(normalized)) {
                      setState(() {
                        _error =
                            'Enter a valid vehicle number (e.g. KA01AB1234 or 22BH1234AA).';
                      });
                      return;
                    }
                    setState(() {
                      _error = null;
                      _step = 1;
                    });
                  },
                  child: const Text('Next'),
                ),
              ),
            ] else if (_step == 1) ...[
              Text(
                'Where should we send alerts?',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                "Enter the driver's WhatsApp / phone number — can be your parent's, spouse's, or your own.",
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: const InputDecoration(
                  labelText: 'WhatsApp / Phone Number *',
                  hintText: 'e.g. +91 98765 43210',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() => _step = 0),
                    child: const Text('Back'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      final digits =
                          _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                      if (digits.length < 10) {
                        setState(() {
                          _error =
                              'Enter a valid 10-digit WhatsApp / phone number.';
                        });
                        return;
                      }
                      setState(() {
                        _error = null;
                        _step = 2;
                      });
                    },
                    child: const Text('Next'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Choose Privacy Mode',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Privacy Shield'),
                subtitle: Text(
                  _hasPrivacyShield
                      ? 'Hide driver number; receive private alerts & masked calls'
                      : 'Direct Mode active (driver number visible on scan)',
                ),
                value: _hasPrivacyShield && _privacyMode,
                onChanged: _hasPrivacyShield
                    ? (v) => setState(() => _privacyMode = v)
                    : null,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() => _step = 1),
                    child: const Text('Back'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Saving...' : 'Generate Tag'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
