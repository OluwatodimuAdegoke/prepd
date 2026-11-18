import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/library_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Name a topic and pick its color, then go straight to snapping.
class NewTopicScreen extends ConsumerStatefulWidget {
  const NewTopicScreen({super.key});

  @override
  ConsumerState<NewTopicScreen> createState() => _NewTopicScreenState();
}

class _NewTopicScreenState extends ConsumerState<NewTopicScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  int _color = 0;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter a short name, like CSC 414');
      return;
    }
    final topic = ref
        .read(libraryProvider.notifier)
        .addTopic(
          code,
          _name.text.trim().isEmpty ? code : _name.text.trim(),
          AppColors.topicColors[_color],
        );
    context.pushReplacement('/snap/${topic.id}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CircleIconButton(
                icon: Icons.close,
                label: 'Cancel',
                onTap: () => context.pop(),
              ),
            ),
            const SizedBox(height: 20),
            Text('New topic', style: display(30)),
            const SizedBox(height: 6),
            Text(
              'A class, a talk, anything you’ll snap slides from.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            const Text(
              'Short name',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                hintText: 'CSC 414',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Full name (optional)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Operating Systems'),
            ),
            const SizedBox(height: 18),
            const Text('Color', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < AppColors.topicColors.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Semantics(
                      button: true,
                      selected: i == _color,
                      label: 'Color ${i + 1}',
                      child: GestureDetector(
                        onTap: () => setState(() => _color = i),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.topicColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: i == _color
                                  ? AppColors.ink
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 32),
            PillButton(
              label: 'Create and snap',
              icon: Icons.photo_camera_outlined,
              onTap: _create,
            ),
          ],
        ),
      ),
    );
  }
}
