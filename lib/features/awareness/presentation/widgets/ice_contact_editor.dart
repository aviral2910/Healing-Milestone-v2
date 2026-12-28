import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class IceContactSuggestion {
  final String key;
  final bool isOtherVehicle;
  final String badgeLabel;
  final String contactName;
  final String contactPhone;

  const IceContactSuggestion({
    required this.key,
    required this.isOtherVehicle,
    required this.badgeLabel,
    required this.contactName,
    required this.contactPhone,
  });
}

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

bool isIceConfigValid({
  required bool showIce,
  required String name,
  required String phone,
  required String driverPhone,
}) {
  if (!showIce) return true;
  if (name.trim().isEmpty) return false;
  if (normalizeIcePhoneTail(phone).length < 10) return false;
  if (areIcePhonesSame(driverPhone, phone)) return false;
  return true;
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
  final String driverPhone;
  final List<IceContactSuggestion> suggestions;
  final VoidCallback onChanged;

  const IceContactEditor({
    super.key,
    required this.showIce,
    required this.onToggleShowIce,
    required this.nameController,
    required this.phoneController,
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
    final isIncomplete = showIce &&
        !isConflict &&
        (nameController.text.trim().isEmpty ||
            normalizeIcePhoneTail(phoneController.text).length < 10);
    final currentTail = normalizeIcePhoneTail(phoneController.text);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isConflict
              ? errColor
              : (showIce
                  ? errColor.withValues(alpha: 0.35)
                  : theme.dividerColor),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: errColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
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
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Family or friend to reach — not the driver.',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: showIce,
                activeTrackColor: primary,
                onChanged: onToggleShowIce,
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: showIce
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Divider(
                          height: 1,
                          color: theme.dividerColor.withValues(alpha: 0.55),
                        ),
                      ),
                      if (suggestions.isNotEmpty) ...[
                        Text(
                          'QUICK-PICK',
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: primary.withValues(alpha: 0.9),
                          ),
                        ),
                        const SizedBox(height: 7),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ...suggestions.map((s) {
                                final selected = currentTail.isNotEmpty &&
                                    currentTail ==
                                        normalizeIcePhoneTail(s.contactPhone);
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () {
                                      nameController.text = s.contactName;
                                      phoneController.text = s.contactPhone;
                                      onChanged();
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? primary
                                            : primary.withValues(alpha: 0.11),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: selected
                                              ? primary
                                              : primary.withValues(alpha: 0.38),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            selected
                                                ? Icons.check_circle_rounded
                                                : (s.isOtherVehicle
                                                    ? Icons
                                                        .directions_car_filled_outlined
                                                    : Icons
                                                        .favorite_outline_rounded),
                                            size: 14,
                                            color: selected
                                                ? theme.colorScheme.onPrimary
                                                : primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${s.badgeLabel} · ${s.contactPhone}',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: selected
                                                  ? theme.colorScheme.onPrimary
                                                  : primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  nameController.clear();
                                  phoneController.clear();
                                  onChanged();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.32),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.person_add_alt_1_outlined,
                                        size: 14,
                                        color: primary.withValues(alpha: 0.85),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Another',
                                        style: GoogleFonts.outfit(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: primary.withValues(alpha: 0.85),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _fieldBox(
                        theme: theme,
                        label: 'FAMILY / CONTACT NAME *',
                        hint: 'e.g. Dad, Mom, Spouse',
                        controller: nameController,
                        onChanged: (_) => onChanged(),
                      ),
                      const SizedBox(height: 10),
                      _fieldBox(
                        theme: theme,
                        label: 'EMERGENCY PHONE *',
                        hint: '10-digit family number',
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        hasError: isConflict,
                        onChanged: (_) => onChanged(),
                      ),
                      if (isIncomplete) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Enter both emergency contact name and a valid 10-digit phone number to continue (or turn off the toggle above to skip).',
                          style: GoogleFonts.outfit(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (isConflict) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: errColor.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: errColor.withValues(alpha: 0.35),
                            ),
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
                    ],
                  )
                : const SizedBox.shrink(),
          ),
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
              hintStyle: GoogleFonts.outfit(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.34),
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ),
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
