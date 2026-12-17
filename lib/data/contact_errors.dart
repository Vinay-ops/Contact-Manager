sealed class ContactDataException implements Exception {
  const ContactDataException(this.message, {this.cause});
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}

final class NetworkFailure extends ContactDataException {
  const NetworkFailure(super.message, {super.cause});
}

final class TimeoutFailure extends NetworkFailure {
  const TimeoutFailure(super.message, {super.cause});
}

final class ServerFailure extends NetworkFailure {
  const ServerFailure(super.message, {super.cause});
}

final class ContactNetworkException extends NetworkFailure {
  const ContactNetworkException(super.message, {super.cause});
}

final class ContactStorageException extends ContactDataException {
  const ContactStorageException(super.message, {super.cause});
}
