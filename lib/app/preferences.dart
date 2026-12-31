import 'dart:async';

import 'private_cache.dart';
import 'android_tools.dart';

import 'package:flutter/material.dart';

import '../finance/domain/profile.dart';
import '../finance/domain/tools.dart';
import 'notify_stub.dart'
    if (dart.library.js_interop) 'notify_web.dart'
    as platform;

const malay = {
  'Combined cash forecast': 'Ramalan tunai gabungan',
  'Monthly estimates held constant. Internal transfers may overlap.':
      'Anggaran bulanan kekal. Pindahan dalaman mungkin bertindih.',
  'month': 'bulan',
  'months': 'bulan',
  'Income reduction': 'Pengurangan pendapatan',
  'Excluded for missing history': 'Dikecualikan kerana rekod tidak cukup',
  'No usable forecast for this selection': 'Tiada ramalan untuk pilihan ini',
  'Profiles included': 'Profil disertakan',
  'Income': 'Pendapatan',
  'Expenses': 'Perbelanjaan',
  'Projected net': 'Unjuran bersih',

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
  Preferences([String? owner])
    : cache = owner == null ? null : PrivateCache(owner, 'preferences') {
    if (androidTools && cache != null) unawaited(restore());
  }
  final PrivateCache? cache;
  bool disposed = false, modified = false;
  Future<void> restore() async {
    try {
      final data = await cache!.read();
      if (disposed || modified) return;
      if (data != null) {
        dark = data['dark'];
        bahasa = data['bahasa'];
        notifications = data['notifications'];
        target = data['target'];
        above = data['above'];
        hit = data['hit'];
        for (final p in ProfileType.values) {
          if (data['visible'].contains(p.name)) visible.add(p);
          final order = data['pins'][p.name];
          if (order != null) pins[p] = List<int>.from(order);
          final at = data['alarms'][p.name];
          if (at != null) alarms[p] = DateTime.parse(at);
        }
        if (alarms.isNotEmpty) {
          _ticker = Timer.periodic(
            const Duration(seconds: 10),
            (_) => tick(DateTime.now()),
          );
        }
        tick(DateTime.now());
      }
      syncAlarms();
      notifyListeners();
    } on Exception {
      return;
    }
  }

  void syncAlarms() {
    if (androidTools) {
      deviceAction('schedule', {
        'times': [
          for (final p in ProfileType.values)
            notifications ? (alarms[p]?.millisecondsSinceEpoch ?? 0) : 0,
        ],
      });
    }
  }

  void persist() {
    modified = true;
    if (cache == null || !androidTools) return;
    syncAlarms();
    cache!.save({
      'dark': dark,
      'bahasa': bahasa,
      'notifications': notifications,
      'target': target,
      'above': above,
      'hit': hit,
      'visible': [for (final p in visible) p.name],
      'pins': {for (final p in pins.keys) p.name: pins[p]},
      'alarms': {
        for (final p in alarms.keys) p.name: alarms[p]!.toIso8601String(),
      },
    });
  }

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
    persist();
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
    if (notifications && !androidTools) platform.sendNotice();
    persist();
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
      persist();
      if (notifications) platform.sendNotice();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    disposed = true;
    if (androidTools && cache != null) {
      deviceAction('schedule', {
        'times': List.filled(ProfileType.values.length, 0),
      });
    }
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
