import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Skin {
  final String id, name;
  final int price, ads;
  final Color head, body, arms, legs, accent;
  final int hat; // 0 خوذة، 1 قناع، 2 هوائي، 3 قلنسوة، 4 تاج
  const Skin(this.id, this.name, this.price, this.ads, this.head, this.body,
      this.arms, this.legs, this.accent, this.hat);
}

const skins = [
  Skin('builder', 'البنّاء', 0, 0, Color(0xFFD9A066), Color(0xFFE8742C),
      Color(0xFFD9A066), Color(0xFF4A3B2A), Color(0xFFFFD23F), 0),
  Skin('ninja', 'النينجا', 400, 2, Color(0xFF23232E), Color(0xFF2E2E3A),
      Color(0xFF23232E), Color(0xFF17171F), Color(0xFFE63950), 1),
  Skin('robot', 'الآلي', 900, 3, Color(0xFFB8C4CE), Color(0xFF7D8B99),
      Color(0xFF9AA8B5), Color(0xFF55616C), Color(0xFFFF5E5E), 2),
  Skin('hacker', 'الهاكر', 1500, 4, Color(0xFF101810), Color(0xFF123D1E),
      Color(0xFF0F2E18), Color(0xFF0A1A0F), Color(0xFF39FF6A), 3),
  Skin('king', 'الملك', 3000, 6, Color(0xFFE0B088), Color(0xFF7B2FBF),
      Color(0xFF9C4DDB), Color(0xFF3C1661), Color(0xFFFFD700), 4),
];

class Tool {
  final String id, name, info;
  final IconData icon;
  final Color color;
  final int price;
  final double seconds;
  const Tool(this.id, this.name, this.info, this.icon, this.color, this.price,
      this.seconds);
}

const tools = [
  Tool('shield', 'الدرع', 'يحميك من اصطدام واحد', Icons.shield,
      Color(0xFF3FA9F5), 150, 12),
  Tool('magnet', 'المغناطيس', 'يجذب العملات إليك', Icons.attractions,
      Color(0xFFFF5E5E), 120, 10),
  Tool('double', 'مضاعف ×2', 'يضاعف النقاط والعملات', Icons.bolt,
      Color(0xFFFFC107), 180, 10),
  Tool('rocket', 'الصاروخ', 'طيران سريع فوق العوائق', Icons.rocket_launch,
      Color(0xFFB968FF), 250, 5),
];

const coinsPerAd = 100;

class Store extends ChangeNotifier {
  late SharedPreferences _p;
  int coins = 0, best = 0;
  String selected = 'builder';
  final Set<String> owned = {'builder'};
  final Map<String, int> inventory = {};
  final Map<String, int> adProgress = {};

  Skin get skin =>
      skins.firstWhere((s) => s.id == selected, orElse: () => skins.first);

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    coins = _p.getInt('coins') ?? 0;
    best = _p.getInt('best') ?? 0;
    selected = _p.getString('selected') ?? 'builder';
    owned.addAll(_p.getStringList('owned') ?? const []);
    for (final t in tools) {
      inventory[t.id] = _p.getInt('tool_${t.id}') ?? 1;
    }
    for (final s in skins) {
      adProgress[s.id] = _p.getInt('ad_${s.id}') ?? 0;
    }
  }

  void _save() {
    _p.setInt('coins', coins);
    _p.setInt('best', best);
    _p.setString('selected', selected);
    _p.setStringList('owned', owned.toList());
    inventory.forEach((k, v) => _p.setInt('tool_$k', v));
    adProgress.forEach((k, v) => _p.setInt('ad_$k', v));
    notifyListeners();
  }

  void bank(int earned, int score) {
    coins += earned;
    if (score > best) best = score;
    _save();
  }

  void addCoins(int n) => bank(n, 0);

  void select(String id) {
    if (!owned.contains(id)) return;
    selected = id;
    _save();
  }

  bool buySkin(Skin s) {
    if (owned.contains(s.id) || coins < s.price) return false;
    coins -= s.price;
    owned.add(s.id);
    selected = s.id;
    _save();
    return true;
  }

  void watchedForSkin(Skin s) {
    final n = (adProgress[s.id] ?? 0) + 1;
    adProgress[s.id] = n;
    if (n >= s.ads) {
      owned.add(s.id);
      selected = s.id;
    }
    _save();
  }

  bool buyTool(Tool t) {
    if (coins < t.price) return false;
    coins -= t.price;
    addTool(t.id);
    return true;
  }

  void addTool(String id) {
    inventory[id] = (inventory[id] ?? 0) + 1;
    _save();
  }

  bool useTool(String id) {
    final n = inventory[id] ?? 0;
    if (n <= 0) return false;
    inventory[id] = n - 1;
    _save();
    return true;
  }
}

class Ads {
  // معرف إعلان المكافأة التجريبي الرسمي من Google — استبدله بمعرفك قبل النشر
  static const _unitId = 'ca-app-pub-3940256099942544/5224354917';
  static RewardedAd? _ad;
  static bool _loading = false;

  static Future<void> init() async {
    try {
      await MobileAds.instance.initialize();
      await load();
    } catch (e) {
      debugPrint('Ads init failed: $e');
    }
  }

  static Future<void> load() async {
    if (_ad != null || _loading) return;
    _loading = true;
    try {
      await RewardedAd.load(
        adUnitId: _unitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _ad = ad;
            _loading = false;
          },
          onAdFailedToLoad: (_) => _loading = false,
        ),
      );
    } catch (e) {
      _loading = false;
      debugPrint('Ad load failed: $e');
    }
  }

  /// يعيد true إذا استحق اللاعب المكافأة. يعرض رسالة عند الفشل.
  static Future<bool> reward(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String m) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(m)));
    }

    if (_ad == null) {
      say('جارٍ تحميل الإعلان…');
      await load();
      for (var i = 0; i < 20 && _ad == null && _loading; i++) {
        await Future.delayed(const Duration(milliseconds: 300));
      }
      messenger.hideCurrentSnackBar();
    }
    final ad = _ad;
    if (ad == null) {
      say('لا يوجد إعلان متاح الآن. تحقق من الإنترنت وحاول مجددًا.');
      return false;
    }
    _ad = null;
    var earned = false;
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!done.isCompleted) done.complete(earned);
        load();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!done.isCompleted) done.complete(false);
        load();
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, __) => earned = true);
    } catch (e) {
      ad.dispose();
      say('تعذر عرض الإعلان.');
      return false;
    }
    return done.future;
  }
}
