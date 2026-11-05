// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'storage_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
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

@ProviderFor(storageService)
final storageServiceProvider = StorageServiceProvider._();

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

final class StorageServiceProvider
    extends $FunctionalProvider<StorageService, StorageService, StorageService>
    with $Provider<StorageService> {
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
  StorageServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'storageServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$storageServiceHash();

  @$internal
  @override
  $ProviderElement<StorageService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StorageService create(Ref ref) {
    return storageService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StorageService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StorageService>(value),
    );
  }
}

String _$storageServiceHash() => r'8d2fae33afed0b48dd4cd0cdb107dd7927db4e53';
