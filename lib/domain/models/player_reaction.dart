enum QuickReactionKind {
  thumbsUp('👍', null, 'Класс!'),
  letsTrade('🤝', 'Давай меняться!', 'Давай меняться!'),
  dontOutbid('🔨', 'Не перебивай!', 'Не перебивай!'),
  sweat('😅', null, 'Ой-ой'),
  party('🎉', null, 'Ура!'),
  sad('😢', null, 'Грусть'),
  angry('😠', null, 'Злость'),
  hurryUp('⏳', 'Ходи скорее!', 'Ходи скорее!');

  const QuickReactionKind(this.emoji, this.phrase, this.tooltip);

  final String emoji;
  final String? phrase;
  final String tooltip;

  String get bubbleLabel => phrase != null ? '$emoji $phrase' : emoji;
}

class PlayerReactionEvent {
  const PlayerReactionEvent({
    required this.playerId,
    required this.kind,
    required this.seq,
    required this.createdAtMs,
  });

  factory PlayerReactionEvent.fromJson(Map<String, dynamic> json) {
    final kindIdx = (json['kind'] as int?) ?? 0;
    return PlayerReactionEvent(
      playerId: (json['playerId'] as String?) ?? '',
      kind: QuickReactionKind
          .values[kindIdx.clamp(0, QuickReactionKind.values.length - 1)],
      seq: (json['seq'] as int?) ?? 0,
      createdAtMs: (json['createdAtMs'] as int?) ?? 0,
    );
  }

  final String playerId;
  final QuickReactionKind kind;
  final int seq;
  final int createdAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'playerId': playerId,
        'kind': kind.index,
        'seq': seq,
        'createdAtMs': createdAtMs,
      };
}
