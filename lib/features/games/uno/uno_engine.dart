import 'dart:math';

enum UnoColor { red, yellow, green, blue, wild }

class UnoCard {
  final String id;
  final UnoColor color;
  final String value;

  const UnoCard({required this.id, required this.color, required this.value});

  bool get isWild => color == UnoColor.wild;
  bool get isAction => const ['skip', 'reverse', 'draw2'].contains(value);

  Map<String, dynamic> toJson() => {
    'id': id, 'color': color.index, 'value': value,
  };

  factory UnoCard.fromJson(Map<String, dynamic> json) => UnoCard(
    id: json['id'] as String,
    color: UnoColor.values[json['color'] as int],
    value: json['value'] as String,
  );
}

class UnoPlayer {
  final String uid;
  final String name;
  const UnoPlayer({required this.uid, required this.name});
}

class UnoState {
  final List<UnoPlayer> players;
  final Map<String, List<UnoCard>> hands;
  final List<UnoCard> drawPile;
  final List<UnoCard> discardPile;
  final int turnIndex;
  final int direction;
  final UnoColor activeColor;
  final String? winnerUid;
  final bool awaitingDrawDecision;
  final String? unoCalledBy;

  const UnoState({
    required this.players,
    required this.hands,
    required this.drawPile,
    required this.discardPile,
    required this.turnIndex,
    required this.direction,
    required this.activeColor,
    this.winnerUid,
    this.awaitingDrawDecision = false,
    this.unoCalledBy,
  });

  UnoPlayer get currentPlayer => players[turnIndex];
  UnoCard get topCard => discardPile.last;
  bool get isFinished => winnerUid != null;
}

class _UnoDrawResult {
  final Map<String, List<UnoCard>> hands;
  final List<UnoCard> drawPile;
  final List<UnoCard> discardPile;
  const _UnoDrawResult(this.hands, this.drawPile, this.discardPile);
}

class UnoRuleException implements Exception {
  final String code;
  const UnoRuleException(this.code);
  @override
  String toString() => 'UnoRuleException($code)';
}

/// Pure UNO rules engine. It contains no Firebase/Supabase or UI dependencies.
class UnoEngine {
  static UnoState start(List<UnoPlayer> players, {Random? random}) {
    if (players.length < 2 || players.length > 6) {
      throw const UnoRuleException('players_count');
    }
    if (players.map((p) => p.uid).toSet().length != players.length) {
      throw const UnoRuleException('duplicate_player');
    }

    final rng = random ?? Random.secure();
    final deck = <UnoCard>[];
    var serial = 0;
    for (final color in [UnoColor.red, UnoColor.yellow, UnoColor.green, UnoColor.blue]) {
      deck.add(UnoCard(id: 'c${serial++}', color: color, value: '0'));
      for (var n = 1; n <= 9; n++) {
        deck.add(UnoCard(id: 'c${serial++}', color: color, value: '$n'));
        deck.add(UnoCard(id: 'c${serial++}', color: color, value: '$n'));
      }
      for (final action in ['skip', 'reverse', 'draw2']) {
        deck.add(UnoCard(id: 'c${serial++}', color: color, value: action));
        deck.add(UnoCard(id: 'c${serial++}', color: color, value: action));
      }
    }
    for (var i = 0; i < 4; i++) {
      deck.add(UnoCard(id: 'c${serial++}', color: UnoColor.wild, value: 'wild'));
      deck.add(UnoCard(id: 'c${serial++}', color: UnoColor.wild, value: 'wild4'));
    }
    deck.shuffle(rng);

    final hands = <String, List<UnoCard>>{
      for (final player in players) player.uid: <UnoCard>[],
    };
    for (var i = 0; i < 7; i++) {
      for (final player in players) {
        hands[player.uid]!.add(deck.removeLast());
      }
    }
    // Start with a number card so no action is applied before the first turn.
    var first = deck.removeLast();
    while (first.isWild || first.isAction) {
      deck.insert(0, first);
      first = deck.removeLast();
    }
    return UnoState(
      players: List.unmodifiable(players),
      hands: hands,
      drawPile: deck,
      discardPile: [first],
      turnIndex: 0,
      direction: 1,
      activeColor: first.color,
    );
  }

  static bool canPlay(UnoState state, UnoCard card) {
    if (state.isFinished || state.awaitingDrawDecision) return false;
    if (!(state.hands[state.currentPlayer.uid] ?? []).any((c) => c.id == card.id)) return false;
    return card.isWild || card.color == state.activeColor || card.value == state.topCard.value;
  }

