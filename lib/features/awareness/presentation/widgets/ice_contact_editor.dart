import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class IceContactSuggestion {
  final String key;
  final bool isOtherVehicle;
  final String badgeLabel;
  final String contactName;
  final String contactPhone;
  final String bloodGroup;

  const IceContactSuggestion({
    required this.key,
    required this.isOtherVehicle,
    required this.badgeLabel,
    required this.contactName,
    required this.contactPhone,
    required this.bloodGroup,
  });
}

const List<String> kBloodGroups = [
  'A+',
  'A-',
  'B+',
  'B-',
  'O+',
  'O-',
  'AB+',
  'AB-',
];

String normalizeIcePhoneTail(String? raw) {
  final digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  return digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
}

bool areIcePhonesSame(String? driverPhone, String? icePhone) {
  final a = normalizeIcePhoneTail(driverPhone);
  final b = normalizeIcePhoneTail(icePhone);
  return a.isNotEmpty && b.isNotEmpty && a == b;
}

/// Collect unique Emergency (ICE) contact suggestions from:
/// 1. Saved ICE contacts on other vehicles in this account.
/// 2. Other vehicles' driver numbers (e.g. "Dad's Car", "Garud")
///    excluding any number matching `currentDriverPhone`.
List<IceContactSuggestion> collectIceSuggestions(
  List<dynamic> tags, {
  String? currentDriverPhone,
  String? excludeTagCode,
}) {
  final seen = <String>{};
  final driverTail = normalizeIcePhoneTail(currentDriverPhone);
  if (driverTail.isNotEmpty) seen.add(driverTail);

  final out = <IceContactSuggestion>[];

  // 1. Saved ICE contacts from other vehicles
  for (final item in tags) {
    if (item is! Map) continue;
    final code = (item['tagCode'] ?? '').toString();
    if (excludeTagCode != null && code == excludeTagCode) continue;
    final phone = (item['iceContactPhone'] ?? '').toString().trim();
    final tail = normalizeIcePhoneTail(phone);
    if (tail.isEmpty || seen.contains(tail)) continue;
    seen.add(tail);
    final name = (item['iceContactName'] ?? '').toString().trim();
    final src = (item['vehicleLabel'] ?? item['vehicleNumber'] ?? '')
        .toString()
        .trim();
    out.add(
      IceContactSuggestion(
        key: 'ice-$tail',
        isOtherVehicle: false,
        badgeLabel: src.isNotEmpty ? 'Saved ICE ($src)' : 'Saved ICE',
        contactName: name.isNotEmpty ? name : 'Family Contact',
        contactPhone: phone,
        bloodGroup: (item['iceBloodGroup'] ?? '').toString().trim(),
      ),
    );
  }

  // 2. Other vehicles' driver numbers (e.g. Dad's Car, Garud)
  for (final item in tags) {
    if (item is! Map) continue;
    final code = (item['tagCode'] ?? '').toString();
    if (excludeTagCode != null && code == excludeTagCode) continue;
    final phone = (item['whatsappNumber'] ?? '').toString().trim();
    final tail = normalizeIcePhoneTail(phone);
    if (tail.isEmpty || seen.contains(tail)) continue;
    seen.add(tail);
    final label = (item['vehicleLabel'] ?? '').toString().trim().isNotEmpty
        ? (item['vehicleLabel'] ?? '').toString().trim()
        : ((item['vehicleNumber'] ?? '').toString().trim().isNotEmpty
            ? (item['vehicleNumber'] ?? '').toString().trim()
            : 'Other Vehicle');
    out.add(
      IceContactSuggestion(
        key: 'veh-$tail',
        isOtherVehicle: true,
        badgeLabel: label,
        contactName: label,
        contactPhone: phone,
        bloodGroup: '',
      ),
    );
  }

  return out;
}

class IceContactEditor extends StatelessWidget {
  final bool showIce;
  final ValueChanged<bool> onToggleShowIce;
  final TextEditingController nameController;
  final TextEditingController phoneController;
  final String bloodGroup;
  final ValueChanged<String> onBloodGroupChanged;
  final String driverPhone;
  final List<IceContactSuggestion> suggestions;
  final VoidCallback onChanged;

