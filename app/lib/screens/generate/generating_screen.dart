import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../services/generation_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Progress by stage while the note is made. Signed in, this waits for the
/// slides to upload, starts a job on the server and follows it; otherwise
/// (preview, or sample slides with no photo) it makes a sample note here.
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

  Timer? _timer;
  double _progress = 0;
  late final List<String> _slideIds;

  // On the server (null in preview, or for sample slides with no photo).
  GenerationService? _server;
  bool _started = false;
  int _uploaded = 0;
  JobProgress? _job;
  StreamSubscription<JobProgress>? _jobSub;
  ProviderSubscription<LibraryState>? _libSub;

  int get _slideCount => _slideIds.length;

  @override
  void initState() {
    super.initState();
    final waiting = ref
        .read(libraryProvider)
        .waitingFor(widget.topicId)
        .where((s) => widget.only == null || widget.only!.contains(s.id));
    final photos = [
      for (final s in waiting)
        if (s.hash != null) s.id,
    ];
    _server = photos.isEmpty ? null : ref.read(generationServiceProvider);
    _slideIds = _server == null ? [for (final s in waiting) s.id] : photos;

    if (_server == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 60), (_) => _tick());
    } else {
      _libSub = ref.listenManual(
        libraryProvider,
        (_, lib) => _onLibrary(lib),
        fireImmediately: true,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _jobSub?.cancel();
    _libSub?.close();
    super.dispose();
  }

  // ---- Server ----------------------------------------------------------

  void _onLibrary(LibraryState lib) {
    final noteId = _job?.noteId;
    if (noteId != null) {
      // The note arrives through the library's own sync; open it then.
      if (lib.note(noteId) != null) _finish(noteId);
      return;
    }
    if (_started) return;
    final uploaded = lib.slides
        .where((s) => _slideIds.contains(s.id) && s.storagePath != null)
        .length;
    if (uploaded != _uploaded) setState(() => _uploaded = uploaded);
    if (uploaded == _slideCount) _start();
  }

  Future<void> _start() async {
    _started = true;
    try {
      final jobId = await _server!.start(widget.topicId, _slideIds);
      if (!mounted) return;
      _jobSub = _server!.watch(jobId).listen(_onJob, onError: _fail);
    } catch (e) {
      _fail(e);
    }
  }

  void _onJob(JobProgress job) {
    if (!mounted) return;
    setState(() => _job = job);
    switch (job.status) {
      case JobStatus.failed:
        _fail(job.error ?? 'Something went wrong on our side.');
      case JobStatus.done:
        _onLibrary(ref.read(libraryProvider));
      default:
    }
  }

  void _fail(Object reason) {
    if (!mounted) return;
    _jobSub?.cancel();
    final why = Uri.encodeQueryComponent(reason.toString());
    context.pushReplacement('/failed/${widget.topicId}?reason=$why');
  }

  void _finish(String noteId) {
    if (!mounted) return;
    _libSub?.close();
    _libSub = null;
    _jobSub?.cancel();
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(notesLeft: (s.notesLeft - 1).clamp(0, 99)));
    context.pushReplacement('/keep/$noteId');
  }

  /// 0–1 across the four server stages.
  double get _serverProgress {
    final job = _job;
    if (job == null) return 0.15 * (_uploaded / _slideCount);
    return switch (job.stage) {
      JobStage.reading => 0.15 + 0.65 * (job.done / job.total.clamp(1, 999)),
      JobStage.writing => 0.85,
      JobStage.saving => job.status == JobStatus.done ? 1 : 0.95,
    };
  }

  int get _serverStage {
    final job = _job;
    if (job == null) return 0;
    return switch (job.stage) {
      JobStage.reading => 1,
      JobStage.writing => 2,
      JobStage.saving => 3,
    };
  }

  // ---- Sample (no server) ----------------------------------------------

  void _tick() {
    final settings = ref.read(settingsProvider);
    setState(() => _progress += 0.01);
    if (settings.simulateFailure && _progress >= 0.55) {
      _timer?.cancel();
      context.pushReplacement('/failed/${widget.topicId}');
      return;
    }
    if (_progress >= 1) {
      _timer?.cancel();
      final note = ref
          .read(libraryProvider.notifier)
          .generate(widget.topicId, only: widget.only);
      ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(notesLeft: (s.notesLeft - 1).clamp(0, 99)));
      context.pushReplacement('/keep/${note.id}');
    }
  }

  List<String> get _stages => _server == null ? _sampleStages : _serverStages;

  int get _stage => _server != null
      ? _serverStage
      : (_progress * _stages.length).floor().clamp(0, _stages.length - 1);

  double get _shown => _server == null ? _progress : _serverProgress;

  String _detail(int i) {
    if (_server != null) {
      return switch (i) {
        0 => '$_uploaded of $_slideCount',
        1 => '${_job?.done ?? 0} of $_slideCount',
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
    if (_server != null) {
      if (_job == null && _uploaded < _slideCount) {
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
                'You can close the app. We’ll notify you when it’s ready.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Notify me when ready',
              style: PillStyle.light,
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('We’ll notify you when the note is ready'),
                  ),
                );
              },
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
