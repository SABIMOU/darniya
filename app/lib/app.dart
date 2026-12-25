import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'features/auth_screens.dart';
import 'features/chat_screens.dart';
import 'features/discover_screens.dart';
import 'features/me_screens.dart';
import 'features/requests_screen.dart';
import 'l10n/app_localizations.dart';
import 'widgets/common.dart';

const _public = {'/welcome', '/login', '/register'};

final routerProvider = Provider<GoRouter>((ref) {
  // Le routeur est créé une seule fois ; la session ne fait que relancer la redirection.
  final session = ValueNotifier(ref.read(sessionProvider));
  ref.listen(sessionProvider, (_, next) => session.value = next);

  final router = GoRouter(
    initialLocation: '/discover',
    refreshListenable: session,
    redirect: (_, state) {
      if (session.value.isLoading) return '/starting';
      final path = state.matchedLocation;
      if (session.value.value == null) return _public.contains(path) ? null : '/welcome';
      return _public.contains(path) || path == '/starting' ? '/discover' : null;
    },
    routes: [
      GoRoute(
        path: '/starting',
        builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Home(shell),
        branches: [
          for (final (path, screen) in const [
            ('/discover', DiscoverScreen()),
            ('/requests', RequestsScreen()),
            ('/messages', ConversationsScreen()),
            ('/me', MeScreen()),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => screen)],
            ),
        ],
      ),
      GoRoute(
        path: '/profile',
        // Sans suggestion en mémoire (lien direct, page rechargée), on revient à la liste.
        redirect: (_, state) => state.extra is Suggestion ? null : '/discover',
        builder: (_, state) => ProfileScreen(state.extra! as Suggestion),
      ),
      GoRoute(path: '/chat/:id', builder: (_, state) => ChatScreen(state.pathParameters['id']!)),
      GoRoute(
        path: '/edit',
        redirect: (_, _) => ref.read(meProvider).value == null ? '/me' : null,
        builder: (_, _) => EditProfileScreen(ref.read(meProvider).requireValue.profile),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  ref.onDispose(session.dispose);
  return router;
});

class DarNiyaApp extends ConsumerWidget {
  const DarNiyaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(localeProvider);
    return MaterialApp.router(
      title: 'DarNiya',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: code == null ? null : Locale(code),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: const [Locale('fr'), Locale('ar')],
      routerConfig: ref.watch(routerProvider),
    );
  }
}

class _Home extends ConsumerWidget {
  const _Home(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final requests = ref.watch(interestsProvider).value?.received.length ?? 0;
    final unread = ref.watch(conversationsProvider).value?.fold(0, (sum, c) => sum + c.unread) ?? 0;
    NavigationDestination tab(IconData icon, IconData selected, String label, [int count = 0]) => NavigationDestination(
      icon: Badge.count(count: count, isLabelVisible: count > 0, child: Icon(icon)),
      selectedIcon: Badge.count(count: count, isLabelVisible: count > 0, child: Icon(selected)),
      label: label,
    );
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          tab(Icons.explore_outlined, Icons.explore, l.navDiscover),
          tab(Icons.mail_outline, Icons.mail, l.navRequests, requests),
          tab(Icons.chat_bubble_outline, Icons.chat_bubble, l.navMessages, unread),
          tab(Icons.person_outline, Icons.person, l.navMe),
        ],
      ),
    );
  }
}
