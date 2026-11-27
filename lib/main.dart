import 'dart:convert';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        title: 'B-Games',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
        home: const Home(),
      );
}

class Town {
  final String name;
  final int a, b;
  const Town(this.name, this.a, this.b);
}

const towns = [
  Town('Kisangani', 10, 42), Town('Yangambi', 12, 38), Town('Basoko', 15, 34),
  Town('Bumba', 18, 30), Town('Lisala', 22, 26), Town('Mbandaka', 26, 22),
  Town('Lukolela', 30, 18), Town('Bolobo', 35, 15), Town('Kinshasa', 42, 11),
];
const goal = 2000, maxDay = 45;

const achList = {
  'trade': ['🛒 Premier commerce', 'Vends une cargaison.'],
  'kin': ['🏙 Kinshasa !', 'Atteins Kinshasa.'],
  'back': ['🔁 Aller-retour', 'Reviens à Kisangani après Kinshasa.'],
  'pirate': ['🏴 Pillé !', 'Survis à une attaque de pirates.'],
  'rich': ['💰 Marchand', 'Possède 1000 FC.'],
  'luxe': ['⚓ Pirogue de luxe', 'Améliorations au maximum.'],
  'win': ['🏆 Capitaine du fleuve', 'Gagne une partie.'],
  'fast': ['⚡ Éclair', 'Gagne avant le jour 30.'],
};

Future<Set<String>> loadAch() async {
  final p = await SharedPreferences.getInstance();
  return (p.getStringList('ach') ?? []).toSet();
}

void showAch(BuildContext c, Set<String> have) => showDialog(
      context: c,
      builder: (_) => AlertDialog(
        title: Text('Succès ${have.length}/${achList.length}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final e in achList.entries)
              ListTile(
                dense: true,
                leading: Icon(have.contains(e.key) ? Icons.check_circle : Icons.lock_outline,
                    color: have.contains(e.key) ? Colors.green : Colors.grey),
                title: Text(e.value[0]),
                subtitle: Text(e.value[1]),
              ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool hasSave = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => hasSave = p.getString('save') != null);
  }

  Future<void> play(bool fresh) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => Game(fresh: fresh)));
    refresh();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF00796B), Color(0xFF0D47A1)])),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset('assets/icon.png', width: 140, height: 140)),
              const SizedBox(height: 16),
              const Text('B-Games', style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: Colors.white)),
              const Text('Pirogue du Fleuve', style: TextStyle(fontSize: 20, color: Colors.white70)),
              const SizedBox(height: 32),
              SizedBox(
                  width: 240,
                  child: Column(children: [
                    if (hasSave) FilledButton(onPressed: () => play(false), child: const Text('Continuer')),
                    const SizedBox(height: 8),
                    FilledButton.tonal(onPressed: () => play(true), child: const Text('Nouvelle partie')),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                        onPressed: () async => showAch(c, await loadAch()),
                        child: const Text('Succès')),
                  ])),
            ]),
          ),
        ),
      );
}

class Game extends StatefulWidget {
  final bool fresh;
  const Game({super.key, required this.fresh});
  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game> with WidgetsBindingObserver {
  final r = Random();
  final player = AudioPlayer();
  int pos = 0, day = 1, money = 200, fuel = 30, hull = 100, g1 = 0, g2 = 0;
  int j1 = 0, j2 = 0, uM = 0, uH = 0, uC = 0;
  bool muted = false, sold = false, kin = false, pir = false, won = false;
  String? over;
  Set<String> ach = {};
  List<String> log = ['Objectif : $goal FC avant le jour $maxDay.'];

  int get p1 => max(1, towns[pos].a + j1);
  int get p2 => max(1, towns[pos].b + j2);
  int get maxHull => 100 + 25 * uH;
  int get cap => 50 + 20 * uC;
  int get burn => 10 - 2 * uM;
  int cost(int lvl) => 120 * (lvl + 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    player.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) player.pause();
    if (s == AppLifecycleState.resumed && !muted) player.resume();
  }

  Future<void> music() async {
    try {
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(0.5);
      if (!muted) await player.play(AssetSource('music.wav'));
    } catch (_) {}
  }

