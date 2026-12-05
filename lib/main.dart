import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final store = Store();
  await store.load();
  Ads.init();
  runApp(MaterialApp(
    title: 'عدّاء المكعبات',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xFF39FF6A),
      scaffoldBackgroundColor: const Color(0xFF07120C),
    ),
    builder: (_, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: MenuScreen(store),
  ));
}

Widget coinChip(int coins) => Chip(
      avatar: const Icon(Icons.monetization_on, color: Color(0xFFFFD23F)),
      label: Text('$coins'),
    );

class MenuScreen extends StatelessWidget {
  final Store store;
  const MenuScreen(this.store, {super.key});

  void _open(BuildContext c, Widget page) =>
      Navigator.push(c, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('عدّاء المكعبات',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF39FF6A))),
                          const Text('اهرب من الشرطي الهاكر!',
                              textAlign: TextAlign.center),
                          SizedBox(
                            height: 220,
                            child: CustomPaint(painter: SkinPainter(store.skin)),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              coinChip(store.coins),
                              const SizedBox(width: 8),
                              Chip(label: Text('أفضل نتيجة: ${store.best}')),
                            ],
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => _open(context, GameScreen(store)),
                            icon: const Icon(Icons.play_arrow),
                            label: const Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('العب', style: TextStyle(fontSize: 22)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.tonalIcon(
                            onPressed: () => _open(context, ShopScreen(store)),
                            icon: const Icon(Icons.store),
                            label: const Text('المتجر'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () async {
                              if (await Ads.reward(context)) {
                                store.addCoins(coinsPerAd);
                              }
                            },
                            icon: const Icon(Icons.ondemand_video),
                            label: const Text('شاهد إعلانًا: +$coinsPerAd عملة'),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'اسحب يمينًا ويسارًا للتنقل، للأعلى للقفز، وللأسفل للانزلاق',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white60),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ShopScreen extends StatefulWidget {
  final Store store;
  const ShopScreen(this.store, {super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  bool _busy = false;
  Store get store => widget.store;

  void _buy(bool ok) {
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('عملاتك لا تكفي')));
    }
  }

  Future<void> _watch(VoidCallback onReward) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await Ads.reward(context);
    if (ok) onReward();
    if (mounted) setState(() => _busy = false);
  }

  Widget _skinCard(Skin s) {
    final owned = store.owned.contains(s.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(
              width: 70,
              height: 100,
              child: CustomPaint(painter: SkinPainter(s))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: const TextStyle(fontSize: 20)),
                const SizedBox(height: 8),
                if (owned)
                  FilledButton(
                    onPressed: store.selected == s.id
                        ? null
                        : () => store.select(s.id),
                    child: Text(store.selected == s.id ? 'مُستخدم' : 'استخدم'),
                  )
                else
                  Wrap(spacing: 8, children: [
                    FilledButton.icon(
                      onPressed: () => _buy(store.buySkin(s)),
                      icon: const Icon(Icons.monetization_on),
                      label: Text('${s.price}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _watch(() => store.watchedForSkin(s)),
                      icon: const Icon(Icons.ondemand_video),
                      label: Text('${store.adProgress[s.id] ?? 0}/${s.ads}'),
                    ),
                  ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _toolCard(Tool t) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(t.icon, color: t.color, size: 36),
              title: Text('${t.name}  (لديك ${store.inventory[t.id] ?? 0})'),
              subtitle: Text(t.info),
            ),
            Wrap(spacing: 8, children: [
              FilledButton.icon(
                onPressed: () => _buy(store.buyTool(t)),
                icon: const Icon(Icons.monetization_on),
                label: Text('${t.price}'),
              ),
              OutlinedButton.icon(
                onPressed:
                    _busy ? null : () => _watch(() => store.addTool(t.id)),
                icon: const Icon(Icons.ondemand_video),
                label: const Text('مجانًا بإعلان'),
              ),
            ]),
          ]),
        ),
      );

  Widget _list(List<Widget> children) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(padding: const EdgeInsets.all(12), children: children),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: const Text('المتجر'),
            actions: [coinChip(store.coins), const SizedBox(width: 12)],
            bottom: const TabBar(
                tabs: [Tab(text: 'السكنات'), Tab(text: 'الأدوات')]),
          ),
          body: TabBarView(children: [
            _list(skins.map(_skinCard).toList()),
            _list(tools.map(_toolCard).toList()),
          ]),
        ),
      ),
    );
  }
}
