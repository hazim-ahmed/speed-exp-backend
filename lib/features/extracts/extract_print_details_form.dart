import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../widgets/widgets.dart';
import '../vouchers/money_math.dart';

class _ItemControllers {
  final description = TextEditingController();
  final unit = TextEditingController();
  final previousQuantity = TextEditingController();
  final currentQuantity = TextEditingController();
  final unitPrice = TextEditingController();
  final previousPaid = TextEditingController();

  ExtractPrintItem get value => ExtractPrintItem(
    description: description.text.trim(),
    unit: unit.text.trim(),
    previousQuantity: previousQuantity.text.trim(),
    currentQuantity: currentQuantity.text.trim(),
    unitPrice: unitPrice.text.trim(),
    previousPaid: previousPaid.text.trim(),
  );

  void dispose() {
    for (final c in [
      description,
      unit,
      previousQuantity,
      currentQuantity,
      unitPrice,
      previousPaid,
    ]) {
      c.dispose();
    }
  }
}

class ExtractPrintDetailsController {
  final List<_ItemControllers> _items = [];
  final _bankName = TextEditingController();
  final _accountHolder = TextEditingController();
  final _iban = TextEditingController();
  final _projectEngineer = TextEditingController();
  final _siteEngineer = TextEditingController();
  final _contractor = TextEditingController();
  final _accountsManager = TextEditingController();
  final _projectsManager = TextEditingController();
  final _regionalManager = TextEditingController();

  /// `null` when nothing was filled in. Blank item rows are dropped.
  ExtractPrintDetails? get value {
    final details = ExtractPrintDetails(
      items: _items.map((i) => i.value).where((i) => !i.isEmpty).toList(),
      bankDetails: ExtractBankDetails(
        bankName: _bankName.text.trim(),
        accountHolder: _accountHolder.text.trim(),
        iban: _iban.text.trim(),
      ),
      signatories: ExtractSignatories(
        projectEngineer: _projectEngineer.text.trim(),
        siteEngineer: _siteEngineer.text.trim(),
        contractor: _contractor.text.trim(),
        accountsManager: _accountsManager.text.trim(),
        projectsManager: _projectsManager.text.trim(),
        regionalManager: _regionalManager.text.trim(),
      ),
    );
    return details.isEmpty ? null : details;
  }

  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    for (final c in [
      _bankName,
      _accountHolder,
      _iban,
      _projectEngineer,
      _siteEngineer,
      _contractor,
      _accountsManager,
      _projectsManager,
      _regionalManager,
    ]) {
      c.dispose();
    }
  }
}

class ExtractPrintDetailsForm extends StatefulWidget {
  const ExtractPrintDetailsForm({
    super.key,
    required this.controller,
    this.enabled = true,
  });

  final ExtractPrintDetailsController controller;
  final bool enabled;

  @override
  State<ExtractPrintDetailsForm> createState() =>
      _ExtractPrintDetailsFormState();
}

class _ExtractPrintDetailsFormState extends State<ExtractPrintDetailsForm> {
  ExtractPrintDetailsController get _c => widget.controller;

  void _addItem() {
    if (_c._items.length >= ExtractPrintDetails.maxItems) return;
    setState(() => _c._items.add(_ItemControllers()));
  }

  void _removeItem(_ItemControllers item) {
    setState(() => _c._items.remove(item));
    // The row's fields still hold these controllers until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => item.dispose());
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
    bool ltr = false,
    FormFieldValidator<String>? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: widget.enabled,
      textDirection: number || ltr ? TextDirection.ltr : null,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(labelText: label, errorMaxLines: 2),
      validator: number ? _validateNumber : validator,
    );
  }

  String? _validateNumber(String? raw) {
    final v = raw?.trim() ?? '';
    if (v.isEmpty || MoneyMath.isValidDecimal(v)) return null;
    return 'رقم غير سالب بمنزلتين عشريتين كحد أقصى';
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
    ),
  );

  Widget _grid(List<Widget> fields) =>
      ResponsiveFormGrid(minColumnWidth: 150, maxColumns: 3, fields: fields);

  Widget _itemCard(int index, _ItemControllers item) {
    return Container(
      key: ObjectKey(item),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('البند ${index + 1}')),
              IconButton(
                tooltip: 'حذف البند',
                onPressed: widget.enabled ? () => _removeItem(item) : null,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.negativeColor,
                ),
              ),
            ],
          ),
          _field(
            item.description,
            'وصف البند *',
            validator: (_) =>
                item.value.description.isEmpty && !item.value.isEmpty
                ? 'يرجى إدخال وصف البند'
                : null,
          ),
          const SizedBox(height: 12),
          _grid([
            _field(item.unit, 'الوحدة'),
            _field(item.previousQuantity, 'الكمية السابقة', number: true),
            _field(item.currentQuantity, 'الكمية الحالية', number: true),
            _field(item.unitPrice, 'سعر الوحدة', number: true),
            _field(item.previousPaid, 'المدفوع سابقاً', number: true),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('بيانات الطباعة (اختياري)'),
        const Text(
          'بيانات توثيقية للمستخلص المطبوع فقط، ولا تُحتسب منها قيمة المستخلص.',
          style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
        ),
        _title('بنود الأعمال'),
        for (final (index, item) in _c._items.indexed) _itemCard(index, item),
        OutlinedButton.icon(
          onPressed:
              widget.enabled && _c._items.length < ExtractPrintDetails.maxItems
              ? _addItem
              : null,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(
            _c._items.length < ExtractPrintDetails.maxItems
                ? 'إضافة بند'
                : 'بلغت الحد الأقصى (${ExtractPrintDetails.maxItems} بند)',
          ),
        ),
        _title('بيانات التحويل البنكي'),
        _grid([
          _field(_c._bankName, 'اسم البنك'),
          _field(_c._accountHolder, 'اسم صاحب الحساب'),
          _field(_c._iban, 'رقم الآيبان', ltr: true),
        ]),
        _title('أسماء الموقعين'),
        _grid([
          _field(_c._projectEngineer, 'مهندس المشروع'),
          _field(_c._siteEngineer, 'مهندس الموقع'),
          _field(_c._contractor, 'المقاول (التوقيع)'),
          _field(_c._accountsManager, 'مدير الحسابات'),
          _field(_c._projectsManager, 'مدير عام المشاريع'),
          _field(_c._regionalManager, 'مدير المنطقة'),
        ]),
      ],
    );
  }
}
