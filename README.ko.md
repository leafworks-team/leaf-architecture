# Leaf Architecture

Flutter 프로젝트에서 공통으로 사용할 수 있는 아키텍처 기반 패키지입니다.

[English](README.md) · **한국어**

이 패키지 위에 앱을 구성하는 방법은 [ARCHITECTURE.ko.md](ARCHITECTURE.ko.md), 실제 동작하는 예제는 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에서 확인할 수 있습니다.

## 제공 기능

### Network

- **DioClient**: Dio 기반 HTTP 클라이언트입니다. `baseUrl`, `headers`, `interceptors`를 주입받아 설정하며, 네트워크 에러를 자동으로 `Failure` 타입으로 변환하는 인터셉터가 내장되어 있습니다.
- **Failure**: Freezed 기반 에러 타입으로 `ServerFailure`, `NetworkFailure`, `CacheFailure` 세 가지를 제공합니다.
- **Retrofit**: `package:leaf_architecture/network.dart`가 `retrofit`과 `dio`를 함께 re-export합니다. `@RestApi` 인터페이스는 이 파일 하나만 import하면 됩니다.

### Storage

- **StorageService**: `GetStorage`(일반 저장소)와 `FlutterSecureStorage`(암호화 저장소)를 통합한 저장소 서비스입니다. `StorageService.open()`으로 두 저장소를 함께 초기화합니다.
- **storageServiceProvider**: 앱에서 `StorageService`를 조회하는 Riverpod Provider입니다. `main`에서 저장소를 초기화한 뒤 이 Provider를 오버라이드해 주입합니다.

### DI

