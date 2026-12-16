sealed class ContactDataException implements Exception {
  const ContactDataException(this.message, {this.cause});
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}

final class ContactNetworkException extends ContactDataException {
  const ContactNetworkException(super.message, {super.cause});
}

final class ContactStorageException extends ContactDataException {
  const ContactStorageException(super.message, {super.cause});
}
