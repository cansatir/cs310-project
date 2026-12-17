import 'package:flutter/material.dart';
import 'package:expense_tracker/services/expense_repository.dart';
import 'package:expense_tracker/settings/currency_preferences.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/utils/expense_amount.dart';

class NewExpense extends StatefulWidget {
  const NewExpense({super.key, required this.onSave, this.expense});

  final Future<void> Function(Expense expense) onSave;
  final Expense? expense; // null = adding, not null = editing

  @override
  State<NewExpense> createState() => _NewExpenseState();
}

class _NewExpenseState extends State<NewExpense> {
  final _formKey = GlobalKey<FormState>();
  final _dateFieldKey = GlobalKey<FormFieldState<DateTime>>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  DateTime? _selectedDate;
  bool _hasSubmitted = false;
  bool _isSaving = false;
  bool _sessionExpired = false;
  String? _saveError;
  late final String _expenseId;
  Category _selectedCategory = Category.Food;

  bool get _isEditing => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _expenseId = e?.id ?? uuid.v4();
    _titleController = TextEditingController(text: e?.title ?? '');
    _amountController = TextEditingController(text: e?.amount.toString() ?? '');
    _noteController = TextEditingController(text: e?.note ?? '');
    _selectedDate = e?.date;
    _selectedCategory = e?.category ?? Category.Food;
  }

  void _presentDatePicker() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final oldestDate = DateTime(now.year - 5, now.month, now.day);
    final initialDate = DateUtils.dateOnly(_selectedDate ?? now);

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: initialDate.isBefore(oldestDate) ? initialDate : oldestDate,
      lastDate: initialDate.isAfter(now) ? initialDate : now,
    );
    if (!mounted || pickedDate == null) return;
    setState(() {
      _selectedDate = pickedDate;
      _dateFieldKey.currentState?.didChange(pickedDate);
    });
  }

  Future<void> _submitExpenseData() async {
    if (_hasSubmitted ||
        _sessionExpired ||
        !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _hasSubmitted = true;
      _isSaving = true;
      _saveError = null;
    });
    FocusScope.of(context).unfocus();
    final enteredAmount = parseExpenseAmount(_amountController.text)!;

    final note = _noteController.text.trim();

    try {
      await widget.onSave(
        Expense(
          id: _expenseId, // Stable across editing and retries.
          title: _titleController.text.trim(),
          amount: enteredAmount,
          date: _selectedDate!,
          category: _selectedCategory,
          note: note.isEmpty ? null : note,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _hasSubmitted = false;
        _isSaving = false;
        _sessionExpired = error is ExpenseSessionChangedException;
        _saveError = error is ExpenseDataException
            ? error.message
            : 'Could not save the expense. Please try again.';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _isSaving = false);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(_isEditing ? 'Expense updated' : 'Expense saved'),
          content: Text(
            _isEditing
                ? 'Your changes have been saved.'
                : 'Your expense has been saved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardSpace = MediaQuery.of(context).viewInsets.bottom;

    return PopScope(
      canPop: !_isSaving,
      child: SafeArea(
        child: SizedBox(
          height: double.infinity,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppTheme.pagePadding,
                AppTheme.pagePadding,
                AppTheme.pagePadding,
                AppTheme.pagePadding + keyboardSpace,
              ),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      enabled: !_hasSubmitted && !_sessionExpired,
                      controller: _titleController,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Please enter a title.'
                          : null,
                      keyboardType: TextInputType.text,
                      maxLength: 50,
                      decoration: const InputDecoration(label: Text('Title')),
                    ),
                    const SizedBox(height: AppTheme.smallSpacing),
                    ValueListenableBuilder<ExpenseCurrency>(
                      valueListenable: CurrencyPreferences.current,
                      builder: (context, currency, _) => TextFormField(
                        enabled: !_hasSubmitted && !_sessionExpired,
                        controller: _amountController,
                        validator: (value) {
                          return parseExpenseAmount(value ?? '') == null
                              ? 'Enter a valid amount greater than zero.'
                              : null;
                        },
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        maxLength: 50,
                        decoration: InputDecoration(
                          prefixText: '${currency.code} ',
                          labelText: 'Amount',
                          helperText:
                              'Use . or , for decimals (up to 2 places).',
                          helperMaxLines: 3,
                          errorMaxLines: 3,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTheme.smallSpacing),
                    FormField<DateTime>(
                      key: _dateFieldKey,
                      initialValue: _selectedDate,
                      validator: (value) =>
                          value == null ? 'Please select a date.' : null,
                      builder: (field) => InkWell(
                        onTap: _hasSubmitted || _sessionExpired
                            ? null
                            : _presentDatePicker,
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Date',
                            errorText: field.errorText,
                            errorMaxLines: 3,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _selectedDate == null
                                      ? 'No date selected'
                                      : formatter.format(_selectedDate!),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Select date',
                                onPressed: _hasSubmitted || _sessionExpired
                                    ? null
                                    : _presentDatePicker,
                                icon: const Icon(Icons.calendar_month),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppTheme.pagePadding),
                    TextFormField(
                      enabled: !_hasSubmitted && !_sessionExpired,
                      controller: _noteController,
                      keyboardType: TextInputType.text,
                      maxLength: 100,
                      decoration: const InputDecoration(
                        label: Text('Note (optional)'),
                      ),
                    ),
                    const SizedBox(height: AppTheme.pagePadding),
                    DropdownButtonFormField<Category>(
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: Category.values
                          .map(
                            (category) => DropdownMenuItem(
                              value: category,
                              child: Text(category.name.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: _hasSubmitted || _sessionExpired
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() => _selectedCategory = value);
                            },
                    ),
                    if (_saveError != null) ...[
                      const SizedBox(height: AppTheme.pagePadding),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _saveError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTheme.sectionSpacing),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: _hasSubmitted
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: _hasSubmitted || _sessionExpired
                              ? null
                              : _submitExpenseData,
                          child: _isSaving
                              ? const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Text('Saving...'),
                                  ],
                                )
                              : Text(
                                  _isEditing
                                      ? 'Update Expense'
                                      : 'Save Expense',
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
      ),
    );
  }
}
