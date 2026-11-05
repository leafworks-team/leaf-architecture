# Leaf Architecture

A reusable architecture foundation for Flutter projects.

**English** · [한국어](README.ko.md)

How to structure an app on top of this package: [ARCHITECTURE.md](ARCHITECTURE.md). A runnable example: [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo).

## What's in it

### Network

- **DioClient** — a Dio-based HTTP client configured through injected `baseUrl`, `headers`, and `interceptors`. A built-in interceptor converts network errors into `Failure` types.
- **Failure** — Freezed-based error types: `ServerFailure`, `NetworkFailure`, and `CacheFailure`.
- **Retrofit** — `package:leaf_architecture/network.dart` re-exports `retrofit` and `dio` together, so a `@RestApi` interface imports that one file.

### Storage

- **StorageService** — one service over both `GetStorage` (plain) and `FlutterSecureStorage` (encrypted).
- **StorageModule** — an Injectable module that provides the `GetStorage` and `FlutterSecureStorage` dependencies.
- **LeafArchitecturePackageModule** — an Injectable micro package module that registers all of the above in the app's `getIt`.

### DI

- **getIt** — the shared `GetIt` service locator instance.

## Install

The package sits at the repository root, so no `path:` is needed. The repository is public, so no token or SSH key is needed either.

```yaml
dependencies:
  leaf_architecture:
    git:
      url: https://github.com/leafworks-team/leaf-architecture.git
      ref: v2.1.0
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
  build_runner: ^2.16.1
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

- Return model classes that have `fromJson`. If you need the raw map, use `Map<String, Object?>` — `Map<String, dynamic>` makes retrofit_generator 10.3.3 emit code that does not compile ([retrofit.dart#815](https://github.com/trevorwang/retrofit.dart/issues/815)).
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

Resolve it from `getIt` once DI is set up (step 6).

```dart
final storage = getIt<StorageService>();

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

### 6. Wire up DI

Use the `getIt` instance from your app's `injection.dart`. Injectable does not scan dependencies, so register this package's module explicitly; otherwise `getIt<StorageService>()` fails at runtime.

```dart
import 'package:leaf_architecture/leaf_architecture.dart';
import 'package:injectable/injectable.dart';
import 'injection.config.dart';

@InjectableInit(externalPackageModulesBefore: [ExternalModule(LeafArchitecturePackageModule)])
Future<void> configureDependencies() async => getIt.init();
```

Call it before `runApp`:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  runApp(const ProviderScope(child: App()));
}
```

## DI conventions

This package uses two DI mechanisms with a clear split of responsibility.

| DI | Layer | What belongs here |
|---|---|---|
| **GetIt / Injectable** | Infrastructure / platform | Storage, native services — anything that must be reachable from outside the widget tree |
| **Riverpod / @riverpod** | UI / business logic | ViewModels, UseCases, Repositories, DioClient — anything used inside the widget tree |

### Why two?

Riverpod needs a `Ref`, so it cannot be reached from outside the widget tree — background services, native platform callbacks, and the like. GetIt is reachable anywhere via `getIt<T>()`, which suits infrastructure-level dependencies.

### The rule of thumb

- Used only inside the widget tree → **Riverpod**
- Must be reachable outside the widget tree → **GetIt**

## Dependencies

| Package | Purpose |
|---|---|
| dio | HTTP client |
| retrofit | REST API client annotations (re-exported) |
| freezed_annotation | Immutable data classes |
| get_it | Service locator |
| injectable | DI annotations |
| get_storage | Local storage |
| flutter_secure_storage | Encrypted storage |

## License

[Apache License 2.0](LICENSE)

## History

Split out of [`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture), where it lived at `packages/leaf_architecture`. The example app now lives in [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo).
