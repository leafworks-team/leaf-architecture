# Architecture guide

How to structure a Flutter app on top of `leaf_architecture`: Clean Architecture layers, MVVM screens with Riverpod, and a small set of rules that keep the layers apart.

**English** · [한국어](ARCHITECTURE.ko.md)

A complete, runnable example lives in [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo).

## Folder layout

```
lib/
├── main.dart
├── core/                   Foundation that knows nothing about the app's business
│   ├── config/             Build-time settings (AppConfig)
│   ├── network/            One DioClient provider per server
│   ├── design/             Design tokens, theme, generic components (or themes/ for a single file)
│   ├── router/             Routing
│   └── utils/              Small pure helpers (dates, geometry, formatting)
├── di/                     Startup infrastructure providers (filled in by main) and use case providers
├── domain/                 The app's own rules
│   ├── entities/           Plain business objects
│   ├── repositories/       Abstract repository interfaces
│   ├── usecases/           Thin entry points the UI calls
│   └── services/           Pure computations that need no repository
├── data/                   Everything outside the app
│   ├── datasources/        Retrofit APIs, files, local storage
│   ├── models/             Freezed models with fromJson and toEntity()
│   └── repositories/       Repository implementations and their providers
├── presentation/
│   ├── <feature>/
│   │   ├── view/           Screens (ConsumerWidget / ConsumerStatefulWidget)
│   │   ├── viewmodels/     @riverpod Notifier classes
│   │   ├── state/          Screen state (Freezed)
│   │   └── widget/         Widgets used only by this feature
│   └── common/             Widgets shared by features that need domain types
└── l10n/
```

## Dependency rules

```
presentation  →  domain  ←  data
        ↘          ↓          ↙
                 core
```

- **domain depends on nothing else in the app.** No Flutter, no Dio, no storage. The one exception is pure Dart code in `core/utils`.
- **data implements domain.** It turns transport errors into domain failures, so nothing above it needs to know Dio.
- **presentation calls use cases**, never data sources.
- **core imports no app layer.** A widget that needs a domain type (a status badge, a list row that shows an entity) belongs in `presentation/common/`, not in `core/design/`. Map domain values to design tokens there, for example with an extension on the token class.

## Layer by layer

### core/config: build-time settings

Keep server addresses and environment out of code. Pass them at build time and fail fast when they are missing or wrong.

```
flutter run --dart-define-from-file=config/env/dev.env --dart-define-from-file=config/secrets.json
```

```dart
class AppConfig {
  const AppConfig({required this.env, required this.baseUrl});

  final String env;
  final String baseUrl;

  static const _env = String.fromEnvironment('APP_ENV');
  static const _baseUrl = String.fromEnvironment('APP_BASE_URL');

  static AppConfig get current {
    if (_env.isEmpty || _baseUrl.isEmpty) throw StateError('Run with --dart-define-from-file=config/env/dev.env');
    if (kReleaseMode && _env != 'prod') throw StateError('A release build must use config/env/prod.env');
    return const AppConfig(env: _env, baseUrl: _baseUrl);
  }
}

@Riverpod(keepAlive: true)
AppConfig appConfig(Ref ref) => AppConfig.current; // tests override this provider
```

Commit the env files that hold public addresses; keep keys and tokens in a git-ignored file. CI swaps the env file per target.

### core/network: one DioClient per server

Servers differ in base URL, authentication and timeouts, so give each its own provider rather than one client with special cases.

```dart
@Riverpod(keepAlive: true)
DioClient apiDioClient(Ref ref) {
  final config = ref.watch(appConfigProvider);
  final storage = ref.watch(storageServiceProvider);
  final client = DioClient(
    baseUrl: config.baseUrl,
    interceptors: [
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await storage.readSecure('token');
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
      ),
    ],
  );
  client.dio.options
    ..connectTimeout = const Duration(seconds: 10)
    ..receiveTimeout = const Duration(seconds: 30);
  return client;
}
```

### data/datasources

- A remote data source is a Retrofit `@RestApi` interface. Its provider sits in the same file. Do not call `dio.get()` by hand.
- Import `package:leaf_architecture/network.dart` in these files only (see the README for why).
- Local data sources (files, `StorageService`) are plain classes with a provider.

```dart
@Riverpod(keepAlive: true)
PhotoRemoteDataSource photoRemoteDataSource(Ref ref) => PhotoRemoteDataSource(ref.watch(apiDioClientProvider).dio);

@RestApi()
abstract class PhotoRemoteDataSource {
  factory PhotoRemoteDataSource(Dio dio) = _PhotoRemoteDataSource;

  @GET('/photos')
  Future<List<PhotoModel>> getPhotos(@Query('page') int page);
}
```

### data/models

- `@freezed sealed class` with `fromJson`, plus a `toEntity()` extension. Entities never see JSON.
- Ignore unknown fields, so the server can add fields without breaking old apps.
- Parse optional sections leniently: if a settings block is malformed, treat that block as absent instead of failing the whole response.
- A model that never leaves the data layer (for example a manifest only the repository reads) does not need `toEntity()`.

