# Changelog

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
