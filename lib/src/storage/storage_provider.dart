import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'storage_service.dart';

part 'storage_provider.g.dart';

/// The app's [StorageService].
///
/// Opening storage is async, so this provider has no value of its own. Open it in `main` and override it:
///
/// ```dart
/// final storage = await StorageService.open();
/// runApp(ProviderScope(
///   overrides: [storageServiceProvider.overrideWithValue(storage)],
///   child: const App(),
/// ));
/// ```
@Riverpod(keepAlive: true)
StorageService storageService(Ref ref) => throw UnimplementedError(
  'Open storage with StorageService.open() in main and override storageServiceProvider in ProviderScope.',
);