  Future<void> load() async {
    try {
      ach = await loadAch();
      final p = await SharedPreferences.getInstance();
      final s = p.getString('save');
      if (!widget.fresh && s != null) {
        final m = jsonDecode(s) as Map<String, dynamic>;
        setState(() {
          pos = m['pos']; day = m['day']; money = m['money']; fuel = m['fuel'];
          hull = m['hull']; g1 = m['g1']; g2 = m['g2']; j1 = m['j1']; j2 = m['j2'];
          uM = m['uM'] ?? 0; uH = m['uH'] ?? 0; uC = m['uC'] ?? 0;
          sold = m['sold'] ?? false; kin = m['kin'] ?? false;
          pir = m['pir'] ?? false; won = m['won'] ?? false;
          muted = m['muted'] ?? false; over = m['over'];
          log = List<String>.from(m['log']);
        });
      } else {
        save();
      }
    } catch (_) {}
    music();
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('save', jsonEncode({
        'pos': pos, 'day': day, 'money': money, 'fuel': fuel, 'hull': hull,
        'g1': g1, 'g2': g2, 'j1': j1, 'j2': j2, 'uM': uM, 'uH': uH, 'uC': uC,
        'sold': sold, 'kin': kin, 'pir': pir, 'won': won,
        'muted': muted, 'over': over, 'log': log.take(30).toList(),
      }));
      await p.setStringList('ach', ach.toList());
    } catch (_) {}
  }

  void evalAch() {
    final ok = {
      'trade': sold, 'kin': kin, 'pirate': pir, 'rich': money >= 1000,
      'back': kin && pos == 0, 'luxe': uM == 3 && uH == 3 && uC == 3,
      'win': won, 'fast': won && day < 30,
    };
    for (final e in ok.entries) {
      if (e.value && !ach.contains(e.key)) {
        ach.add(e.key);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Succès : ${achList[e.key]![0]}'), duration: const Duration(seconds: 2)));
        }
      }
    }
  }

  void upd(VoidCallback f) {
    setState(f);
    evalAch();
    save();
  }

  void add(String s) => log.insert(0, s);

  void checkEnd() {
    if (hull <= 0) over = 'Ta pirogue a coulé. Fin de partie.';
    else if (money >= goal) { won = true; over = '🏆 Victoire en $day jours ! Argent : $money FC'; }
    else if (day > maxDay) over = 'Temps écoulé. Score : $money FC';
  }

  void buy(int g) => upd(() {
        final p = g == 1 ? p1 : p2;
        if (g1 + g2 + 5 > cap) return add('Pirogue pleine ($cap max).');
        if (money < p * 5) return add('Pas assez d\'argent.');
        money -= p * 5;
        g == 1 ? g1 += 5 : g2 += 5;
        add('Achat de 5 ${g == 1 ? "manioc" : "sel"} à $p.');
      });

  void sell(int g) => upd(() {
        final p = g == 1 ? p1 : p2;
        if ((g == 1 ? g1 : g2) < 5) return add('Pas assez de cargaison.');
        money += p * 5;
        g == 1 ? g1 -= 5 : g2 -= 5;
        sold = true;
        add('Vente de 5 ${g == 1 ? "manioc" : "sel"} à $p.');
        checkEnd();
      });

  void gas() => upd(() {
        if (money < 30) return add('Pas assez d\'argent.');
        money -= 30; fuel += 10; add('+10 L de carburant.');
      });

  void repair() => upd(() {
        if (money < 20 || hull >= maxHull) return add('Réparation impossible.');
        money -= 20; hull = min(maxHull, hull + 10); add('Coque réparée (+10).');
      });

  void upgrade(int k) => upd(() {
        final lvl = k == 0 ? uM : k == 1 ? uH : uC;
        if (lvl >= 3) return add('Déjà au maximum.');
        if (money < cost(lvl)) return add('Il faut ${cost(lvl)} FC.');
        money -= cost(lvl);
        if (k == 0) uM++;
        if (k == 1) { uH++; hull += 25; }
        if (k == 2) uC++;
        add('Amélioration achetée !');
      });

  void sail(int dir) => upd(() {
        final n = pos + dir;
        if (n < 0 || n >= towns.length) return;
        if (fuel < burn) return add('Carburant insuffisant ($burn L requis).');
        fuel -= burn; day += 2; pos = n;
        if (pos == towns.length - 1) kin = true;
        final e = r.nextInt(100);
        if (e < 15) { final d = 15 - 3 * uH; hull -= d; add('⛈ Orage ! Coque -$d.'); }
        else if (e < 25) {
          final l1 = g1 ~/ 5, l2 = g2 ~/ 5;
          g1 -= l1; g2 -= l2; pir = true; add('🏴 Pirates ! -${l1 + l2} lots.');
        }
        else if (e < 35) { fuel += 5; add('🌊 Bon courant ! +5 L.'); }
        else if (e < 43) { fuel = max(0, fuel - 5); add('🔧 Panne moteur : -5 L.'); }
        else if (e < 51) { hull -= 10; add('🏝 Banc de sable ! Coque -10.'); }
        else if (e < 59) { money = max(0, money - 20); add('🛃 Péage illégal : -20 FC.'); }
        else if (e < 67) { add('🎉 Fête au village : prix avantageux !'); }
        else { add('Navigation calme.'); }
        final bonus = (e >= 59 && e < 67) ? 4 : 0;
        j1 = r.nextInt(7) - 3 + bonus; j2 = r.nextInt(7) - 3 + bonus;
        if (hull > 0) add('Arrivée à ${towns[pos].name}.');
        checkEnd();
      });

  void reset() => upd(() {
        pos = 0; day = 1; money = 200; fuel = 30; hull = 100; g1 = 0; g2 = 0;
        j1 = 0; j2 = 0; uM = 0; uH = 0; uC = 0;
        sold = false; kin = false; pir = false; won = false;
        over = null; log = ['Nouvelle partie !'];
      });

  void toggleMusic() {
    setState(() => muted = !muted);
    muted ? player.pause() : music();
    save();
  }

  void shop() => showDialog(
        context: context,
        builder: (_) => StatefulBuilder(
          builder: (ctx, set) {
            Widget row(String t, int lvl, int k) => ListTile(
                  dense: true,
                  title: Text('$t  (niv. $lvl/3)'),
                  trailing: FilledButton(
                      onPressed: over != null || lvl >= 3 ? null : () { upgrade(k); set(() {}); },
                      child: Text(lvl >= 3 ? 'MAX' : '${cost(lvl)} FC')),
                );
            return AlertDialog(
              title: Text('Chantier naval · $money FC'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                row('🛥 Moteur (−2 L/étape)', uM, 0),
                row('🛡 Coque (+25 PV, moins de dégâts)', uH, 1),
                row('📦 Cale (+20 places)', uC, 2),
              ]),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
            );
          },
        ),
      );

  Widget stat(String t, String v) => Column(children: [
        Text(t, style: const TextStyle(fontSize: 11)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      ]);

  Widget btn(String t, VoidCallback f) =>
      FilledButton.tonal(onPressed: over == null ? f : null, child: Text(t));

  @override
  Widget build(BuildContext c) {
    final last = towns.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pirogue du Fleuve'),
        actions: [
          IconButton(onPressed: () => showAch(c, ach), icon: const Icon(Icons.emoji_events)),
          IconButton(onPressed: shop, icon: const Icon(Icons.build)),
          IconButton(onPressed: toggleMusic, icon: Icon(muted ? Icons.music_off : Icons.music_note)),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          LinearProgressIndicator(value: pos / last, minHeight: 8),
          const SizedBox(height: 8),
          Text('📍 ${towns[pos].name}', style: const TextStyle(fontSize: 20)),
          Text('Manioc : $p1 FC   ·   Sel : $p2 FC'),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            stat('Jour', '$day/$maxDay'), stat('Argent', '$money/$goal'),
            stat('Carb.', '$fuel L'), stat('Coque', '$hull/$maxHull'),
            stat('Cargo', '${g1 + g2}/$cap'),
          ]),
          Text('Manioc: $g1 · Sel: $g2', style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            btn('Acheter manioc', () => buy(1)), btn('Vendre manioc', () => sell(1)),
            btn('Acheter sel', () => buy(2)), btn('Vendre sel', () => sell(2)),
            btn('Carburant +10 (30)', gas), btn('Réparer (20)', repair),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: FilledButton(
                    onPressed: over == null && pos > 0 ? () => sail(-1) : null,
                    child: Text(pos > 0 ? '⬅ ${towns[pos - 1].name}' : '—'))),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton(
                    onPressed: over == null && pos < last ? () => sail(1) : null,
                    child: Text(pos < last ? '${towns[pos + 1].name} ➡' : '—'))),
          ]),
          if (over != null)
            Card(
                color: Colors.amber.shade100,
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(children: [
                      Text(over!, textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, color: Colors.black)),
                      TextButton(onPressed: reset, child: const Text('Rejouer')),
                    ]))),
          const Divider(),
          Expanded(child: ListView(children: [for (final l in log) Text('• $l')])),
        ]),
      ),
    );
  }
}
