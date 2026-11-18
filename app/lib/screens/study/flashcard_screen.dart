import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// One card at a time: question, tap to reveal, then rate how well you
/// knew it. Each card links to its slide.
class FlashcardScreen extends ConsumerStatefulWidget {
  const FlashcardScreen({super.key, this.noteId});

  /// Only this note's cards; all due cards when null.
  final String? noteId;

  @override
  ConsumerState<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends ConsumerState<FlashcardScreen> {
  late final List<(Flashcard, Note)> _deck;
  int _index = 0;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    final lib = ref.read(libraryProvider);
    _deck = [
      for (final n in lib.notes)
        if (widget.noteId == null || n.id == widget.noteId)
          for (final c in n.cards)
            if (widget.noteId != null || c.due) (c, n),
    ];
  }

  void _rate(bool again) {
    final (card, _) = _deck[_index];
    ref.read(libraryProvider.notifier).reviewCard(card.id, again: again);
    setState(() {
      if (again) _deck.add(_deck[_index]);
      _index++;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _deck.length;
    return Scaffold(
      body: SafeArea(
        child: ScrollFill(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.close,
                  label: 'End review',
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _deck.isEmpty
                          ? 1
                          : (_index / _deck.length).clamp(0, 1),
                      minHeight: 8,
                      color: AppColors.accent,
                      backgroundColor: AppColors.border,
                      semanticsLabel: 'Review progress',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${_index.clamp(0, _deck.length)} / ${_deck.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Expanded(child: done ? _finished() : _card()),
            if (!done) ...[
              const SizedBox(height: 14),
              if (!_revealed)
                PillButton(
                  label: 'Show answer',
                  onTap: () => setState(() => _revealed = true),
                )
              else ...[
                Text(
                  'How well did you know it?',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (label, next, again, main) in [
                      ('Again', '1 min', true, false),
                      ('Hard', '1 day', false, false),
                      ('Good', '3 days', false, true),
                      ('Easy', '8 days', false, false),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: SizedBox(
                            height: 60,
                            child: FilledButton(
                              onPressed: () => _rate(again),
                              style: FilledButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: main
                                    ? AppColors.ink
                                    : AppColors.surface,
                                foregroundColor: main
                                    ? AppColors.ground
                                    : AppColors.ink,
                                side: main
                                    ? null
                                    : BorderSide(color: AppColors.borderStrong),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    next,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _card() {
    final (card, note) = _deck[_index];
    final topic = ref.read(libraryProvider).topic(note.topicId);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (topic != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: topic.color,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                topic.code,
                style: const TextStyle(
                  color: AppColors.onTopic,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          const SizedBox(height: 18),
          const SectionLabel('Question'),
          const SizedBox(height: 8),
          Text(card.question, style: display(23).copyWith(height: 1.25)),
          if (_revealed) ...[
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 12),
            const SectionLabel('Answer'),
            const SizedBox(height: 8),
            Text(
              card.answer,
              style: const TextStyle(
                fontSize: 19,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const Spacer(),
          AppCard(
            color: AppColors.ground,
            radius: 16,
            padding: const EdgeInsets.all(10),
            onTap: () => showSourceSheet(
              context,
              topicCode: topic?.code ?? '',
              source: SourceRef(card.slide),
              keep: note.keep,
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 64,
                  child: SlideThumb(kind: SlideKind.chart),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'From slide ${card.slide}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${note.title} · ${shortDate(note.createdAt)}',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _finished() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.check, color: AppColors.onAccent, size: 34),
        ),
        const SizedBox(height: 16),
        Text(_deck.isEmpty ? 'Nothing due' : 'Review done', style: display(28)),
        const SizedBox(height: 6),
        Text(
          _deck.isEmpty
              ? 'New cards show up after you generate notes.'
              : 'See you tomorrow for the next batch.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 24),
        PillButton(label: 'Back', expand: false, onTap: () => context.pop()),
      ],
    );
  }
}
