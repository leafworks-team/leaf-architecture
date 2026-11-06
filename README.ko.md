# Leaf Architecture

Flutter 프로젝트에서 공통으로 사용할 수 있는 아키텍처 기반 패키지입니다.

[English](README.md) · **한국어**

이 패키지 위에 앱을 짜는 방법은 [ARCHITECTURE.ko.md](ARCHITECTURE.ko.md), 실제로 돌아가는 예제는 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에 있습니다.

## 제공 기능

### Network

- **DioClient**: Dio 기반 HTTP 클라이언트. `baseUrl`, `headers`, `interceptors`를 주입받아 설정합니다. 네트워크 에러를 자동으로 `Failure` 타입으로 변환하는 인터셉터가 내장되어 있습니다.
- **Failure**: Freezed 기반 에러 타입. `ServerFailure`, `NetworkFailure`, `CacheFailure` 세 가지를 제공합니다.
- **Retrofit**: `package:leaf_architecture/network.dart`가 `retrofit`과 `dio`를 함께 다시 내보냅니다. `@RestApi` 인터페이스는 이 파일 하나만 import 하면 됩니다.

### Storage

- **StorageService**: `GetStorage`(일반 저장소)와 `FlutterSecureStorage`(암호화 저장소)를 통합한 저장소 서비스입니다. `StorageService.open()`으로 둘을 함께 엽니다.
- **storageServiceProvider**: 앱이 StorageService 를 꺼내 쓰는 Riverpod provider 입니다. 앱이 `main`에서 저장소를 열어 이 provider 를 덮어씁니다.

### DI

Riverpod 하나만 씁니다. 서비스 로케이터는 들어 있지 않습니다([DI 컨벤션](#di-컨벤션) 참고).

## 설치

패키지가 레포 루트에 있으므로 `path:`는 필요 없습니다. 공개 저장소라 토큰이나 SSH 키도 필요하지 않습니다.

```yaml
dependencies:
  leaf_architecture:
    git:
      url: https://github.com/leafworks-team/leaf-architecture.git
      ref: v3.0.0
```

저장소 이름은 `leaf-architecture`이지만 Dart 패키지 이름은 `leaf_architecture`입니다. 패키지 이름에는 하이픈을 쓸 수 없어서 import는 그대로 `package:leaf_architecture/...`입니다. 예전 `leaf_architecture` 주소도 새 주소로 이어집니다.

`ref`는 브랜치·태그·커밋 SHA를 받습니다. 태그를 쓰면 정해진 릴리스에 머무르고, `main`을 쓰면 `flutter pub upgrade leaf_architecture`를 돌릴 때마다 최신 커밋으로 올라갑니다. 어느 쪽이든 해석된 커밋은 소비하는 쪽 `pubspec.lock`에 고정됩니다.

로컬에서 패키지를 고치면서 앱을 돌려야 한다면 `dependency_overrides`로 잠깐 경로를 덮어쓰는 편이 편합니다.

```yaml
dependency_overrides:
  leaf_architecture:
    path: ../leaf-architecture
```

> 이 패키지는 `publish_to: 'none'`이라 pub.dev에 올라가 있지 않습니다. git 의존성으로만 사용합니다.

## 사용법

### 1. Import

```dart
import 'package:leaf_architecture/leaf_architecture.dart';
```

### 2. DioClient 설정

Riverpod Provider로 앱에 맞는 설정을 주입합니다.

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

API 파일은 `network.dart`만 import 하면 됩니다. `retrofit`, `dio`, `DioClient`, `Failure`가 모두 들어 있습니다. 코드 생성은 앱에서 하므로 생성기는 앱의 `dev_dependencies`에 넣습니다.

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

final api = PhotoApi(dioClient.dio); // 에러는 그대로 Failure 로 바뀝니다
```

- 응답은 `fromJson`이 있는 모델로 받습니다. Map을 그대로 받아야 하면 `Map<String, Object?>`로 씁니다. `Map<String, dynamic>`은 retrofit_generator 10.3.3이 컴파일되지 않는 코드를 만듭니다([retrofit.dart#815](https://github.com/trevorwang/retrofit.dart/issues/815)).
- Dio와 Retrofit 둘 다 `Headers`가 있어서 Dio의 `Headers`는 내보내지 않습니다(Retrofit 공식 예제와 같은 방식).
- Retrofit을 기본 진입점(`leaf_architecture.dart`)에서 내보내지 않는 이유: Retrofit의 `Path` · `HttpResponse`가 dart:ui · dart:io의 같은 이름을 에러 없이 가립니다. UI 파일에 들어가면 `Path()`가 Retrofit 것으로 바뀌어 "lineTo가 없다" 같은 엉뚱한 에러가 납니다. API 파일에서만 `network.dart`를 쓰면 이 이름들이 UI로 새지 않습니다.

### 4. Failure 처리

API 호출 시 에러를 패턴 매칭으로 처리합니다.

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

`main`에서 연결한 뒤(6번) `storageServiceProvider`에서 꺼내 씁니다.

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

### 6. main 에서 연결

저장소는 비동기로 열어야 하므로 `runApp` 전에 열어서 넘깁니다. 덮어쓰지 않고 `storageServiceProvider`를 읽으면 그 사실을 알려 주는 `UnimplementedError`가 납니다.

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

테스트도 같은 provider 를 가짜로 덮어쓰면 되므로 따로 준비할 것이 없습니다.

## DI 컨벤션

ViewModel, UseCase, Repository, DioClient, 그리고 `StorageService` 같은 인프라까지 모두 Riverpod(`@riverpod`)으로 주입합니다.

GetIt 같은 서비스 로케이터는 쓰지 않습니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)는 앱에 전역으로 꺼내 쓰는 객체가 없도록 의존성 주입을 강하게 권장하는데, 어디서든 객체를 꺼내 주는 로케이터가 바로 그런 전역 객체이기 때문입니다.

- **비동기로만 준비되는 값**(저장소, 앱 폴더): 6번처럼 `main`에서 준비한 뒤 `ProviderScope`에서 provider 를 덮어씁니다.
- **Widget 트리 밖 코드**(백그라운드 콜백, 네이티브 플랫폼 콜백): `main`에서 `ProviderContainer`를 만들어 `UncontrolledProviderScope`에 넘기고, 같은 container 를 그 코드에도 넘깁니다. 그 코드는 `container.read(...)`로 provider 를 읽습니다.

## 의존성

| 패키지 | 용도 |
|---|---|
| dio | HTTP 클라이언트 |
| retrofit | REST API 클라이언트 어노테이션 (다시 내보냄) |
| freezed_annotation | 불변 데이터 클래스 |
| riverpod_annotation | `storageServiceProvider` |
| get_storage | 로컬 저장소 |
| flutter_secure_storage | 암호화 저장소 |

## 라이선스

[Apache License 2.0](LICENSE)

## 연혁

[`leaf-flutter-architecture`](https://github.com/Im-Tae/leaf-flutter-architecture)의 `packages/leaf_architecture`에서 분리해 나왔습니다. 예제 앱은 지금 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에 있습니다.
