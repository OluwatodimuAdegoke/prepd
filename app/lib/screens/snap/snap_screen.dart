import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/models.dart';
import '../../providers/library_provider.dart';
import '../../services/capture_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../../widgets/slide_image.dart';
import '../../widgets/topic_picker.dart';

/// Camera for shooting slides into a topic. In the frontend phase the
/// viewfinder is simulated: the shutter (or Auto) adds a mock slide.
/// The real camera, edge detection and crop arrive in the backend phase.
class SnapScreen extends ConsumerStatefulWidget {
  const SnapScreen({super.key, required this.topicId});

  final String topicId;

  @override
  ConsumerState<SnapScreen> createState() => _SnapScreenState();
}

class _SnapScreenState extends ConsumerState<SnapScreen> {
  late String _topicId = widget.topicId;
  final _session = <Slide>[];
  bool _auto = true;
  bool _flash = false;
  Timer? _autoTimer;
  int _merged = 0;

  /// A real document scanner exists (phones). Otherwise the simulated
  /// viewfinder below stands in (tests, previews, web).
  late final bool _real = ref.read(captureServiceProvider).canScan;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_real) {
      _auto = false;
      // Go straight to the scanner: snapping is why you opened this.
      WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
    } else {
      _scheduleAuto();
    }
  }

  /// Opens the scanner, then saves every page it returns.
  Future<void> _scan() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final paths = await ref.read(captureServiceProvider).scan();
      if (paths == null || paths.isEmpty) return;
      final result = await ref
          .read(libraryProvider.notifier)
          .addCapturedSlides(_topicId, paths);
      if (!mounted) return;
      setState(() {
        _session.addAll(result.added);
        _merged += result.duplicates;
      });
    } on CaptureFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromGallery() async {
    final paths = await ref.read(captureServiceProvider).pickFromGallery();
    if (paths.isEmpty) return;
    setState(() => _busy = true);
    final result = await ref
        .read(libraryProvider.notifier)
        .addCapturedSlides(_topicId, paths, fromGallery: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _session.addAll(result.added);
      _merged += result.duplicates;
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  void _scheduleAuto() {
    _autoTimer?.cancel();
    if (_auto) {
      _autoTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => _shoot(auto: true),
      );
    }
  }

  void _shoot({bool auto = false}) {
    HapticFeedback.mediumImpact();
    // Every 6th auto shot pretends to be a duplicate that gets merged.
    if (auto && _session.length % 6 == 5) {
      setState(() => _merged++);
      return;
    }
    final slide = ref.read(libraryProvider.notifier).addSlide(_topicId);
    setState(() {
      _session.add(slide);
      _flash = true;
    });
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _flash = false);
    });
  }

  /// Switches where shots go. Slides already taken in this session (and
  /// not yet in a note) move along, so you can snap first and decide after.
  Future<void> _pickTopic() async {
    final picked = await pickTopic(
      context,
      ref,
      current: _topicId,
      title: 'Where should these slides go?',
    );
    if (picked == null || picked == _topicId || !mounted) return;
    final ids = {for (final s in _session) s.id};
    final moved = ids.isEmpty
        ? 0
        : ref.read(libraryProvider.notifier).moveSlides(ids, picked);
    final lib = ref.read(libraryProvider);
    setState(() {
      _topicId = picked;
      for (var i = 0; i < _session.length; i++) {
        _session[i] = lib.slides.firstWhere(
          (s) => s.id == _session[i].id,
          orElse: () => _session[i],
        );
      }
    });
    if (moved > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Moved $moved slide${moved == 1 ? '' : 's'} to ${lib.topic(picked)?.code ?? 'the topic'}',
          ),
        ),
      );
    }
  }

  String _topicLabel(Topic? topic) =>
      topic?.code ?? (_topicId == Topic.inboxId ? 'Unsorted' : '');

  @override
  Widget build(BuildContext context) {
    final topic = ref.watch(libraryProvider.select((l) => l.topic(_topicId)));
    final last = _session.isEmpty ? null : _session.last;
    if (_real) return _scanSession(topic);

    return Scaffold(
      backgroundColor: const Color(0xFF05080F),
      body: Stack(
        children: [
          // Simulated viewfinder: a slide on a wall.
          Positioned.fill(
            bottom: 264,
            child: Container(
              color: const Color(0xFF1A2236),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0015)
                      ..rotateY(-0.16)
                      ..rotateX(0.07),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SlideThumb(
                          kind: SlideKind.values[(_session.length) % 3],
                        ),
                        Positioned.fill(
                          left: -10,
                          top: -10,
                          right: -10,
                          bottom: -10,
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.accent,
                                width: 3,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_flash)
                    Positioned.fill(child: Container(color: Colors.white54)),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleIconButton(
                        icon: Icons.close,
                        label: 'Close camera',
                        onTap: () => context.pop(),
                      ),
                      const Spacer(),
                      Semantics(
                        button: true,
                        label: 'Change topic, currently ${_topicLabel(topic)}',
                        child: Material(
                          color: AppColors.surface,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: _pickTopic,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: topic?.color ?? AppColors.accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _topicLabel(topic),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Icon(Icons.expand_more, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      FilterChip(
                        label: const Text('Auto'),
                        selected: _auto,
                        showCheckmark: false,
                        onSelected: (on) {
                          setState(() => _auto = on);
                          _scheduleAuto();
                        },
                        backgroundColor: AppColors.surface,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _auto ? AppColors.onAccent : AppColors.ink,
                        ),
                        shape: const StadiumBorder(),
                        side: BorderSide.none,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.ground.withValues(alpha: 0.9),
                      border: Border.all(color: AppColors.accent),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _auto
                              ? 'Slide found · capturing when steady'
                              : 'Slide found · tap to shoot',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 264,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.ground,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${_session.length} slides ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: 'in this session',
                                style: TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (_merged > 0)
                          Text(
                            '$_merged duplicate${_merged == 1 ? '' : 's'} merged',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 45,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        children: [
                          for (final s in _session.reversed.take(8))
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Container(
                                width: 60,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: s == last
                                        ? AppColors.accent
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: SlideImage(slide: s, showNumber: false),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        CircleIconButton(
                          icon: Icons.photo_library_outlined,
                          label: 'Add from gallery',
                          onTap: () {
                            ref
                                .read(libraryProvider.notifier)
                                .addSlide(_topicId, fromGallery: true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Added 1 slide from your gallery',
                                ),
                              ),
                            );
                          },
                        ),
                        const Spacer(),
                        Semantics(
                          button: true,
                          label: 'Take photo',
                          child: GestureDetector(
                            onTap: _shoot,
                            child: Container(
                              width: 80,
                              height: 80,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.ink,
                                  width: 4,
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.ink,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        PillButton(
                          label: 'Done',
                          expand: false,
                          onTap: () =>
                              context.pushReplacement('/topic/$_topicId'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Real phones: the scanner is its own full-screen camera, so this screen
  /// is the session around it: what you've shot, Scan more, and Done.
  Widget _scanSession(Topic? topic) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.close,
                    label: 'Close',
                    onTap: () => context.pop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _topicLabel(topic),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _pickTopic,
                    child: Text(
                      'Change topic',
                      style: TextStyle(color: AppColors.accentText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${_session.length} slides ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                    TextSpan(
                      text: 'in this session',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (_merged > 0)
                Text(
                  '$_merged duplicate${_merged == 1 ? '' : 's'} skipped',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: AppColors.danger)),
              ],
              const SizedBox(height: 16),
              Expanded(
                child: _session.isEmpty
                    ? Center(
                        child: Text(
                          _busy
                              ? 'Saving your slides…'
                              : 'Your shots will show here.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      )
                    : GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 4 / 3,
                        children: [
                          for (final s in _session.reversed)
                            SlideImage(slide: s),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.photo_library_outlined,
                    label: 'Add from gallery',
                    onTap: _busy ? null : _fromGallery,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PillButton(
                      label: _busy ? 'Saving…' : 'Scan slides',
                      icon: Icons.document_scanner_outlined,
                      height: 56,
                      onTap: _busy ? null : _scan,
                    ),
                  ),
                  const SizedBox(width: 12),
                  PillButton(
                    label: 'Done',
                    style: PillStyle.light,
                    height: 56,
                    expand: false,
                    onTap: () => context.pushReplacement('/topic/$_topicId'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
