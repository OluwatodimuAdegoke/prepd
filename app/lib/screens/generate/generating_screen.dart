import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../providers/note_jobs.dart';
import '../../services/generation_service.dart';
import '../../services/reminders.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Progress by stage while the note is made. The work itself runs in
/// [NoteJobs]; leaving this page (or "Notify me when ready") lets it carry
/// on and a notification says when it's done.
class GeneratingScreen extends ConsumerStatefulWidget {
  const GeneratingScreen({super.key, required this.topicId, this.only});

  final String topicId;

  /// Just these slides (picked with Select); all waiting slides when null.
  final Set<String>? only;

  @override
  ConsumerState<GeneratingScreen> createState() => _GeneratingScreenState();
}

class _GeneratingScreenState extends ConsumerState<GeneratingScreen> {
  static const _sampleStages = [
    'Reading slides',
    'Finding tables and diagrams',
    'Rebuilding visuals',
    'Writing your note',
  ];
  static const _serverStages = [
    'Uploading slides',
    'Reading slides',
    'Writing your note',
    'Saving',
  ];

  // The work runs in noteJobsProvider, so it carries on if this closes.
  late final NoteJobs _jobs;

  @override
  void initState() {
    super.initState();
    _jobs = ref.read(noteJobsProvider.notifier)..watch(widget.topicId);
    // Providers can't change while the screen is being built.
    Future.microtask(() => _jobs.start(widget.topicId, only: widget.only));
  }

  @override
  void dispose() {
    _jobs.unwatch(widget.topicId);
    super.dispose();
  }

  void _onJob(NoteJob? job) {
    if (job == null || job.running || !mounted) return;
    _jobs.clear(widget.topicId);
    if (job.noteId != null) {
      context.pushReplacement('/keep/${job.noteId}');
    } else {
      final why = Uri.encodeQueryComponent(job.failed!);
      context.pushReplacement('/failed/${widget.topicId}?reason=$why');
    }
  }

  Future<void> _notifyMe() async {
    final reminders = ref.read(remindersProvider);
    final router = GoRouter.of(context);
    await reminders.askPermission();
    if (!mounted) return;
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/');
    }
  }

  NoteJob? get _job => ref.read(noteJobsProvider)[widget.topicId];

  int get _slideCount => _job?.slideIds.length ?? 0;

  bool get _onServer => _job?.onServer ?? false;

  /// 0–1 across the four server stages.
  double get _serverProgress {
    final job = _job;
    final p = job?.job;
    if (job == null) return 0;
    if (p == null) return 0.15 * (job.uploaded / _slideCount.clamp(1, 999));
    return switch (p.stage) {
      JobStage.reading => 0.15 + 0.65 * (p.done / p.total.clamp(1, 999)),
      JobStage.writing => 0.85,
      JobStage.saving => p.status == JobStatus.done ? 1 : 0.95,
    };
  }

  int get _serverStage => switch (_job?.job?.stage) {
    null => 0,
    JobStage.reading => 1,
    JobStage.writing => 2,
    JobStage.saving => 3,
  };

  double get _progress => _job?.sample ?? 0;

  List<String> get _stages => _onServer ? _serverStages : _sampleStages;

  int get _stage => _onServer
      ? _serverStage
      : (_progress * _stages.length).floor().clamp(0, _stages.length - 1);

  double get _shown => _onServer ? _serverProgress : _progress;

  String _detail(int i) {
    if (_onServer) {
      return switch (i) {
        0 => '${_job?.uploaded ?? 0} of $_slideCount',
        1 => '${_job?.job?.done ?? 0} of $_slideCount',
        _ => '',
      };
    }
    return switch (i) {
      0 => '$_slideCount of $_slideCount',
      1 => '2 tables, 2 diagrams',
      2 => '${(((_progress - 0.5) * 4).clamp(0, 1) * 5).round()} of 5',
      _ => '',
    };
  }

  String get _status {
    if (_onServer) {
      if (_job?.job == null && (_job?.uploaded ?? 0) < _slideCount) {
        return 'waiting for upload';
      }
      return 'step ${_stage + 1} of ${_stages.length}';
    }
    final secondsLeft = ((1 - _progress) * 6).ceil();
    return secondsLeft <= 1 ? 'almost done' : 'about $secondsLeft seconds left';
  }

  @override
  Widget build(BuildContext context) {
    final topic = ref.watch(
      libraryProvider.select((l) => l.topic(widget.topicId)),
    );
    ref.watch(noteJobsProvider.select((m) => m[widget.topicId]));
    ref.listen(
      noteJobsProvider.select((m) => m[widget.topicId]),
      (_, job) => _onJob(job),
    );
    return Scaffold(
      body: SafeArea(
        child: ScrollFill(
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back,
                  label: 'Back to topic',
                  onTap: () => context.pop(),
                ),
                Expanded(
                  child: Text(
                    topic?.code ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
            const SizedBox(height: 28),
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Building\n'),
                    TextSpan(
                      text: 'your note',
                      style: TextStyle(color: AppColors.accentText),
                    ),
                  ],
                ),
                style: display(36),
              ),
            ),
            const SizedBox(height: 28),
            AppCard(
              radius: 24,
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '$_slideCount slides',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _status,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _shown.clamp(0, 1),
                      minHeight: 8,
                      backgroundColor: AppColors.border,
                      color: AppColors.accent,
                      semanticsLabel: 'Note progress',
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < _stages.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          _StageDot(done: i < _stage, active: i == _stage),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _stages[i],
                              style: TextStyle(
                                fontWeight: i == _stage
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i > _stage
                                    ? AppColors.muted
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                          if (i <= _stage)
                            Text(
                              _detail(i),
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Spacer(),
            Center(
              child: Text(
                'You can leave this page. We’ll notify you when it’s ready.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Notify me when ready',
              style: PillStyle.light,
              onTap: _notifyMe,
            ),
          ],
        ),
      ),
    );
  }
}

class _StageDot extends StatelessWidget {
  const _StageDot({required this.done, required this.active});

  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (done) {
      return Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: AppColors.accent,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.check, size: 16, color: AppColors.onAccent),
      );
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: active ? AppColors.accent : AppColors.borderStrong,
          width: 2,
        ),
      ),
      alignment: Alignment.center,
      child: active
          ? Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
  }
}
