import 'password_entry.dart';

class EntryActionResult {
  const EntryActionResult({this.updatedEntry, this.deleted = false});

  final PasswordEntry? updatedEntry;
  final bool deleted;
}
