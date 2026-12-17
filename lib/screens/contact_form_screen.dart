import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/contact.dart';
import '../theme/app_theme.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/form_field_card.dart';
import '../widgets/primary_button.dart';

int _localContactIdSequence = 0;

/// Reusable Create / Edit contact screen matching both "New Contact" and "Edit Contact" layouts.
class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({super.key, this.existingContact, this.onSave});

  final Contact? existingContact;
  final Future<void> Function(Contact contact)? onSave;

  bool get isEditing => existingContact != null;

  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _companyCtrl;
  late final TextEditingController _addressCtrl;

  String? _photoUrl;
  String? _firstNameError;
  String? _emailError;
  String? _phoneError;
  bool _isSaving = false;
  late final String _newContactId;

  @override
  void initState() {
    super.initState();
    final c = widget.existingContact;
    _newContactId =
        'local_${DateTime.now().microsecondsSinceEpoch}_${_localContactIdSequence++}';
    _firstNameCtrl = TextEditingController(text: c?.firstName ?? '');
    _lastNameCtrl = TextEditingController(text: c?.lastName ?? '');
    _emailCtrl = TextEditingController(text: c?.email ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _companyCtrl = TextEditingController(text: c?.company ?? '');
    _addressCtrl = TextEditingController(text: c?.address ?? '');
    _photoUrl = c?.photoUrl;
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _companyCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  bool _validate() {
    final first = _firstNameCtrl.text.trim();
    final last = _lastNameCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    String? firstErr;
    String? emailErr;
    String? phoneErr;

    if (first.isEmpty && last.isEmpty) {
      firstErr = 'Enter a first or last name';
    }

    if (email.isEmpty) {
      emailErr = 'Email is required';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      emailErr = 'Enter a valid email';
    }

    final phone = _phoneCtrl.text.trim();
    final phoneDigits = phone.replaceAll(RegExp(r'\D'), '').length;
    if (phoneDigits < 7 ||
        phoneDigits > 15 ||
        !RegExp(r'^\+?[\d\s().-]+$').hasMatch(phone)) {
      phoneErr = 'Enter a valid phone number';
    }

    setState(() {
      _firstNameError = firstErr;
      _emailError = emailErr;
      _phoneError = phoneErr;
    });

    return firstErr == null && emailErr == null && phoneErr == null;
  }

  bool _hasChanges(Contact contact) {
    final existing = widget.existingContact;
    return existing == null ||
        existing.firstName != contact.firstName ||
        existing.lastName != contact.lastName ||
        existing.email != contact.email ||
        existing.phone != contact.phone ||
        existing.company != contact.company ||
        existing.address != contact.address ||
        existing.photoUrl != contact.photoUrl;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_validate()) return;
    setState(() => _isSaving = true);

    final existing = widget.existingContact;
    final contact = Contact(
      id: existing?.id ?? _newContactId,
      firstName: _firstNameCtrl.text.trim(),
      lastName: _lastNameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      company: _companyCtrl.text.trim(),
      jobTitle: existing?.jobTitle ?? '',
      address: _addressCtrl.text.trim(),
      photoUrl: _photoUrl,
      syncStatus: ContactSyncStatus.pending,
      createdLocally: existing?.createdLocally ?? false,
    );

    try {
      if (_hasChanges(contact)) await widget.onSave?.call(contact);
      if (mounted) context.pop(contact);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save contact: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _promptPhotoUrl() async {
    final urlCtrl = TextEditingController(text: _photoUrl ?? '');
    final result = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.isEditing ? 'Change Photo' : 'Add Photo'),
        content: TextField(
          controller: urlCtrl,
          decoration: const InputDecoration(
            labelText: 'Image URL',
            hintText: 'https://...',
          ),
        ),
        actions: [
          if (_photoUrl != null)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(''),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(urlCtrl.text.trim()),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    urlCtrl.dispose();

    if (result != null) {
      setState(() {
        _photoUrl = result.isEmpty ? null : result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEditing ? 'Edit Contact' : 'New Contact';
    final photoActionLabel = widget.isEditing ? 'Change Photo' : 'Add Photo';
    final submitLabel = widget.isEditing ? 'Save Changes' : 'Save Contact';
    final compactHeader = MediaQuery.textScalerOf(context).scale(16) >= 28;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: compactHeader ? 56 : 80,
        leading: compactHeader
            ? IconButton(
                tooltip: 'Cancel',
                onPressed: () => context.pop(),
                icon: const Icon(Icons.close_rounded),
              )
            : TextButton(
                onPressed: () => context.pop(),
                child: const Text(
                  'Cancel',
                  style: TextStyle(
                    color: AppColors.primaryLink,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (compactHeader)
            IconButton(
              tooltip: 'Save',
              onPressed: _isSaving ? null : _save,
              icon: const Icon(Icons.check_rounded),
            )
          else
            TextButton(
              onPressed: _isSaving ? null : _save,
              child: const Text(
                'Save',
                style: TextStyle(
                  color: AppColors.primaryLink,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Center(
                  child: ContactAvatar(
                    photoUrl: _photoUrl,
                    initials: widget.existingContact?.initials ?? '',
                    seedText: widget.existingContact?.fullName ?? '',
                    size: 96,
                    showCameraBadge: true,
                    onTap: _promptPhotoUrl,
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: _promptPhotoUrl,
                    child: Text(
                      photoActionLabel,
                      style: const TextStyle(
                        color: AppColors.primaryLink,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                GroupedFormSection(
                  fields: [
                    FormFieldConfig(
                      label: 'First Name',
                      controller: _firstNameCtrl,
                      placeholder: 'First name',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      errorText: _firstNameError,
                      onChanged: (_) {
                        if (_firstNameError != null) {
                          setState(() => _firstNameError = null);
                        }
                      },
                    ),
                    FormFieldConfig(
                      label: 'Last Name',
                      controller: _lastNameCtrl,
                      placeholder: 'Last name',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        if (_firstNameError != null) {
                          setState(() => _firstNameError = null);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GroupedFormSection(
                  fields: [
                    FormFieldConfig(
                      label: 'Email',
                      controller: _emailCtrl,
                      placeholder: 'name@example.com',
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      errorText: _emailError,
                      onChanged: (_) {
                        if (_emailError != null) {
                          setState(() => _emailError = null);
                        }
                      },
                    ),
                    FormFieldConfig(
                      label: 'Phone Number',
                      controller: _phoneCtrl,
                      placeholder: '+1 (555) 000-0000',
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      errorText: _phoneError,
                      onChanged: (_) {
                        if (_phoneError != null) {
                          setState(() => _phoneError = null);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GroupedFormSection(
                  fields: [
                    FormFieldConfig(
                      label: 'Company',
                      controller: _companyCtrl,
                      placeholder: 'Company name',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                    ),
                    FormFieldConfig(
                      label: 'Address',
                      controller: _addressCtrl,
                      placeholder: 'Street, city, postal code',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                    ),
                  ],
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: PrimaryButton(
                label: submitLabel,
                isLoading: _isSaving,
                onPressed: _isSaving ? null : _save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
