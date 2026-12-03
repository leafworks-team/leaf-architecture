# Changelog

## 3.0.1

- Updated dependencies to latest compatible stable releases: `riverpod_annotation` `^4.0.8`, `riverpod_generator` `^4.0.10`, and `build_runner` `^2.17.1` (`build` 5 is now supported by `riverpod_generator` 4.0.10).
- Polished Korean wording and spacing across `ARCHITECTURE.ko.md` and `README.ko.md`, and updated code generation snippets to `build_runner` `^2.17.1`.
- Routing guide uses `go_router` under `presentation/router/` (moved out of `core/` because it imports screens) and documents Riverpod's experimental `Mutation` for user actions that require failure feedback or per-item pending state, along with corresponding review checklist items.

## 3.0.0

Dependency injection is Riverpod only. The package no longer ships a service locator, following the Flutter
architecture guide's advice to keep globally accessible objects out of the app.

- **Breaking**: removed `getIt`, `LeafArchitecturePackageModule`, `StorageModule` and `StorageService.init()`. The
  package no longer depends on get_it or injectable.
- **Added** `StorageService.open()`, which opens GetStorage and FlutterSecureStorage and returns the service.
- **Added** `storageServiceProvider`. Open storage in `main` and override it in `ProviderScope`.

Migrating from 2.x:

```dart
// before
await configureDependencies();               // @InjectableInit with LeafArchitecturePackageModule
final storage = getIt<StorageService>();

// after
final storage = await StorageService.open(); // in main, before runApp
runApp(ProviderScope(overrides: [storageServiceProvider.overrideWithValue(storage)], child: const App()));
ref.watch(storageServiceProvider);           // where you used getIt<StorageService>()
```

Then delete the app's `injection.dart` and `injection.config.dart`, and remove get_it, injectable and
injectable_generator from its pubspec if nothing else uses them.

## 2.1.0

- **LeafArchitecturePackageModule** — the package is now an Injectable micro package. Register it with
  `@InjectableInit(externalPackageModulesBefore: [ExternalModule(LeafArchitecturePackageModule)])` and
  `getIt<StorageService>()` works. Before this, the app's generator never saw the package's `@singleton`, so
  `StorageService` had to be registered by hand despite what the README said.
- **Architecture guide** — `ARCHITECTURE.md` (English) and `ARCHITECTURE.ko.md` (Korean) describe the folder layout,
  dependency rules and DI conventions that leaf-architecture-demo follows.
- The repository is renamed to `leaf-architecture`; the old URL redirects. The Dart package name stays
  `leaf_architecture`.

## 2.0.0

Requires Flutter 3.47.5 (Dart 3.13.4) or later. Dependencies move to the newest versions that resolve together.

- **Breaking — SDK**: `sdk: ^3.13.4`, `flutter: ">=3.47.5"` (was `^3.8.0`, `>=3.27.0`).
- **Breaking — flutter_secure_storage 11** (was 10): items deprecated in v10 are removed, and data written with them
  becomes unreadable. An app that shipped with flutter_secure_storage **below 10** must release a v10 build first, so
  existing data is migrated, before moving to this version. Android `minSdk` is now 24.
- **Breaking — injectable 3** (was 2): `includeMicroPackages` and `usesNullSafety` are removed from `@InjectableInit`;
  register micro packages with `externalPackageModulesBefore` / `externalPackageModulesAfter`.
- freezed 4 (dev): `failures.freezed.dart` is regenerated with it. Nothing changes for consumers.
- dio 5.11.1, get_it 9.3.0, riverpod_annotation 4.0.7; dev: build_runner 2.16.1, injectable_generator 3.1.3,
  riverpod_generator 4.0.9. build_runner 2.17 is not used yet: it needs build 5, which riverpod_generator and
  injectable_generator do not support.

## 1.1.0

- **Retrofit** — `retrofit` is now a dependency. The new `package:leaf_architecture/network.dart` re-exports
  `retrofit` and `dio` together with `DioClient` and `Failure`, so a `@RestApi` interface and the code generated for it
  compile with that single import; apps add only `retrofit_generator` and `build_runner` as dev dependencies.
- The main `leaf_architecture.dart` does not export them: Retrofit's `Path` and `HttpResponse` would shadow the
  dart:ui and dart:io names in every file that imports the package.
- Dio's `Headers` is hidden in `network.dart` to avoid the clash with Retrofit's `@Headers`.

## 1.0.0

Extracted from [`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture), where the package
lived at `packages/leaf_architecture` alongside its example app. Commit history is preserved.

The package is now consumable as a git dependency from a public repository, so projects that depend on it can be
open-sourced without their contributors needing access to a private repo.

- **Network** — `DioClient` with an interceptor that converts network errors into `Failure`
- **Storage** — `StorageService` unifying `GetStorage` and `FlutterSecureStorage`, plus `StorageModule` for injection
- **DI** — shared `getIt` service locator instance