  const IceContactEditor({
    super.key,
    required this.showIce,
    required this.onToggleShowIce,
    required this.nameController,
    required this.phoneController,
    required this.bloodGroup,
    required this.onBloodGroupChanged,
    required this.driverPhone,
    required this.suggestions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final errColor = theme.colorScheme.error;
    final isConflict = areIcePhonesSame(driverPhone, phoneController.text);
    final currentTail = normalizeIcePhoneTail(phoneController.text);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            errColor.withValues(alpha: 0.10),
            theme.colorScheme.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: errColor.withValues(alpha: 0.30),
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
                decoration: BoxDecoration(
                  color: errColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: errColor.withValues(alpha: 0.28)),
                ),
                child: Icon(
                  Icons.medical_services_outlined,
                  size: 18,
                  color: errColor,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Emergency (ICE) Contact',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Add a family member or trusted contact to reach in an emergency — do not enter this vehicle driver\'s own contact number.',
                      style: GoogleFonts.lora(
                        fontSize: 11.5,
                        height: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: showIce,
                activeTrackColor: errColor,
                onChanged: onToggleShowIce,
              ),
            ],
          ),
          if (showIce) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: 0.5),
              ),
            ),
            if (suggestions.isNotEmpty) ...[
              Text(
                'QUICK-PICK FROM YOUR ACCOUNT',
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ...suggestions.map((s) {
                    final selected = currentTail.isNotEmpty &&
                        currentTail == normalizeIcePhoneTail(s.contactPhone);
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        nameController.text = s.contactName;
                        phoneController.text = s.contactPhone;
                        if (s.bloodGroup.isNotEmpty) {
                          onBloodGroupChanged(s.bloodGroup);
                        }
                        onChanged();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? primary.withValues(alpha: 0.16)
                              : theme.colorScheme.onSurface
                                  .withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? primary : theme.dividerColor,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : (s.isOtherVehicle
                                      ? Icons.directions_car_filled_outlined
                                      : Icons.favorite_outline_rounded),
                              size: 15,
                              color: primary,
                            ),
                            const SizedBox(width: 7),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.badgeLabel,
                                  style: GoogleFonts.outfit(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  s.contactPhone,
                                  style: GoogleFonts.outfit(
                                    fontSize: 10.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      nameController.clear();
                      phoneController.clear();
                      onChanged();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_add_alt_1_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Another contact',
                            style: GoogleFonts.outfit(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            _fieldBox(
              theme: theme,
              label: 'FAMILY / CONTACT NAME',
              hint: 'e.g. Dad, Mom, Spouse',
              controller: nameController,
              onChanged: (_) => onChanged(),
            ),
            const SizedBox(height: 10),
            _fieldBox(
              theme: theme,
              label: 'EMERGENCY PHONE NUMBER',
              hint: '10-digit family number',
              controller: phoneController,
              keyboardType: TextInputType.phone,
              hasError: isConflict,
              onChanged: (_) => onChanged(),
            ),
            if (isConflict) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: errColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: errColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'This matches the vehicle driver\'s contact number. Please enter a different family member or friend\'s number for emergencies.',
                  style: TextStyle(
                    color: errColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'DRIVER BLOOD GROUP (OPTIONAL)',
              style: GoogleFonts.outfit(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: kBloodGroups.map((bg) {
                final active = bloodGroup.trim().toUpperCase() == bg;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onBloodGroupChanged(active ? '' : bg),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? errColor.withValues(alpha: 0.22)
                          : theme.colorScheme.onSurface.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: active ? errColor : theme.dividerColor,
                      ),
                    ),
                    child: Text(
                      bg,
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: active
                            ? errColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fieldBox({
    required ThemeData theme,
    required String label,
    required String hint,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    bool hasError = false,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasError ? theme.colorScheme.error : theme.dividerColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            onChanged: onChanged,
            style: GoogleFonts.outfit(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}
