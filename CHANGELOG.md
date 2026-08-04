# Changelog

## 1.0.0

Extracted from [`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture), where the package
lived at `packages/leaf_architecture` alongside its example app. Commit history is preserved.

The package is now consumable as a git dependency from a public repository, so projects that depend on it can be
open-sourced without their contributors needing access to a private repo.

- **Network** — `DioClient` with an interceptor that converts network errors into `Failure`
- **Storage** — `StorageService` unifying `GetStorage` and `FlutterSecureStorage`, plus `StorageModule` for injection
- **DI** — shared `getIt` service locator instance
