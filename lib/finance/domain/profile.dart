enum ProfileType {
  personal,
  business,
  freelancer,
  merchant;

  /// Returns the profile whose name equals [value], or null when unknown.
  /// Matching is case-sensitive.
  static ProfileType? tryParse(String? value) => values.asNameMap()[value];
}

class FinancialProfile {
  const FinancialProfile(this.id, this.ownerId, this.type);
  final String id;
  final String ownerId;
  final ProfileType type;
}
