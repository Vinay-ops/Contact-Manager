import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'app_card.dart';

/// Configuration for a single labeled text input row inside a GroupedFormSection.
class FormFieldConfig {
  const FormFieldConfig({
    required this.label,
    required this.controller,
    this.placeholder = '',
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.errorText,
    this.onChanged,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final String placeholder;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final int maxLines;
}

/// Renders a group of form fields inside white rounded cards.
/// If any field has an `errorText`, that field is highlighted with a red border and inline error message.
class GroupedFormSection extends StatelessWidget {
  const GroupedFormSection({super.key, required this.fields});

  final List<FormFieldConfig> fields;

  @override
  Widget build(BuildContext context) {
    final hasAnyError = fields.any((f) => f.errorText != null);

    // When a field has an error, render each field in its own card so the error card
    // gets a clean red border around just that field (matching Screen 3).
    if (hasAnyError) {
      return Column(
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            _SingleFormCard(
              key: ValueKey('card_${fields[i].label}'),
              field: fields[i],
            ),
            if (i < fields.length - 1) const SizedBox(height: 12),
          ],
        ],
      );
    }

    return GroupedCard(
      children: [
        for (final field in fields)
          _FormInputRow(key: ValueKey('row_${field.label}'), field: field),
      ],
    );
  }
}

class _SingleFormCard extends StatelessWidget {
  const _SingleFormCard({super.key, required this.field});

  final FormFieldConfig field;

  @override
  Widget build(BuildContext context) {
    final hasError = field.errorText != null;
    return AppCard(
      borderColor: hasError ? AppColors.errorText : null,
      child: _FormInputRow(field: field),
    );
  }
}

class _FormInputRow extends StatelessWidget {
  const _FormInputRow({super.key, required this.field});

  final FormFieldConfig field;

  @override
  Widget build(BuildContext context) {
    final hasError = field.errorText != null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            field.label,
            style: TextStyle(
              color: hasError ? AppColors.errorText : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: field.controller,
            keyboardType: field.keyboardType,
            textInputAction: field.textInputAction,
            textCapitalization: field.textCapitalization,
            maxLines: field.maxLines,
            onChanged: field.onChanged,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w400,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              border: InputBorder.none,
              hintText: field.placeholder,
              hintStyle: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 15.5,
              ),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 15,
                  color: AppColors.errorText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    field.errorText!,
                    style: const TextStyle(
                      color: AppColors.errorText,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