Riverpod만 사용합니다. 별도의 서비스 로케이터는 포함하지 않습니다([DI 컨벤션](#di-컨벤션) 참고).

## 설치

패키지가 저장소 루트에 있으므로 `path:` 설정은 필요하지 않습니다. 공개 저장소이므로 별도 토큰이나 SSH 키 없이 사용할 수 있습니다.

```yaml
dependencies:
  leaf_architecture:
    git:
      url: https://github.com/leafworks-team/leaf-architecture.git
      ref: v3.0.0
```

저장소 이름은 `leaf-architecture`이지만 Dart 패키지 이름은 `leaf_architecture`입니다. Dart 패키지 이름에는 하이픈을 사용할 수 없어 import 경로는 `package:leaf_architecture/...`를 유지합니다. 기존 `leaf_architecture` 저장소 URL도 새 주소로 리다이렉트됩니다.

`ref`에는 브랜치, 태그, 커밋 SHA를 지정할 수 있습니다. 태그를 쓰면 특정 릴리스에 고정되고, `main`을 쓰면 `flutter pub upgrade leaf_architecture` 실행 시 최신 커밋으로 갱신됩니다. 어느 방식을 쓰든 해석된 커밋은 사용하는 프로젝트의 `pubspec.lock`에 고정됩니다.

로컬에서 패키지를 수정하며 앱을 함께 테스트할 때는 `dependency_overrides`로 로컬 경로를 지정하면 편리합니다.

```yaml
dependency_overrides:
  leaf_architecture:
    path: ../leaf-architecture
```

> 이 패키지는 `publish_to: 'none'`으로 설정되어 있어 pub.dev에 게시되지 않으며, git 의존성으로만 사용합니다.

## 사용법

### 1. Import

```dart
import 'package:leaf_architecture/leaf_architecture.dart';
```

### 2. DioClient 설정

Riverpod Provider를 통해 앱별 네트워크 설정을 주입합니다.

```dart
@riverpod
DioClient dioClient(Ref ref) => DioClient(
      baseUrl: 'https://api.example.com',
      headers: {'Authorization': 'Bearer $token'},
    );
```

커스텀 인터셉터를 추가할 수도 있습니다.

```dart
@riverpod
DioClient dioClient(Ref ref) => DioClient(
      baseUrl: 'https://api.example.com',
      interceptors: [LogInterceptor()],
    );
```

### 3. Retrofit API 정의

API 파일은 `network.dart`만 import하면 됩니다. `retrofit`, `dio`, `DioClient`, `Failure`가 모두 포함되어 있습니다. 코드 생성은 앱 프로젝트에서 실행되므로 생성기 패키지는 앱의 `dev_dependencies`에 추가합니다.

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

final api = PhotoApi(dioClient.dio); // 에러는 그대로 Failure로 변환됩니다
```

- 응답은 `fromJson`을 구현한 모델 클래스로 받습니다. 원시 Map이 필요하면 `Map<String, Object?>`를 사용합니다. `Map<String, dynamic>`은 `retrofit_generator` 10.3.3에서 컴파일되지 않는 코드를 생성합니다([retrofit.dart#815](https://github.com/trevorwang/retrofit.dart/issues/815)).
- Dio와 Retrofit 모두 `Headers`를 정의하고 있어, Retrofit 공식 예제와 동일하게 Dio의 `Headers`는 export하지 않습니다.
- Retrofit을 기본 진입점(`leaf_architecture.dart`)에서 export하지 않는 이유: Retrofit의 `Path`와 `HttpResponse`가 `dart:ui`·`dart:io`의 동명 심볼을 경고 없이 가립니다. UI 파일에 포함되면 `Path()`가 Retrofit 타입으로 해석되어 `"lineTo가 정의되지 않았다"` 같은 예기치 않은 에러가 발생할 수 있습니다. API 파일에서만 `network.dart`를 import하면 이러한 심볼 충돌을 방지할 수 있습니다.

### 4. Failure 처리

API 호출 시 발생하는 에러는 패턴 매칭으로 처리합니다.

```dart
try {
  final response = await dioClient.dio.get('/endpoint');
} on DioException catch (e) {
  final failure = e.error as Failure;
  switch (failure) {
    case ServerFailure(:final message):
      print('서버 에러: $message');
    case NetworkFailure():
      print('네트워크 연결 실패');
    case CacheFailure():
      print('캐시 에러');
  }
}
```

### 5. StorageService 사용

`main`에서 연결한 뒤(6번 참고) `storageServiceProvider`로 조회해 사용합니다.

```dart
@riverpod
SettingsRepository settingsRepository(Ref ref) => SettingsRepositoryImpl(ref.watch(storageServiceProvider));

final storage = ref.watch(storageServiceProvider);

// 일반 저장소
await storage.write('key', 'value');
final value = storage.read<String>('key');
await storage.delete('key');

// 암호화 저장소
await storage.writeSecure('token', 'secret_value');
final token = await storage.readSecure('token');
await storage.deleteSecure('token');

// 전체 삭제
await storage.clear();
```

### 6. main에서 초기화 및 주입

저장소는 비동기 초기화가 필요하므로 `runApp` 전에 열어 `ProviderScope`에서 오버라이드합니다. 오버라이드 없이 `storageServiceProvider`를 읽으면 안내 메시지와 함께 `UnimplementedError`가 발생합니다.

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

테스트에서도 동일한 Provider를 Fake 구현체로 오버라이드하면 되므로 별도 설정이 필요하지 않습니다.

## DI 컨벤션

ViewModel, UseCase, Repository, `DioClient`, 그리고 `StorageService` 같은 인프라까지 모두 Riverpod(`@riverpod`)으로 주입합니다.

GetIt 같은 서비스 로케이터는 사용하지 않습니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)는 앱에 전역으로 접근 가능한 객체를 두지 않고 명시적 의존성 주입을 사용할 것을 강하게 권장하는데, 어디서든 객체를 꺼내 쓰는 로케이터가 바로 그런 전역 객체에 해당하기 때문입니다.

- **비동기 초기화가 필요한 값**(저장소, 앱 디렉터리 등): 6번 예시처럼 `main`에서 초기화한 뒤 `ProviderScope`에서 Provider를 오버라이드합니다.
- **위젯 트리 외부에서 실행되는 코드**(백그라운드 콜백, 네이티브 플랫폼 콜백 등): `main`에서 `ProviderContainer`를 생성해 `UncontrolledProviderScope`에 넘기고, 동일한 컨테이너를 콜백 측에도 전달합니다. 콜백에서는 `container.read(...)`로 Provider를 조회합니다.

## 의존성

| 패키지 | 용도 |
|---|---|
| dio | HTTP 클라이언트 |
| retrofit | REST API 클라이언트 어노테이션 (re-export) |
| freezed_annotation | 불변 데이터 클래스 |
| riverpod_annotation | `storageServiceProvider` |
| get_storage | 로컬 저장소 |
| flutter_secure_storage | 암호화 저장소 |

## 라이선스

[Apache License 2.0](LICENSE)

## 연혁

[`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture)의 `packages/leaf_architecture`에서 분리되었습니다. 예제 앱은 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에서 관리합니다.