  static UnoState play(UnoState state, String uid, String cardId, {UnoColor? chosenColor}) {
    _requireTurn(state, uid);
    final hand = List<UnoCard>.from(state.hands[uid]!);
    final index = hand.indexWhere((c) => c.id == cardId);
    if (index < 0) throw const UnoRuleException('card_not_owned');
    final card = hand[index];
    if (!canPlay(state, card)) throw const UnoRuleException('illegal_move');
    if (card.isWild && (chosenColor == null || chosenColor == UnoColor.wild)) {
      throw const UnoRuleException('choose_color');
    }
    if (!card.isWild && chosenColor != null) {
      throw const UnoRuleException('unexpected_color');
    }

    hand.removeAt(index);
    final hands = _copyHands(state.hands)..[uid] = hand;
    final discard = [...state.discardPile, card];
    if (hand.isEmpty) {
      return _copy(state, hands: hands, discardPile: discard, winnerUid: uid,
        activeColor: card.isWild ? chosenColor! : card.color);
    }

    var direction = state.direction;
    var step = 1;
    if (card.value == 'reverse') {
      direction = -direction;
      if (state.players.length == 2) step = 2;
    } else if (card.value == 'skip') {
      step = 2;
    } else if (card.value == 'draw2' || card.value == 'wild4') {
      final target = _nextIndex(state.turnIndex, 1, direction, state.players.length);
      final targetUid = state.players[target].uid;
      final updated = _drawCards(hands, state.drawPile, state.discardPile, targetUid,
        card.value == 'draw2' ? 2 : 4);
      return _copy(state, hands: updated.hands, drawPile: updated.drawPile,
        discardPile: [...updated.discardPile, card],
        turnIndex: _nextIndex(target, 1, direction, state.players.length),
        direction: direction,
        activeColor: card.isWild ? chosenColor! : card.color,
        awaitingDrawDecision: false);
    }

    return _copy(state, hands: hands, discardPile: discard,
      turnIndex: _nextIndex(state.turnIndex, step, direction, state.players.length),
      direction: direction,
      activeColor: card.isWild ? chosenColor! : card.color,
      awaitingDrawDecision: false);
  }

  static UnoState draw(UnoState state, String uid) {
    _requireTurn(state, uid);
    if (state.awaitingDrawDecision) {
      throw const UnoRuleException('already_drew');
    }
    final updated = _drawCards(_copyHands(state.hands), state.drawPile,
      state.discardPile, uid, 1);
    return _copy(state, hands: updated.hands, drawPile: updated.drawPile,
      discardPile: updated.discardPile, awaitingDrawDecision: true);
  }

  static UnoState playDrawnCard(UnoState state, String uid, String cardId,
      {UnoColor? chosenColor}) {
    _requireTurn(state, uid);
    if (!state.awaitingDrawDecision) throw const UnoRuleException('must_draw_first');
    return play(_copy(state, awaitingDrawDecision: false), uid, cardId,
      chosenColor: chosenColor);
  }

  static UnoState pass(UnoState state, String uid) {
    _requireTurn(state, uid);
    if (!state.awaitingDrawDecision) throw const UnoRuleException('nothing_to_pass');
    return _copy(state, turnIndex: _nextIndex(state.turnIndex, 1,
      state.direction, state.players.length), awaitingDrawDecision: false);
  }

  static UnoState _copy(UnoState s, {
    Map<String, List<UnoCard>>? hands,
    List<UnoCard>? drawPile,
    List<UnoCard>? discardPile,
    int? turnIndex,
    int? direction,
    UnoColor? activeColor,
    String? winnerUid,
    bool? awaitingDrawDecision,
  }) => UnoState(
    players: s.players,
    hands: hands ?? s.hands,
    drawPile: drawPile ?? s.drawPile,
    discardPile: discardPile ?? s.discardPile,
    turnIndex: turnIndex ?? s.turnIndex,
    direction: direction ?? s.direction,
    activeColor: activeColor ?? s.activeColor,
    winnerUid: winnerUid ?? s.winnerUid,
    awaitingDrawDecision: awaitingDrawDecision ?? s.awaitingDrawDecision,
    unoCalledBy: s.unoCalledBy,
  );

  static Map<String, List<UnoCard>> _copyHands(Map<String, List<UnoCard>> source) =>
    {for (final entry in source.entries) entry.key: List<UnoCard>.from(entry.value)};

  static _UnoDrawResult _drawCards(
    Map<String, List<UnoCard>> hands, List<UnoCard> draw, List<UnoCard> discard,
    String uid, int count) {
    var pile = List<UnoCard>.from(draw);
    var waste = List<UnoCard>.from(discard);
    for (var i = 0; i < count; i++) {
      if (pile.isEmpty) {
        if (waste.length <= 1) throw const UnoRuleException('deck_empty');
        final top = waste.removeLast();
        pile = waste..shuffle();
        waste = [top];
      }
      hands[uid]!.add(pile.removeLast());
    }
    return _UnoDrawResult(hands, pile, waste);
  }

  static int _nextIndex(int current, int steps, int direction, int count) =>
    (current + steps * direction) % count < 0
      ? (current + steps * direction) % count + count
      : (current + steps * direction) % count;

  static void _requireTurn(UnoState state, String uid) {
    if (state.isFinished) throw const UnoRuleException('game_finished');
    if (state.currentPlayer.uid != uid) throw const UnoRuleException('not_your_turn');
  }
}
