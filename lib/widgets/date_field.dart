import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';

/// ISO `YYYY-MM-DD` date picker input field with optional clear button.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.allowClear = false,
    this.enabled = true,
    this.firstDate,
    this.lastDate,
    this.validator,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowClear;
  final bool enabled;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? Function(String?)? validator;

  Future<void> _pickDate(BuildContext context) async {
    if (!enabled) return;
    final now = DateTime.now();
    final initial = AppFormatters.parseIsoDate(value) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(2020, 1, 1),
      lastDate: lastDate ?? DateTime(2100, 12, 31),
      locale: const Locale('ar'),
    );
    if (picked != null) {
      onChanged(AppFormatters.formatIsoDate(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = TextEditingController(text: value ?? '');
    return TextFormField(
      controller: controller,
      readOnly: true,
      enabled: enabled,
      validator: validator,
      onTap: () => _pickDate(context),
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'YYYY-MM-DD',
        prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        suffixIcon: allowClear && value != null && value!.isNotEmpty && enabled
            ? IconButton(
                tooltip: 'مسح التاريخ',
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () => onChanged(null),
              )
            : null,
      ),
    );
  }
}
