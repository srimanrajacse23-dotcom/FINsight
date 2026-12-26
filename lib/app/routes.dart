/// Route path constants. This file has no imports on purpose, so any
/// screen or the router can import it without creating a circular import.
abstract final class AppRoutes {
  static const home = '/';
  static const profileSelection = '/profiles';

  /// Base path for profile destinations.
  static const profileDashboardBase = '/dashboard';

  /// Name of the profile path parameter.
  static const profileDashboardParam = 'profile';

  /// Matches the profile dashboard route.
  static const profileDashboardPattern =
      '$profileDashboardBase/:$profileDashboardParam';

  static String plan(PlanSection section) => Uri(
    path: profileTab('personal', tabPlan),
    queryParameters: section == PlanSection.purchase
        ? null
        : {'section': section.name},
  ).toString();

  static PlanSection planSection(Uri uri) => PlanSection.values.firstWhere(
    (v) => v.name == uri.queryParameters['section'],
    orElse: () => PlanSection.purchase,
  );

  // Dashboard tab path segments.
  static const tabHome = 'home';
  static const tabPay = 'pay';
  static const tabTrack = 'track';
  static const tabPlan = 'plan';
  static const tabCoach = 'coach';

  /// Returns `/dashboard/<profile>`.
  static String profileDashboard(String profile) =>
      '$profileDashboardBase/$profile';

  /// Returns `/dashboard/<profile>/<tab>`.
  static String profileTab(String profile, String tabSegment) =>
      '${profileDashboard(profile)}/$tabSegment';
}

enum PlanSection { purchase, budgets, bills, goals, insurance }
