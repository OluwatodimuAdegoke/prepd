import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../services/capture_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/slide_image.dart';
import '../../widgets/topic_picker.dart';

/// One topic: slides waiting for a note, the slide grid, and its notes.
class TopicScreen extends ConsumerStatefulWidget {
  const TopicScreen({super.key, required this.topicId});

  final String topicId;

  @override
  ConsumerState<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends ConsumerState<TopicScreen> {
  int _tab = 0;

  /// Select mode: pick waiting slides to move, delete, or generate from.
  bool _selecting = false;
  final _selected = <String>{};

  void _startSelecting({Iterable<String> all = const []}) => setState(() {
    _selecting = true;
    _tab = 0;
    _selected
      ..clear()
      ..addAll(all);
  });

  void _stopSelecting() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  void _toggle(String id) => setState(
    () => _selected.contains(id) ? _selected.remove(id) : _selected.add(id),
  );

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final topic = lib.topic(widget.topicId);
    if (topic == null) {
      return const Scaffold(
        body: Center(child: Text('This topic was deleted.')),
      );
    }
    final slides = lib.slidesFor(topic.id);
    final waiting = lib.waitingFor(topic.id);
    final notes = lib.notesFor(topic.id);
    final notesLeft = ref.watch(settingsProvider.select((s) => s.notesLeft));

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
              children: [
                Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back,
                      label: 'Back',
                      onTap: () => context.pop(),
                    ),
                    const Spacer(),
                    if (!topic.isInbox)
                      CircleIconButton(
                        icon: Icons.more_horiz,
                        label: 'Topic options',
                        onTap: () => _options(context, topic),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    TopicBadge(topic: topic, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(topic.code, style: display(26)),
                          ),
                          Text(
                            '${topic.name} · ${slides.length} slides · ${notes.length} notes',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (waiting.isNotEmpty && topic.isInbox && !_selecting) ...[
                  AppCard(
                    border: BorderSide(color: AppColors.accent),
                    radius: 22,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${waiting.length} slides waiting for a topic',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pick the ones that belong together and move them to a topic. Notes are made from topics.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        PillButton(
                          label: 'Sort these slides',
                          height: 48,
                          onTap: () =>
                              _startSelecting(all: waiting.map((s) => s.id)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (waiting.isNotEmpty && !topic.isInbox && !_selecting) ...[
                  AppCard(
                    border: BorderSide(color: AppColors.accent),
                    radius: 22,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${waiting.length} new slides ready',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Snapped ${shortDate(waiting.last.capturedAt).toLowerCase()}, '
                          '${clockTime(waiting.last.capturedAt)} to ${clockTime(waiting.first.capturedAt)}.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        PillButton(
                          label: 'Generate note',
                          trailing: '· $notesLeft left this month',
                          height: 48,
                          onTap: () => context.push('/generating/${topic.id}'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _Tabs(
                  index: _tab,
                  labels: [
                    'Slides · ${slides.length}',
                    'Notes · ${notes.length}',
                  ],
                  onChanged: (i) => setState(() => _tab = i),
                ),
                const SizedBox(height: 14),
                if (_tab == 0)
                  ..._slideGrid(slides, waiting, topic)
                else
                  for (final n in notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppCard(
                        radius: 16,
                        onTap: () => context.push('/note/${n.id}'),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    n.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    '${shortDate(n.createdAt)} · ${n.slideCount} slides'
                                    '${n.contents.isEmpty ? '' : ' · ${n.contents}'}',
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: AppColors.muted),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
            if (_selecting)
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: _SelectionBar(
                  count: _selected.length,
                  canGenerate: !topic.isInbox,
                  onMove: _selected.isEmpty ? null : () => _moveSelected(topic),
                  onDelete: _selected.isEmpty ? null : _deleteSelected,
                  onGenerate: _selected.isEmpty
                      ? null
                      : () {
                          final ids = _selected.join(',');
                          _stopSelecting();
                          context.push('/generating/${topic.id}?slides=$ids');
                        },
                ),
              )
            else
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Row(
                  children: [
                    Expanded(
                      child: PillButton(
                        label: 'Import',
                        icon: Icons.file_upload_outlined,
                        style: PillStyle.surface,
                        height: 60,
                        onTap: () => _addFromGallery(context, topic),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PillButton(
                        label: 'Snap more',
                        icon: Icons.photo_camera_outlined,
                        height: 60,
                        onTap: () => context.push('/snap/${topic.id}'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _slideGrid(
    List<Slide> slides,
    List<Slide> waiting,
    Topic topic,
  ) {
    Widget grid(List<Slide> list, {bool selectable = false}) => GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 4 / 3,
      children: [
        for (final s in list)
          _SlideCell(
            slide: s,
            selecting: _selecting && selectable,
            selected: _selected.contains(s.id),
            onTap: _selecting && selectable ? () => _toggle(s.id) : null,
            onLongPress: _selecting
                ? null
                : selectable
                ? () => _startSelecting(all: [s.id])
                : () => _slideMenu(context, s),
          ),
      ],
    );
    final used = slides.where((s) => !s.waiting).toList();
    final allSelected =
        waiting.isNotEmpty && _selected.length == waiting.length;
    return [
      if (waiting.isNotEmpty) ...[
        Row(
          children: [
            Expanded(
              child: SectionLabel(
                _selecting
                    ? '${_selected.length} of ${waiting.length} selected'
                    : topic.isInbox
                    ? 'Waiting for a topic'
                    : 'Not in a note yet',
                color: AppColors.accentText,
              ),
            ),
            if (_selecting) ...[
              TextButton(
                onPressed: () => setState(() {
                  allSelected
                      ? _selected.clear()
                      : _selected.addAll(waiting.map((s) => s.id));
                }),
                child: Text(allSelected ? 'Select none' : 'Select all'),
              ),
              TextButton(
                onPressed: _stopSelecting,
                child: const Text('Cancel'),
              ),
            ] else
              TextButton(
                onPressed: () => _startSelecting(),
                child: const Text('Select'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        grid(waiting, selectable: true),
        const SizedBox(height: 18),
      ],
      if (used.isNotEmpty && !_selecting) ...[
        const SectionLabel('Already in notes'),
        const SizedBox(height: 10),
        grid(used),
      ],
      if (slides.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
            'No slides yet. Tap Snap more to start.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
    ];
  }

  Future<void> _moveSelected(Topic from) async {
    final messenger = ScaffoldMessenger.of(context);
    final to = await pickTopic(
      context,
      ref,
      exclude: from.id,
      title: 'Move ${_selected.length} slides to…',
    );
    if (to == null || !mounted) return;
    final moved = ref.read(libraryProvider.notifier).moveSlides({
      ..._selected,
    }, to);
    final name = ref.read(libraryProvider).topic(to)?.code ?? 'the topic';
    _stopSelecting();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Moved $moved slide${moved == 1 ? '' : 's'} to $name'),
      ),
    );
  }

  Future<void> _deleteSelected() async {
    final n = _selected.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete $n slide${n == 1 ? '' : 's'}?'),
        content: const Text(
          'They’re removed from this phone and your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final lib = ref.read(libraryProvider.notifier);
    for (final id in {..._selected}) {
      lib.deleteSlide(id);
    }
    _stopSelecting();
  }

  Future<void> _addFromGallery(BuildContext context, Topic topic) async {
    final capture = ref.read(captureServiceProvider);
    final lib = ref.read(libraryProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    if (!capture.canScan) {
      // Preview runs: pretend three slide photos were picked.
      for (var i = 0; i < 3; i++) {
        lib.addSlide(topic.id, fromGallery: true);
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('Added 3 slides from your gallery')),
      );
      return;
    }
    final paths = await capture.pickFromGallery();
    if (paths.isEmpty) return;
    final result = await lib.addCapturedSlides(
      topic.id,
      paths,
      fromGallery: true,
    );
    final n = result.added.length;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Added $n slide${n == 1 ? '' : 's'} from your gallery'
          '${result.duplicates > 0 ? ' · ${result.duplicates} already here' : ''}',
        ),
      ),
    );
  }

  void _slideMenu(BuildContext context, Slide slide) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.danger),
              title: Text(
                'Delete slide ${slide.number}',
                style: TextStyle(color: AppColors.danger),
              ),
              onTap: () {
                ref.read(libraryProvider.notifier).deleteSlide(slide.id);
                Navigator.pop(sheet);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _options(BuildContext context, Topic topic) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppColors.danger),
              title: Text(
                'Delete topic',
                style: TextStyle(color: AppColors.danger),
              ),
              subtitle: const Text('Its slides and notes go too'),
              onTap: () async {
                Navigator.pop(sheet);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    backgroundColor: AppColors.surface,
                    title: Text('Delete ${topic.code}?'),
                    content: const Text(
                      'Its slides and notes will be deleted.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: Text(
                          'Delete',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  ref.read(libraryProvider.notifier).deleteTopic(topic.id);
                  context.pop();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.index,
    required this.labels,
    required this.onChanged,
  });

  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == index ? AppColors.fill : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: i == index ? AppColors.ink : AppColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A slide in the grid; in select mode it shows a tick and a highlight.
class _SlideCell extends StatelessWidget {
  const _SlideCell({
    required this.slide,
    required this.selecting,
    required this.selected,
    this.onTap,
    this.onLongPress,
  });

  final Slide slide;
  final bool selecting;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          'Slide ${slide.number}${slide.waiting ? ', not in a note yet' : ''}',
      selected: selecting ? selected : null,
      button: selecting,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Stack(
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 120),
              opacity: selecting && !selected ? 0.45 : 1,
              child: SlideImage(slide: slide),
            ),
            if (selecting)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? AppColors.accent : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              ),
            if (selecting)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? AppColors.accent : Colors.black45,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: selected
                      ? Icon(Icons.check, size: 14, color: AppColors.onAccent)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Actions for the selected slides.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.canGenerate,
    this.onMove,
    this.onDelete,
    this.onGenerate,
  });

  final int count;
  final bool canGenerate;
  final VoidCallback? onMove;
  final VoidCallback? onDelete;
  final VoidCallback? onGenerate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Delete selected',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline, color: AppColors.danger),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: PillButton(
              label: 'Move',
              icon: Icons.drive_file_move_outline,
              style: canGenerate ? PillStyle.outline : PillStyle.accent,
              height: 48,
              onTap: onMove,
            ),
          ),
          if (canGenerate) ...[
            const SizedBox(width: 8),
            Expanded(
              child: PillButton(
                label: count == 0 ? 'Generate' : 'Generate · $count',
                height: 48,
                onTap: onGenerate,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
