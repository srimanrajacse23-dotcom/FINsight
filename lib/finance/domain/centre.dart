import 'profile.dart';
import 'work.dart';

typedef Notice = ({
  String id,
  String day,
  String kind,
  String title,
  String detail,
  int? amount,
  bool read,
});
typedef Answer = ({String question, String answer, List<String> evidence});
typedef ProfileReport = ({
  ProfileType profile,
  List<MonthFlow> months,
  int? forecastIncome,
  int? forecastExpenses,
});
typedef CentreOverview = ({
  String today,
  List<Notice> calendar,
  List<Notice> alerts,
  List<Answer> coach,
  ProfileReport report,
});
typedef Lookup = ({ProfileType profile, String term, int page, bool audit});
typedef Matches = ({List<Notice> items, bool more});
typedef VaultItem = ({String id, String title, String day});
