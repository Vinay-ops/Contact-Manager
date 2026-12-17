/// Synchronization state for a contact or queued change.
enum ContactSyncStatus { synced, pending, syncing, failed }

/// Network connectivity state.
enum ConnectivityStatus { online, offline }

enum ContactSortOption { name, email }

/// Core contact entity.
class Contact {
  const Contact({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.email = '',
    this.phone = '',
    this.company = '',
    this.jobTitle = '',
    this.address = '',
    this.photoUrl,
    this.syncStatus = ContactSyncStatus.synced,
    this.createdLocally = false,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String company;
  final String jobTitle;
  final String address;
  final String? photoUrl;
  final ContactSyncStatus syncStatus;
  final bool createdLocally;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Contact &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          firstName == other.firstName &&
          lastName == other.lastName &&
          email == other.email &&
          phone == other.phone &&
          company == other.company &&
          jobTitle == other.jobTitle &&
          address == other.address &&
          photoUrl == other.photoUrl &&
          syncStatus == other.syncStatus &&
          createdLocally == other.createdLocally;

  @override
  int get hashCode => Object.hash(
    id,
    firstName,
    lastName,
    email,
    phone,
    company,
    jobTitle,
    address,
    photoUrl,
    syncStatus,
    createdLocally,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'firstName': firstName,
    'lastName': lastName,
    'email': email,
    'phone': phone,
    'company': company,
    'jobTitle': jobTitle,
    'address': address,
    'photoUrl': photoUrl,
    'syncStatus': syncStatus.name,
    'createdLocally': createdLocally,
  };

  factory Contact.fromJson(Map<String, dynamic> json) => Contact(
    id: '${json['id']}',
    firstName: '${json['firstName'] ?? ''}',
    lastName: '${json['lastName'] ?? ''}',
    email: '${json['email'] ?? ''}',
    phone: '${json['phone'] ?? ''}',
    company: '${json['company'] ?? ''}',
    jobTitle: '${json['jobTitle'] ?? ''}',
    address: '${json['address'] ?? ''}',
    photoUrl: json['photoUrl'] as String?,
    syncStatus: ContactSyncStatus.values.firstWhere(
      (s) => s.name == json['syncStatus'],
      orElse: () => ContactSyncStatus.synced,
    ),
    createdLocally: json['createdLocally'] == true,
  );

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isEmpty ? 'Unnamed Contact' : combined;
  }

  String get initials {
    final first = _firstRune(firstName);
    final last = _firstRune(lastName);
    final result = '$first$last'.toUpperCase();
    return result.isEmpty ? '?' : result;
  }

  String get sortGroupKey {
    final name = fullName.trim();
    if (name.isEmpty) return '#';
    final firstChar = name[0].toUpperCase();
    final isAlpha = RegExp(r'[A-Z]').hasMatch(firstChar);
    return isAlpha ? firstChar : '#';
  }

  String get subtitleSummary {
    if (jobTitle.trim().isNotEmpty && company.trim().isNotEmpty) {
      return '${jobTitle.trim()} · ${company.trim()}';
    }
    if (company.trim().isNotEmpty) return company.trim();
    if (jobTitle.trim().isNotEmpty) return jobTitle.trim();
    return '';
  }

  Contact copyWith({
    String? id,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? company,
    String? jobTitle,
    String? address,
    String? photoUrl,
    bool clearPhoto = false,
    ContactSyncStatus? syncStatus,
    bool? createdLocally,
  }) {
    return Contact(
      id: id ?? this.id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      company: company ?? this.company,
      jobTitle: jobTitle ?? this.jobTitle,
      address: address ?? this.address,
      photoUrl: clearPhoto ? null : (photoUrl ?? this.photoUrl),
      syncStatus: syncStatus ?? this.syncStatus,
      createdLocally: createdLocally ?? this.createdLocally,
    );
  }
}

String _firstRune(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? '' : String.fromCharCode(trimmed.runes.first);
}

/// Represents a single entry in the "Recent & Pending Changes" list on the Sync screen.
class SyncLogEntry {
  const SyncLogEntry({
    required this.id,
    required this.contactId,
    required this.contactName,
    required this.description,
    required this.status,
    required this.timestamp,
  });

  final String id;
  final String contactId;
  final String contactName;
  final String description;
  final ContactSyncStatus status;
  final DateTime timestamp;

  SyncLogEntry copyWith({
    String? id,
    String? contactId,
    String? contactName,
    String? description,
    ContactSyncStatus? status,
    DateTime? timestamp,
  }) {
    return SyncLogEntry(
      id: id ?? this.id,
      contactId: contactId ?? this.contactId,
      contactName: contactName ?? this.contactName,
      description: description ?? this.description,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}
