/// Everything a remote data source needs: Retrofit, Dio, [DioClient] and [Failure].
///
/// Import this in API files only, not leaf_architecture.dart's everyday surface. Retrofit declares
/// `Path` and `HttpResponse`, and Dart lets a package name win over a `dart:` name without an error —
/// a painter file importing this would get Retrofit's `Path` where it meant dart:ui's, and fail with
/// "lineTo isn't defined". Keeping these names out of the main library keeps them out of UI files.
///
/// The code retrofit_generator writes (*.g.dart) is a part of the API file and uses Dio types, so Dio
/// is exported alongside. Both declare `Headers`; Dio's is hidden, as in Retrofit's own examples.
library;

export 'package:dio/dio.dart' hide Headers;
export 'package:retrofit/retrofit.dart';
export 'src/network/dio_client.dart';
export 'src/network/failures.dart';
