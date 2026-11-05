import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

/// The shared service locator for infrastructure-level dependencies.
final getIt = GetIt.instance;

/// Registers this package's injectables (StorageService and its storage backends) in the app's [getIt].
///
/// Injectable does not scan dependencies, so an app pulls these in as a micro package:
/// `@InjectableInit(externalPackageModulesBefore: [ExternalModule(LeafArchitecturePackageModule)])`.
@InjectableInit.microPackage()
void initMicroPackage() {}
