// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'dart:async' as _i687;

import 'package:flutter_secure_storage/flutter_secure_storage.dart' as _i558;
import 'package:get_storage/get_storage.dart' as _i792;
import 'package:injectable/injectable.dart' as _i526;
import 'package:leaf_architecture/src/storage/storage_module.dart' as _i547;
import 'package:leaf_architecture/src/storage/storage_service.dart' as _i399;

class LeafArchitecturePackageModule extends _i526.MicroPackageModule {
// initializes the registration of main-scope dependencies inside of GetIt
  @override
  _i687.FutureOr<void> init(_i526.GetItHelper gh) async {
    final storageModule = _$StorageModule();
    await gh.factoryAsync<_i792.GetStorage>(
      () => storageModule.getStorage,
      preResolve: true,
    );
    gh.lazySingleton<_i558.FlutterSecureStorage>(
        () => storageModule.secureStorage);
    gh.singleton<_i399.StorageService>(() => _i399.StorageService(
          gh<_i792.GetStorage>(),
          gh<_i558.FlutterSecureStorage>(),
        ));
  }
}

class _$StorageModule extends _i547.StorageModule {}
