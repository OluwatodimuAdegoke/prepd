import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// After a note is made: choose what to keep of the slides.
class KeepScreen extends ConsumerStatefulWidget {
  const KeepScreen({super.key, required this.noteId});

  final String noteId;

  @override
  ConsumerState<KeepScreen> createState() => _KeepScreenState();
}

class _KeepScreenState extends ConsumerState<KeepScreen> {
  KeepChoice _choice = KeepChoice.slides;
  bool _deleteGallery = true;
  bool _remember = false;

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final note = lib.note(widget.noteId);
    if (note == null) {
      return const Scaffold(body: Center(child: Text('Note not found')));
    }
    final topic = lib.topic(note.topicId);
    final fromGallery = lib.slides
        .where((s) => s.noteId == note.id && s.fromGallery)
        .length;
    final sizeMb = (note.slideCount * 0.1).toStringAsFixed(1);

    final options = [
      (
        KeepChoice.slides,
        'Keep slides',
        'about $sizeMb MB',
        'Small previews, so any line can show the slide it came from.',
      ),
      (
        KeepChoice.textOnly,
        'Text only',
        'about ${note.slideCount * 2} KB',
        'Keep just the words from each slide. Almost no space.',
      ),
      (
        KeepChoice.noteOnly,
        'Note only',
        '0 KB',
        'Delete the slides. Sources show as removed.',
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check, color: AppColors.onAccent, size: 28),
            ),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              child: Text('Your note is ready', style: display(30)),
            ),
            const SizedBox(height: 6),
            Text(
              '${note.title} · ${note.slideCount} slides became ${note.sections.length} sections'
              '${note.contents.isEmpty ? '' : ', ${note.contents}'}.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            SectionLabel('What should we keep?', color: AppColors.accent),
            const SizedBox(height: 10),
            RadioGroup<KeepChoice>(
              groupValue: _choice,
              onChanged: (v) => setState(() => _choice = v!),
              child: Column(
                children: [
                  for (final (value, title, size, body) in options)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        radius: 18,
                        border: BorderSide(
                          color: _choice == value
                              ? AppColors.accent
                              : Colors.transparent,
                          width: 2,
                        ),
                        padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
                        onTap: () => setState(() => _choice = value),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Radio<KeepChoice>(
                              value: value,
                              activeColor: AppColors.accent,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          size,
                                          style: TextStyle(
                                            color: AppColors.muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      body,
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (fromGallery > 0) ...[
              const SizedBox(height: 4),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.borderStrong),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: CheckboxListTile(
                  value: _deleteGallery,
                  onChanged: (v) => setState(() => _deleteGallery = v!),
                  activeColor: AppColors.accent,
                  checkColor: AppColors.onAccent,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Delete $fromGallery photos from my gallery',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'You imported these. Your phone will ask you to confirm. '
                    'Photos taken in the app never reach your gallery.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _remember,
              onChanged: (v) => setState(() => _remember = v!),
              activeColor: AppColors.accent,
              checkColor: AppColors.onAccent,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text('Remember this for ${topic?.code ?? 'this topic'}'),
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Open note',
              onTap: () {
                ref.read(libraryProvider.notifier).setKeep(note.id, _choice);
                if (fromGallery > 0 && _deleteGallery) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Asked your phone to delete $fromGallery photos',
                      ),
                    ),
                  );
                }
                context.pushReplacement('/note/${note.id}');
              },
            ),
          ],
        ),
      ),
    );
  }
}
