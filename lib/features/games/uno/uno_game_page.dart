import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../platform/game_definition.dart';
import 'uno_repository.dart';

class UnoGamePage extends StatefulWidget {
  final GameSessionArgs args;
  const UnoGamePage({Key? key, required this.args}) : super(key: key);
  @override
  State<UnoGamePage> createState() => _UnoGamePageState();
}

class _UnoGamePageState extends State<UnoGamePage> {
  late final UnoRepository repo = UnoRepository();
  bool busy = false;
  bool startChecked = false;
  String? error;
  String get code => widget.args.roomCode;
  String get uid => widget.args.me.uid;

  @override
  void initState() { super.initState(); _startIfHost(); }

  Future<void> _startIfHost() async {
    if (startChecked) return;
    startChecked = true;
    try {
      final room = await Supabase.instance.client.from('game_rooms')
          .select('host_uid,status,game_type').eq('room_code', code).maybeSingle();
      if (room != null && room['game_type'] == 'uno' &&
          room['status'] == 'waiting' && room['host_uid'] == uid) {
        await repo.start(code);
      }
    } catch (e) { if (mounted) setState(() => error = _errorText(e)); }
  }

  String _errorText(Object e) {
    if (e is PostgrestException) {
      final m = e.message.toLowerCase();
      if (m.contains('not_your_turn')) return 'ليس دورك الآن';
      if (m.contains('illegal_move')) return 'لا يمكن لعب هذه الورقة الآن';
      if (m.contains('already_drew')) return 'سحبت ورقة بالفعل';
      if (m.contains('choose_color')) return 'اختر اللون أولاً';
      if (m.contains('cannot_start')) return 'لا يمكن بدء المباراة قبل اكتمال اللاعبين';
      if (m.contains('not_room_player')) return 'أنت لست عضواً في هذه الغرفة';
      if (m.contains('must_play_drawn_card')) return 'بعد السحب يمكنك لعب الورقة التي سحبتها فقط أو تمرير الدور';
      return e.message;
    }
    return 'تعذر تنفيذ الحركة. تحقق من اتصالك وحاول مجدداً.';
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try { await action(); }
    catch (e) { if (mounted) setState(() => error = _errorText(e)); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Color paint(String? c) {
    switch (c) {
      case 'red': return const Color(0xffe53935);
      case 'yellow': return const Color(0xffffca28);
      case 'green': return const Color(0xff43a047);
      case 'blue': return const Color(0xff1e88e5);
      default: return const Color(0xff555555);
    }
  }

  String label(Map<String, dynamic> card) {
    final v = (card['value'] ?? '').toString();
    if (v == 'skip') return 'منع';
    if (v == 'reverse') return 'عكس';
    if (v == 'draw2') return '+2';
    if (v == 'wild') return 'تغيير';
    if (v == 'wild4') return '+4';
    return v;
  }

  Future<void> playCard(Map<String, dynamic> card) async {
    String? chosen;
    if (card['color'] == 'wild') {
      chosen = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff202020),
        title: const Text('اختر اللون', style: TextStyle(color: Colors.white)),
        content: Wrap(spacing: 12, children: [
          for (final c in ['red', 'yellow', 'green', 'blue'])
            InkWell(onTap: () => Navigator.pop(ctx, c),
              child: Container(width: 46, height: 46,
                decoration: BoxDecoration(color: paint(c), borderRadius: BorderRadius.circular(10)))),
        ]),
      ));
      if (chosen == null) return;
    }
    await run(() => repo.play(code, card['id'].toString(), color: chosen));
  }

  Widget cardView(Map<String, dynamic> card, {bool enabled = false}) => GestureDetector(
    onTap: enabled && !busy ? () => playCard(card) : null,
    child: Container(width: 62, height: 92, margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: paint(card['color']?.toString()),
        borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 2)),
      child: Center(child: Text(label(card),
        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
    ),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xff101010),
      appBar: AppBar(backgroundColor: const Color(0xff191919),
        foregroundColor: Colors.white, title: const Text('EGYMT · أونو')),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: repo.watchRoom(code),
        builder: (context, roomSnap) => StreamBuilder<Map<String, dynamic>?>(
          stream: repo.watchMatch(code),
          builder: (context, snap) {
            final match = snap.data;
            if (match == null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(color: Color(0xffff7a18)),
              const SizedBox(height: 14),
              Text(roomSnap.data == null ? 'جارٍ الاتصال بالغرفة...' : 'بانتظار المضيف لبدء المباراة',
                style: const TextStyle(color: Colors.white70)),
              if (error != null) Text(error!, style: const TextStyle(color: Colors.redAccent)),
            ]));
            return _table(match);
          },
        ),
      ),
    ),
  );

  Widget _table(Map<String, dynamic> match) {
    final turn = match['current_turn_uid']?.toString() ?? '';
    final myTurn = turn == uid && match['status'] == 'playing';
    final awaiting = match['awaiting_draw_decision'] == true;
    final top = match['top_card'] is Map
        ? Map<String, dynamic>.from(match['top_card'] as Map) : <String, dynamic>{};
    final counts = match['card_counts'] is Map
        ? Map<String, dynamic>.from(match['card_counts'] as Map) : <String, dynamic>{};

    return Column(children: [
      const SizedBox(height: 12),
      Text('الغرفة ' + code, style: const TextStyle(color: Colors.white54)),
      Expanded(child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.watchPlayers(code),
        builder: (context, snap) {
          final others = (snap.data ?? []).where((p) => p['player_uid'] != uid).toList();
          return Column(children: [
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: others.map((p) {
              final id = p['player_uid'].toString();
              final active = id == turn;
              return Container(padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: active ? const Color(0xff3b2819) : const Color(0xff222222),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: active ? const Color(0xffff7a18) : Colors.white12)),
                child: Text((p['display_name'] ?? 'لاعب').toString() + ' · ' +
                  (counts[id] ?? 0).toString() + ' ورقة',
                  style: const TextStyle(color: Colors.white)));
            }).toList()),
            const Spacer(),
            Container(padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xff202020),
                borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
              child: Column(children: [
                Text(match['status'] == 'finished' ? 'انتهت المباراة' :
                  (myTurn ? 'دورك الآن' : 'بانتظار دور اللاعب الآخر'),
                  style: TextStyle(color: myTurn ? const Color(0xffff7a18) : Colors.white70,
                    fontWeight: FontWeight.bold)),
                const SizedBox(height: 8), cardView(top),
                const Text('اللون الحالي', style: TextStyle(color: Colors.white54, fontSize: 12)),
                Container(width: 30, height: 8, margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(color: paint(match['active_color']?.toString()),
                    borderRadius: BorderRadius.circular(8))),
              ]),
            ),
            const Spacer(),
          ]);
        },
      )),
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.watchOwnHand(code, uid),
        builder: (context, snap) {
          final rows = snap.data ?? [];
          final cards = rows.isNotEmpty && rows.first['cards'] is List
            ? (rows.first['cards'] as List).whereType<Map>()
              .map((c) => Map<String, dynamic>.from(c)).toList()
            : <Map<String, dynamic>>[];
          return Container(width: double.infinity, padding: const EdgeInsets.all(9),
            decoration: const BoxDecoration(color: Color(0xff191919),
              border: Border(top: BorderSide(color: Colors.white12))),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('أوراقك: ' + cards.length.toString(), style: const TextStyle(color: Colors.white70)),
                Text(myTurn ? 'دورك' : 'ليس دورك',
                  style: TextStyle(color: myTurn ? const Color(0xffff7a18) : Colors.white54)),
              ]),
              SizedBox(height: 102, child: ListView(scrollDirection: Axis.horizontal, reverse: true,
                children: cards.asMap().entries.map((entry) => cardView(
                  entry.value,
                  enabled: myTurn && (!awaiting || entry.key == cards.length - 1),
                )).toList())),
              Row(children: [
                Expanded(child: ElevatedButton(
                  onPressed: myTurn && !awaiting && !busy
                    ? () => run(() async { await repo.draw(code); }) : null,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xffff7a18),
                    foregroundColor: Colors.black),
                  child: const Text('اسحب ورقة'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(
                  onPressed: myTurn && awaiting && !busy
                    ? () => run(() async { await repo.pass(code); }) : null,
                  child: const Text('تمرير الدور', style: TextStyle(color: Colors.white)))),
              ]),
              if (error != null) Text(error!, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent)),
              if (match['status'] == 'finished')
                Text('الفائز: ' + (match['winner_uid'] ?? '').toString(),
                  style: const TextStyle(color: Color(0xffff7a18), fontWeight: FontWeight.bold)),
            ]),
          );
        },
      ),
    ]);
  }
}