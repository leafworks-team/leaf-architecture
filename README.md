# Leaf Architecture

A reusable architecture foundation for Flutter projects.

**English** · [한국어](README.ko.md)

How to structure an app on top of this package: [ARCHITECTURE.md](ARCHITECTURE.md). A runnable example: [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo).

## What's in it

### Network

- **DioClient**: a Dio-based HTTP client configured through injected `baseUrl`, `headers`, and `interceptors`. A built-in interceptor converts network errors into `Failure` types.
- **Failure**: Freezed-based error types: `ServerFailure`, `NetworkFailure`, and `CacheFailure`.
- **Retrofit**: `package:leaf_architecture/network.dart` re-exports `retrofit` and `dio` together, so a `@RestApi` interface imports that one file.

### Storage

- **StorageService**: one service over both `GetStorage` (plain) and `FlutterSecureStorage` (encrypted). `StorageService.open()` opens both.
- **storageServiceProvider**: the Riverpod provider apps read it from. The app opens storage in `main` and overrides this provider.

### DI

Riverpod only. The package ships no service locator (see [DI conventions](#di-conventions)).

## Install

The package sits at the repository root, so no `path:` is needed. The repository is public, so no token or SSH key is needed either.

```yaml
dependencies:
  leaf_architecture:
    git:
      url: https://github.com/leafworks-team/leaf-architecture.git
      ref: v3.0.0
```

The repository is named `leaf-architecture`, but the Dart package is `leaf_architecture`: package names cannot contain hyphens, so imports stay `package:leaf_architecture/...`. The old `leaf_architecture` URL redirects.

`ref` accepts a branch, tag, or commit SHA. A tag keeps you on a fixed release; with `main`, every `flutter pub upgrade leaf_architecture` moves to the latest commit. Either way the resolved commit is pinned in the consuming project's `pubspec.lock`.

To edit the package while running an app against it, override the path locally:

```yaml
dependency_overrides:
  leaf_architecture:
    path: ../leaf-architecture
```

> This package sets `publish_to: 'none'` and is not on pub.dev. It is consumed as a git dependency.

## Usage

### 1. Import

```dart
import 'package:leaf_architecture/leaf_architecture.dart';
```

### 2. Configure DioClient

Inject per-app configuration through a Riverpod provider.

```dart
@riverpod
DioClient dioClient(Ref ref) => DioClient(
      baseUrl: 'https://api.example.com',
      headers: {'Authorization': 'Bearer $token'},
    );
```

Custom interceptors can be added as well.

```dart
@riverpod
DioClient dioClient(Ref ref) => DioClient(
      baseUrl: 'https://api.example.com',
      interceptors: [LogInterceptor()],
    );
```

### 3. Define a Retrofit API

An API file imports only `network.dart`, which carries `retrofit`, `dio`, `DioClient` and `Failure`. Code generation runs in the app, so the generator goes in the app's `dev_dependencies`.

```yaml
dev_dependencies:
  build_runner: ">=2.16.2 <2.17.0"
  retrofit_generator: ^10.3.3
```

```dart
import 'package:leaf_architecture/network.dart';

part 'photo_api.g.dart';

@RestApi()
abstract class PhotoApi {
  factory PhotoApi(Dio dio) = _PhotoApi;

  @GET('/photos')
  Future<List<PhotoModel>> getPhotos(@Query('page') int page);

  @GET('/files/{name}')
  @DioResponseType(ResponseType.bytes)
  Future<List<int>> download(@Path('name') String name);
}

final api = PhotoApi(dioClient.dio); // errors still arrive as Failure
```

- Return model classes that have `fromJson`. If you need the raw map, use `Map<String, Object?>`. `Map<String, dynamic>` makes retrofit_generator 10.3.3 emit code that does not compile ([retrofit.dart#815](https://github.com/trevorwang/retrofit.dart/issues/815)).
- Dio and Retrofit both declare `Headers`; Dio's is not exported, as in Retrofit's own examples.
- Why Retrofit is not exported from the main `leaf_architecture.dart`: Retrofit's `Path` and `HttpResponse` shadow the dart:ui and dart:io names without an error. In a UI file, `Path()` would silently become Retrofit's and fail with "lineTo isn't defined". Importing `network.dart` only in API files keeps those names out of UI code.

### 4. Handle Failures

Errors from API calls are handled with pattern matching.

```dart
try {
  final response = await dioClient.dio.get('/endpoint');
} on DioException catch (e) {
  final failure = e.error as Failure;
  switch (failure) {
    case ServerFailure(:final message):
      print('Server error: $message');
    case NetworkFailure():
      print('Network connection failed');
    case CacheFailure():
      print('Cache error');
  }
}
```

### 5. Use StorageService

Read it from `storageServiceProvider` once it is wired up in `main` (step 6).

```dart
@riverpod
SettingsRepository settingsRepository(Ref ref) => SettingsRepositoryImpl(ref.watch(storageServiceProvider));

final storage = ref.watch(storageServiceProvider);

// Plain storage
await storage.write('key', 'value');
final value = storage.read<String>('key');
await storage.delete('key');

// Encrypted storage
await storage.writeSecure('token', 'secret_value');
final token = await storage.readSecure('token');
await storage.deleteSecure('token');

// Clear everything
await storage.clear();
```

### 6. Wire it up in main

Opening storage is async, so open it before `runApp` and pass it in. Reading `storageServiceProvider` without the override throws an `UnimplementedError` that says so.

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService.open();
  runApp(ProviderScope(
    overrides: [storageServiceProvider.overrideWithValue(storage)],
    child: const App(),
  ));
}
```

Tests override the same provider with a fake, so there is nothing else to set up.

## DI conventions

Everything is injected with Riverpod (`@riverpod`): ViewModels, use cases, repositories, DioClient and infrastructure such as `StorageService`.

There is no service locator such as GetIt. The [Flutter architecture guide](https://docs.flutter.dev/app-architecture/recommendations) strongly recommends dependency injection so the app has no globally accessible objects, and a locator that hands out objects from anywhere is exactly that.

- **Values that are only ready after an async call** (storage, app directories): open them in `main` and override a provider in `ProviderScope`, as in step 6.
- **Code outside the widget tree** (background callbacks, native platform callbacks): create the `ProviderContainer` in `main`, pass it to `UncontrolledProviderScope`, and hand the same container to that code. It reads providers with `container.read(...)`.

## Dependencies

| Package | Purpose |
|---|---|
| dio | HTTP client |
| retrofit | REST API client annotations (re-exported) |
| freezed_annotation | Immutable data classes |
| riverpod_annotation | `storageServiceProvider` |
| get_storage | Local storage |
| flutter_secure_storage | Encrypted storage |

## License

[Apache License 2.0](LICENSE)

## History

Split out of [`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture), where it lived at `packages/leaf_architecture`. The example app now lives in [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo).
