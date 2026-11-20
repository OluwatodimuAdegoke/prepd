import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers/library_provider.dart';
import 'screens/auth/sign_in_screen.dart';
import 'screens/calendar/calendar_screen.dart';
import 'screens/courses/course_screen.dart';
import 'screens/courses/courses_screen.dart';
import 'screens/deadline/deadline_screen.dart';
import 'screens/deadline/edit_deadline_screen.dart';
import 'screens/setup/course_form_screen.dart';
import 'screens/setup/syllabus_review_screen.dart';
import 'screens/setup/term_setup_screen.dart';
import 'screens/setup/terms_screen.dart';
import 'screens/today/today_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/generate/failed_screen.dart';
import 'screens/generate/generating_screen.dart';
import 'screens/generate/keep_screen.dart';
import 'screens/library/library_screen.dart';
import 'screens/note/block_editors.dart';
import 'screens/note/edit_diagram_screen.dart';
import 'screens/note/note_screen.dart';
import 'screens/search/search_screen.dart';
import 'services/syllabus_reader.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/snap/snap_screen.dart';
import 'screens/study/flashcard_screen.dart';
import 'screens/study/focus_screen.dart';
import 'screens/topic/new_topic_screen.dart';
import 'screens/topic/topic_screen.dart';
import 'widgets/main_shell.dart';

final _authPaths = {'/welcome', '/sign-in'};

final routerProvider = Provider<GoRouter>((ref) {
  final authChanged = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, _) => authChanged.value++);
  ref.onDispose(authChanged.dispose);

  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: authChanged,
    redirect: (context, state) {
      final signedIn = ref.read(authProvider);
      final onAuth = _authPaths.contains(state.matchedLocation);
      if (!signedIn && !onAuth) return '/welcome';
      if (signedIn && onAuth) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/courses',
                builder: (_, _) => const CoursesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (_, _) => const CalendarScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/study',
                builder: (_, s) =>
                    StudyTab(deadlineId: s.uri.queryParameters['deadline']),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/library',
        builder: (_, _) => const WithNav(tab: 1, child: LibraryScreen()),
      ),
      GoRoute(
        path: '/term',
        builder: (_, s) => TermSetupScreen(
          thenAddCourse: s.uri.queryParameters['next'] == 'course',
          termId: s.uri.queryParameters['id'],
          createNew: s.uri.queryParameters['new'] == '1',
        ),
      ),
      GoRoute(path: '/terms', builder: (_, _) => const TermsScreen()),
      GoRoute(path: '/course/add', builder: (_, _) => const CourseFormScreen()),
      GoRoute(
        path: '/course/review',
        builder: (_, state) =>
            SyllabusReviewScreen(result: state.extra as SyllabusResult?),
      ),
      GoRoute(
        path: '/course/:id',
        builder: (_, s) => WithNav(
          tab: 1,
          child: CourseScreen(topicId: s.pathParameters['id']!),
        ),
        routes: [
          GoRoute(
            path: 'edit',
            pageBuilder: (_, s) => MaterialPage(
              fullscreenDialog: true,
              child: CourseFormScreen(topicId: s.pathParameters['id']),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/deadline/new',
        pageBuilder: (_, s) => MaterialPage(
          fullscreenDialog: true,
          child: EditDeadlineScreen(
            courseId: s.uri.queryParameters['course'],
            date: DateTime.tryParse(s.uri.queryParameters['date'] ?? ''),
          ),
        ),
      ),
      GoRoute(
        path: '/deadline/:id',
        builder: (_, s) => WithNav(
          tab: 2,
          child: DeadlineScreen(deadlineId: s.pathParameters['id']!),
        ),
        routes: [
          GoRoute(
            path: 'edit',
            pageBuilder: (_, s) => MaterialPage(
              fullscreenDialog: true,
              child: EditDeadlineScreen(deadlineId: s.pathParameters['id']),
            ),
          ),
        ],
      ),
      GoRoute(path: '/topic/new', builder: (_, _) => const NewTopicScreen()),
      GoRoute(
        path: '/topic/:id',
        builder: (_, s) => WithNav(
          tab: 1,
          child: TopicScreen(topicId: s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/snap/:topicId',
        pageBuilder: (_, s) => MaterialPage(
          fullscreenDialog: true,
          child: SnapScreen(topicId: s.pathParameters['topicId']!),
        ),
      ),
      GoRoute(
        path: '/generating/:topicId',
        builder: (_, s) => GeneratingScreen(
          topicId: s.pathParameters['topicId']!,
          only: s.uri.queryParameters['slides']?.split(',').toSet(),
        ),
      ),
      GoRoute(
        path: '/failed/:topicId',
        builder: (_, s) => FailedScreen(
          topicId: s.pathParameters['topicId']!,
          reason: s.uri.queryParameters['reason'],
        ),
      ),
      GoRoute(
        path: '/keep/:noteId',
        builder: (_, s) => KeepScreen(noteId: s.pathParameters['noteId']!),
      ),
      GoRoute(
        path: '/note/:id',
        builder: (_, s) => NoteScreen(noteId: s.pathParameters['id']!),
        routes: [
          for (final (kind, build) in <(String, Widget Function(BlockTarget))>[
            ('table', (t) => TableEditorScreen(target: t)),
            ('math', (t) => MathEditorScreen(target: t)),
            ('code', (t) => CodeEditorScreen(target: t)),
          ])
            GoRoute(
              path: '$kind/:blockId',
              pageBuilder: (_, s) => MaterialPage(
                fullscreenDialog: true,
                child: build(
                  BlockTarget(
                    noteId: s.pathParameters['id']!,
                    blockId: s.pathParameters['blockId']!,
                    afterId: s.uri.queryParameters['after'],
                    section: int.tryParse(
                      s.uri.queryParameters['section'] ?? '',
                    ),
                  ),
                ),
              ),
            ),
          GoRoute(
            path: 'diagram/:blockId',
            builder: (_, s) => EditDiagramScreen(
              noteId: s.pathParameters['id']!,
              blockId: s.pathParameters['blockId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/flashcards',
        builder: (_, s) =>
            FlashcardScreen(noteId: s.uri.queryParameters['note']),
      ),
      GoRoute(
        path: '/search',
        builder: (_, _) => const WithNav(tab: 0, child: SearchScreen()),
      ),
    ],
  );
});