### data/repositories

- Implements the domain interface. The provider sits next to the implementation.
- Converts transport errors (`DioException`, file errors) into a domain failure type, so the UI can choose a message without knowing the network library.

```dart
@riverpod
PhotoRepository photoRepository(Ref ref) => PhotoRepositoryImpl(ref.watch(photoRemoteDataSourceProvider));
```

### domain

- **entities**: plain Dart classes. Business rules that belong to one entity can be methods on it.
- **repositories**: abstract classes only.
- **usecases**: thin classes grouped by area, created in `di/usecase_providers.dart`.
- **services**: pure functions or classes that compute from entities and need no repository, such as a pricing rule or a schedule calculation. Do not wrap these in use cases; call them directly.

### presentation

- A ViewModel is a `@riverpod` Notifier. It calls use cases and exposes a Freezed state.
- The view watches the state and keeps only UI concerns: controllers, animations, platform views.
- One-off effects (dialogs, navigation, snack bars) go through `ref.listen` on a selected field, not through `build`.
- For large lists in state, use `@Freezed(equal: false)` so updates compare by identity instead of deep equality.

```dart
@riverpod
class PhotoViewModel extends _$PhotoViewModel {
  @override
  PhotoState build() => const PhotoState();

  Future<void> load() async {
    state = state.copyWith(status: PhotoStatus.loading);
    try {
      final photos = await ref.read(photoUseCaseProvider).getPhotos(1);
      if (ref.mounted) state = state.copyWith(status: PhotoStatus.loaded, photos: photos);
    } on PhotoFailure catch (failure) {
      if (ref.mounted) state = state.copyWith(status: PhotoStatus.failure, error: failure.kind);
    }
  }
}
```

## Dependency injection

Riverpod (`@riverpod`) injects everything: ViewModels, use cases, repositories, data sources, DioClient, AppConfig, and infrastructure such as `StorageService` and app directories.

Don't use a service locator such as GetIt. The [Flutter architecture guide](https://docs.flutter.dev/app-architecture/recommendations) strongly recommends dependency injection so the app has no globally accessible objects, and `getIt<T>()` from anywhere is one.

Infrastructure that is only ready after an async call gets a provider with no value of its own. `main` prepares it before `runApp` and overrides the provider. This package already ships `storageServiceProvider`; put the app's own ones in `di/`:

```dart
// di/infrastructure.dart
@Riverpod(keepAlive: true)
Directory appSupportDirectory(Ref ref) => throw UnimplementedError('Filled in by main');
```

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService.open();
  final directory = await getApplicationSupportDirectory();
  runApp(ProviderScope(
    overrides: [
      storageServiceProvider.overrideWithValue(storage),
      appSupportDirectoryProvider.overrideWithValue(directory),
    ],
    child: const App(),
  ));
}
```

- Tests override the same providers with fakes.
- Code that runs outside the widget tree (background or native platform callbacks) gets the app's `ProviderContainer`: create it in `main`, pass it to `UncontrolledProviderScope`, and read providers with `container.read(...)`.

## Choosing local storage

| Data | Where |
|---|---|
| Small key-value settings (a dismissed notice, a flag) | `StorageService.write` / `read` |
| Secrets (tokens) | `StorageService.writeSecure` / `readSecure` |
| Downloaded files that never change (content-addressed blobs) | Plain files in the app support directory |
| Records users create, edit and query (favorites, history) | A database such as drift |

## Code generation

```yaml
dev_dependencies:
  build_runner: ">=2.16.1 <2.17.0"
  freezed: ^4.0.3
  json_serializable: ^6.15.2
  retrofit_generator: ^10.3.3
  riverpod_generator: ^4.0.9
```

- Run `dart run build_runner build`.
- Keep build_runner below 2.17 for now: 2.17 requires build 5, which riverpod_generator does not support yet.
- Set `explicit_to_json: true` for json_serializable in `build.yaml` when models nest other models.
- Set `formatter: page_width: 120` in `analysis_options.yaml`. With the default 80 the formatter splits one-line `if` statements, which then trip the `curly_braces_in_flow_control_structures` lint.
- Decide per project whether generated files are committed. Committing them lets a fresh clone build without running the generator.

## Review checklist

- [ ] Nothing in `lib/domain/` imports Flutter, Dio, data, presentation or storage.
- [ ] Nothing in `lib/core/` imports domain, data, presentation or di.
- [ ] Every remote data source is a Retrofit interface; no hand-written `dio.get()`.
- [ ] Every model is a Freezed sealed class with `fromJson`, and `toEntity()` if it reaches domain.
- [ ] Repository providers sit next to their implementations; ViewModels use `@riverpod`, not hand-written providers.
- [ ] No service locator. Async infrastructure is opened in `main` and passed in with `ProviderScope(overrides: ...)`.
- [ ] `flutter analyze` reports no issues.
