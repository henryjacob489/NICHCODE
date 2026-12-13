/// Teacher responsibilities (Form Master, House Master, ...).
/// Teachers claim and edit their own responsibilities with no approval step.
/// Only Form Master is exclusive (one holder per class); the administrator can
/// always reassign it.
library;

enum ResponsibilityType {
  formMaster('Form Master', scopeLabel: 'class', exclusive: true),
  houseMaster('House Master', scopeLabel: 'house'),
  hostelMaster('Hostel Master', scopeLabel: 'hostel'),
  labourMaster('Labour Master'),
  socialClubMaster('Social Club Master', scopeLabel: 'club'),
  sportsMaster('Sports Master'),
  headOfDepartment('Head of Department'),
  librarian('Librarian');

  const ResponsibilityType(this.label, {this.scopeLabel, this.exclusive = false});

  final String label;

  /// Null when the responsibility needs no scope (e.g. Librarian).
  final String? scopeLabel;

  /// Only one person may hold an exclusive responsibility for a given scope.
  final bool exclusive;

  bool get needsScope => scopeLabel != null;
}

class Responsibility {
  const Responsibility({required this.username, required this.type, this.scope});

  final String username;
  final ResponsibilityType type;
  final String? scope;

  String get label => scope == null ? type.label : '${type.label} ($scope)';

  @override
  bool operator ==(Object other) =>
      other is Responsibility &&
      other.username == username &&
      other.type == type &&
      other.scope == scope;

  @override
  int get hashCode => Object.hash(username, type, scope);
}

class ClaimResult {
  const ClaimResult._(this.ok, this.message, this.displacedUsername);
  const ClaimResult.success(String message, {String? displaced}) : this._(true, message, displaced);
  const ClaimResult.failure(String message) : this._(false, message, null);

  final bool ok;
  final String message;

  /// Set when an administrator override took the role from someone else.
  final String? displacedUsername;
}

class ActivityEntry {
  const ActivityEntry(this.at, this.actor, this.action);
  final DateTime at;
  final String actor;
  final String action;
}

class ResponsibilityBook {
  final List<Responsibility> _items = [];

  List<Responsibility> get all => List.unmodifiable(_items);

  List<Responsibility> of(String username) =>
      _items.where((r) => r.username == username).toList();

  Responsibility? holderOf(ResponsibilityType type, String? scope) {
    for (final r in _items) {
      if (r.type == type && r.scope == scope) return r;
    }
    return null;
  }

  ClaimResult claim(
    String username,
    ResponsibilityType type, {
    String? scope,
    bool adminOverride = false,
  }) {
    final s = (scope ?? '').trim();
    if (type.needsScope && s.isEmpty) {
      return ClaimResult.failure('Choose a ${type.scopeLabel} for ${type.label}.');
    }
    final slot = Responsibility(
      username: username,
      type: type,
      scope: type.needsScope ? s : null,
    );

    if (_items.contains(slot)) {
      return ClaimResult.success('$username already holds ${slot.label}.');
    }

    if (type.exclusive) {
      final other = _items.where(
        (r) => r.username == username && r.type == type && r.scope != slot.scope,
      );
      if (other.isNotEmpty) {
        return ClaimResult.failure(
          '$username is already ${other.first.label}. Release it first.',
        );
      }
      final holder = holderOf(type, slot.scope);
      if (holder != null) {
        if (!adminOverride) {
          return ClaimResult.failure(
            '${slot.label} is already held by ${holder.username}. They must release it, '
            'or ask the administrator to reassign it.',
          );
        }
        _items.remove(holder);
        _items.add(slot);
        return ClaimResult.success(
          '${slot.label} reassigned from ${holder.username} to $username.',
          displaced: holder.username,
        );
      }
    }

    _items.add(slot);
    return ClaimResult.success('$username is now ${slot.label}.');
  }

  /// Releases one slot, or every slot of [type] when [scope] is null.
  bool release(String username, ResponsibilityType type, {String? scope}) {
    final before = _items.length;
    _items.removeWhere(
      (r) => r.username == username && r.type == type && (scope == null || r.scope == scope),
    );
    return _items.length != before;
  }

  void removeAllFor(String username) => _items.removeWhere((r) => r.username == username);

  /// Empties the book; used when the saved working copy is loaded.
  void clear() => _items.clear();
}
