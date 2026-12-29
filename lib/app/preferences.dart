import 'dart:async';

import 'package:flutter/material.dart';

import '../finance/domain/profile.dart';
import '../finance/domain/tools.dart';
import 'notify_stub.dart'
    if (dart.library.js_interop) 'notify_web.dart'
    as platform;

const malay = {
  'Home': 'Utama',
  'Pay': 'Bayar',
  'Track': 'Jejak',
  'Plan': 'Pelan',
  'Coach': 'Panduan',
  'Payments': 'Bayaran',
  'Books': 'Lejar',
  'Planning': 'Pelan',
  'Clients': 'Klien',
  'Projects': 'Projek',
  'Finance': 'Wang',
  'Inventory': 'Stok',
  'POS': 'POS',
  'Personal': 'Peribadi',
  'Business': 'Bisnes',
  'Merchant': 'Peniaga',
  'Freelancer': 'Bebas',
  'Calendar': 'Kalendar',
  'Alerts': 'Makluman',
  'Search': 'Cari',
  'Reports': 'Laporan',
  'Vault': 'Fail',
  'Settings': 'Tetapan',
  'Dark appearance': 'Paparan gelap',
  'Personalise': 'Sesuaikan',
  'Shortcuts': 'Pintasan',
  'Quick tour': 'Lawatan ringkas',
  'Next': 'Seterusnya',
  'Done': 'Selesai',
  'Log out': 'Log keluar',
  'Account settings': 'Tetapan akaun',
  'Switch profile': 'Tukar profil',
  'Cancel': 'Batal',
  'Show shortcuts on Home': 'Tunjuk pintasan di Utama',
  'Reminders': 'Peringatan',
  'Customise Home': 'Sesuaikan Utama',
};

class Preferences extends ChangeNotifier {
  bool dark = false, bahasa = false, notifications = false;
  final pins = <ProfileType, List<int>>{};
  final visible = <ProfileType>{};
  final alarms = <ProfileType, DateTime>{};
  final fired = <ProfileType>{};
  Timer? _ticker;
  int? target;
  bool above = true;
  int? hit;
  String tr(String s) => bahasa ? malay[s] ?? s : s;
  List<int> order(ProfileType profile) => pins[profile] ?? const [0, 1, 2, 3];
  void change(VoidCallback apply) {
    apply();
    notifyListeners();
  }

  void move(ProfileType profile, int from, int to) {
    final items = order(profile).toList();
    items.insert(to, items.removeAt(from));
    change(() {
      pins[profile] = items;
      visible.add(profile);
    });
  }

  void schedule(ProfileType p, DateTime? at) {
    change(() {
      fired.remove(p);
      if (at == null) {
        alarms.remove(p);
      } else {
        alarms[p] = at;
      }
      _ticker?.cancel();
      if (alarms.isNotEmpty) {
        _ticker = Timer.periodic(
          const Duration(seconds: 10),
          (_) => tick(DateTime.now()),
        );
      }
    });
  }

  void tick(DateTime now) {
    final due = alarms.keys.where((p) => !alarms[p]!.isAfter(now)).toList();
    if (due.isEmpty) return;
    for (final p in due) {
      alarms.remove(p);
      fired.add(p);
    }
    if (alarms.isEmpty) _ticker?.cancel();
    if (notifications) platform.sendNotice();
    notifyListeners();
  }

  void setTarget(int? price, bool direction) => change(() {
    target = price;
    above = direction;
    hit = null;
  });
  void observe(GoldQuote? quote) {
    final t = target;
    if (t == null || hit != null || quote == null || quote.stale) return;
    if (above ? quote.price >= t : quote.price <= t) {
      hit = quote.price;
      if (notifications) platform.sendNotice();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

class PrefScope extends InheritedNotifier<Preferences> {
  const PrefScope({
    super.key,
    required Preferences settings,
    required super.child,
  }) : super(notifier: settings);
  static Preferences? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrefScope>()?.notifier;
}

String labelFor(BuildContext context, String s) =>
    PrefScope.of(context)?.tr(s) ?? s;
Future<bool> enableNotices() => platform.enableNotices();
