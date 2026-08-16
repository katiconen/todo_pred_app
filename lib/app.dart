import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/home/home_screen.dart';
import 'features/task_editor/task_editor_screen.dart';

final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeShell(),
      routes: [
        GoRoute(
          path: 'task',
          builder: (context, state) => TaskEditorScreen(
            taskId: state.uri.queryParameters['id'],
            initialParentId: state.uri.queryParameters['parent'],
          ),
        ),
      ],
    ),
  ],
);

class CalibraTodoApp extends StatelessWidget {
  const CalibraTodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4F46E5); // indigo
    return MaterialApp.router(
      title: 'CalibraTodo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: seed,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
