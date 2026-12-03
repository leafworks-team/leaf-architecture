# 아키텍처 가이드

`leaf_architecture` 기반 Flutter 앱의 구조와 설계 규칙을 정리한 문서입니다. Clean Architecture 레이어 구성, Riverpod 기반 MVVM 패턴, 그리고 레이어 간 의존성 분리 원칙을 다룹니다.

[English](ARCHITECTURE.md) · **한국어**

실제 동작하는 예제 앱은 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에서 확인할 수 있습니다.

## 폴더 구조

```
lib/
├── main.dart
├── core/                   도메인에 의존하지 않는 공통 기반
│   ├── config/             빌드 시 주입하는 환경 설정 (AppConfig)
│   ├── network/            서버별 DioClient Provider
│   ├── design/             디자인 토큰 · 테마 · 범용 UI 컴포넌트 (단일 파일이면 themes/)
│   └── utils/              순수 유틸리티 함수 (날짜 · 거리 · 포맷 등)
├── di/                     앱 시작 시 main에서 주입하는 인프라 Provider, 유스케이스 Provider
├── domain/                 비즈니스 규칙과 도메인 모델
│   ├── entities/           도메인 엔티티
│   ├── repositories/       추상 Repository 인터페이스
│   ├── usecases/           프레젠테이션에서 호출하는 얇은 진입점
│   └── services/           저장소 없이 순수 계산만 수행하는 도메인 서비스
├── data/                   외부 입출력·데이터 계층
│   ├── datasources/        Retrofit API · 파일 · 로컬 저장소
│   ├── models/             fromJson과 toEntity()를 가진 Freezed 모델
│   └── repositories/       Repository 구현체와 Provider
├── presentation/
│   ├── <기능>/
│   │   ├── view/           화면 (ConsumerWidget / ConsumerStatefulWidget)
│   │   ├── viewmodels/     @riverpod Notifier
│   │   ├── state/          화면 상태 (Freezed)
│   │   └── widget/         해당 기능 전용 위젯
│   ├── router/             go_router 경로 정의와 리다이렉트(redirect)
│   └── common/             도메인 타입에 의존하는 공용 위젯
└── l10n/
```

## 의존성 규칙

```
presentation  →  domain  ←  data
        ↘          ↓          ↙
                 core
```

- **`domain`은 앱의 다른 레이어에 의존하지 않습니다.** Flutter, Dio, 로컬 저장소 등 외부 프레임워크를 알지 못합니다. 유일한 예외는 `core/utils`의 순수 Dart 유틸리티뿐입니다.
- **`data`가 `domain`을 구현합니다.** 네트워크·파일 에러를 도메인 실패 타입으로 변환하므로, 상위 레이어는 Dio를 몰라도 됩니다.
- **`presentation`은 유스케이스를 호출합니다.** 데이터 소스를 직접 참조하지 않습니다.
- **`core`는 다른 앱 레이어를 import하지 않습니다.** 도메인 타입이 필요한 위젯(상태 배지, 엔티티 목록 아이템 등)은 `core/design/`이 아니라 `presentation/common/`에 둡니다. 도메인 값과 디자인 토큰의 매핑(예: 토큰 클래스의 extension) 역시 `presentation/common/`에 둡니다. 라우터도 화면을 import해야 하므로 `core/`가 아니라 `presentation/router/`에 둡니다.

## 레이어별 규칙

### core/config: 빌드 시 환경 설정 주입

서버 주소와 실행 환경은 코드에 하드코딩하지 않습니다. 빌드 시점에 주입하고, 누락되거나 잘못된 값이면 앱 시작 단계에서 즉시 실패(fail-fast)시킵니다.

```
flutter run --dart-define-from-file=config/env/dev.env --dart-define-from-file=config/secrets.json
```

```dart
class AppConfig {
  const AppConfig({required this.env, required this.baseUrl});

  final String env;
  final String baseUrl;

  static const _env = String.fromEnvironment('APP_ENV');
  static const _baseUrl = String.fromEnvironment('APP_BASE_URL');

  static AppConfig get current {
    if (_env.isEmpty || _baseUrl.isEmpty) throw StateError('Run with --dart-define-from-file=config/env/dev.env');
    if (kReleaseMode && _env != 'prod') throw StateError('A release build must use config/env/prod.env');
    return const AppConfig(env: _env, baseUrl: _baseUrl);
  }
}

@Riverpod(keepAlive: true)
AppConfig appConfig(Ref ref) => AppConfig.current; // 테스트에서는 이 Provider를 오버라이드합니다
```

공개 주소만 담은 env 파일은 저장소에 커밋하고, API 키와 토큰은 `.gitignore`에 등록한 별도 파일로 관리합니다. CI에서는 배포 대상에 맞는 env 파일을 교체해 빌드합니다.

### core/network: 서버별 DioClient 분리

서버마다 Base URL, 인증 방식, 타임아웃 정책이 다르므로 하나의 클라이언트에 조건 분기를 늘리지 않고 서버별 Provider로 분리합니다.

```dart
@Riverpod(keepAlive: true)
DioClient apiDioClient(Ref ref) {
  final config = ref.watch(appConfigProvider);
  final storage = ref.watch(storageServiceProvider);
  final client = DioClient(
    baseUrl: config.baseUrl,
    interceptors: [
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await storage.readSecure('token');
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
          handler.next(options);
        },
      ),
    ],
  );
  client.dio.options
    ..connectTimeout = const Duration(seconds: 10)
    ..receiveTimeout = const Duration(seconds: 30);
  return client;
}
```

### data/datasources

- 원격 데이터 소스는 Retrofit `@RestApi` 인터페이스로 정의하고, Provider를 같은 파일에 둡니다. `dio.get()`을 직접 호출하지 않습니다.
- `package:leaf_architecture/network.dart`는 원격 데이터 소스 파일에서만 import합니다(이유는 README 참고).
- 로컬 데이터 소스(파일, `StorageService`, 로컬 DB 등)는 Provider를 함께 제공하는 일반 클래스로 구현합니다.

```dart
@Riverpod(keepAlive: true)
PhotoRemoteDataSource photoRemoteDataSource(Ref ref) => PhotoRemoteDataSource(ref.watch(apiDioClientProvider).dio);

@RestApi()
abstract class PhotoRemoteDataSource {
  factory PhotoRemoteDataSource(Dio dio) = _PhotoRemoteDataSource;

  @GET('/photos')
  Future<List<PhotoModel>> getPhotos(@Query('page') int page);
}
```

### data/models

- `fromJson`을 포함한 `@freezed sealed class`와 `toEntity()` extension으로 구성합니다. 도메인 엔티티는 JSON 구조를 알지 못합니다.
- 알 수 없는 필드는 무시합니다. 서버에서 필드를 추가해도 구버전 앱이 깨지지 않도록 하기 위함입니다.
- 선택 필드는 방어적으로 파싱합니다. 일부 설정 블록이 손상되었더라도 응답 전체를 실패시키지 않고 해당 블록만 비어 있는 것으로 처리합니다.
- `data` 레이어 외부로 나가지 않는 내부 모델(예: Repository에서만 읽는 manifest 등)에는 `toEntity()`를 만들지 않습니다.

### data/repositories

- `domain`의 추상 Repository 인터페이스를 구현하며, Provider를 구현체와 같은 파일에 둡니다.
- 전송 계층 에러(`DioException`, 파일 I/O 에러 등)를 도메인 실패 타입으로 변환합니다. 덕분에 화면 레이어는 네트워크 라이브러리를 몰라도 적절한 오류 문구를 선택할 수 있습니다.

```dart
@riverpod
PhotoRepository photoRepository(Ref ref) => PhotoRepositoryImpl(ref.watch(photoRemoteDataSourceProvider));
```

### domain

- **entities**: 순수 Dart 클래스로 정의합니다. 단일 엔티티에 속한 비즈니스 규칙은 해당 클래스의 메서드로 둘 수 있습니다.
- **repositories**: 추상 인터페이스만 정의합니다.
- **usecases**: 기능 단위로 묶은 얇은 진입점 클래스입니다. Provider는 `di/usecase_providers.dart`에서 등록합니다.
- **services**: 저장소 없이 엔티티만으로 계산을 수행하는 순수 함수·클래스입니다(가격 계산, 일정 산출 등). 유스케이스로 불필요하게 감싸지 않고 직접 호출합니다.

### presentation

- ViewModel은 `@riverpod` Notifier로 구현합니다. 유스케이스를 호출하고 Freezed 상태 객체를 노출합니다.
- View는 상태를 watch하고, 컨트롤러·애니메이션·플랫폼 뷰 등 UI 고유 관심사만 관리합니다.
- 일회성 이벤트(다이얼로그, 화면 이동, 스낵바 등)는 `build` 내부가 아니라 특정 필드를 선택한(`select`) `ref.listen`으로 처리합니다.
- 상태에 큰 목록이 포함된다면 `@Freezed(equal: false)`를 사용해 깊은 비교 대신 참조 동일성만 비교합니다.

```dart
@riverpod
class PhotoViewModel extends _$PhotoViewModel {
  @override
  PhotoState build() => const PhotoState();

  Future<void> load() async {
    state = state.copyWith(status: PhotoStatus.loading);
    try {
      final photos = await ref.read(photoUseCaseProvider).getPhotos(1);
      if (ref.mounted) state = state.copyWith(status: PhotoStatus.loaded, photos: photos);
    } on PhotoFailure catch (failure) {
      if (ref.mounted) state = state.copyWith(status: PhotoStatus.failure, error: failure.kind);
    }
  }
}
```

### presentation/router: go_router

- 라우팅에는 [go_router](https://pub.dev/packages/go_router)를 사용합니다. URL 경로 기반으로 화면을 찾으므로 딥링크나 푸시 알림 진입도 앱 내부 이동과 동일한 방식으로 처리할 수 있습니다.
- 라우터는 `presentation/router/app_router.dart`에 단일 `keepAlive` Provider로 정의합니다.
- 라우터 Provider 내부에서는 `ref.watch`를 호출하지 않습니다. 값이 바뀔 때마다 `GoRouter`가 재생성되어 내비게이션 스택이 초기화되기 때문입니다. 리다이렉트 판단에 필요한 값은 `redirect` 콜백 안에서 `ref.read`로 읽습니다.
- 모든 경로는 상수로 관리하며, 화면 코드에 경로 문자열을 직접 작성하지 않습니다.
- 딥링크·경로로 직접 진입할 수 있는 화면은 경로 파라미터의 `id`만 전달받고, 나머지 데이터는 Provider에서 조회합니다. 알림이나 외부 링크는 경로 외에 객체를 넘겨줄 수 없기 때문입니다.
- 경로로 직접 진입할 수 있는 화면은 `push` 반환값으로 결과를 돌려주지 않습니다. 딥링크로 열렸을 때는 결과를 기다리는 이전 화면이 존재하지 않으므로, 이전 화면에 알릴 변경 사항은 ViewModel 상태를 통해 전달합니다.
- 온보딩이나 로그인 여부 같은 조건부 이동은 `redirect`에서 처리합니다. 화면 밖에서 조건이 바뀐다면(로그아웃 등) `refreshListenable`로 리다이렉트를 다시 평가합니다.
- 하단 탭 구조는 `StatefulShellRoute.indexedStack`을 사용해 탭별 내비게이션 스택을 독립적으로 유지합니다.
- 다이얼로그와 바텀시트는 라우트로 등록하지 않고 `showDialog`, `showModalBottomSheet`로 표시합니다.

```dart
abstract final class Routes {
  static const onboarding = '/onboarding';
  static const photos = '/photos';
  static String photo(int id) => '/photos/$id';
}

@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final router = GoRouter(
    initialLocation: Routes.photos,
    redirect: (context, state) {
      final onboarded = ref.read(settingsUseCaseProvider).onboardingDone();
      final atOnboarding = state.matchedLocation == Routes.onboarding;
      if (!onboarded) return atOnboarding ? null : Routes.onboarding;
      return atOnboarding ? Routes.photos : null;
    },
    routes: [
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(
        path: Routes.photos,
        builder: (context, state) => const PhotoScreen(),
        routes: [
          // 하위 경로로 두면 딥링크로 바로 진입해도 목록 화면이 아래에 쌓여 뒤로 가기로 목록에 복귀할 수 있습니다
          GoRoute(
            path: ':id',
            builder: (context, state) => PhotoDetailScreen(photoId: int.parse(state.pathParameters['id']!)),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}
```

### 사용자 동작: Mutation

저장, 삭제, 결제처럼 사용자 액션 중 **실패 피드백을 표시해야 하거나 항목별 실행 상태를 추적해야 하는 동작**은 Riverpod의 `Mutation`으로 감쌉니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)가 권장하는 Command 패턴을 Riverpod 방식으로 구현한 것입니다. 화면 표시용 데이터 조회는 기존처럼 ViewModel 상태로 관리합니다.

- `Mutation`은 ViewModel 파일 최상위에 선언하고, `run`은 ViewModel 메서드 안에서 호출합니다. View는 `Mutation`의 상태만 구독합니다.
- `run`은 예외를 다시 던집니다. ViewModel에서 예외를 잡아 삼키고, 실패 안내는 View가 `hasError`를 감지해 표시합니다.
- `Mutation` 자체는 중복 실행을 막아 주지 않습니다. 메서드 첫 줄에서 `isPending`이면 즉시 반환하고, View에서도 `isPending`인 동안 버튼을 비활성화합니다.
- 동일한 동작을 항목별로 따로 추적하려면 키를 부여합니다(`favoritePhotoMutation(photoId)`).
- 실패 표시가 필요 없고 단일 대상으로만 실행되는 동작(권한 요청 후 화면 이동 등)은 상태 필드 하나로 충분합니다.
- 검색어 입력이나 센서 값처럼 연속 발생하는 이벤트는 `Mutation`이 아니라 debounce 또는 throttle로 제어합니다.
- **실험적(experimental) API입니다.** `package:flutter_riverpod/experimental/mutation.dart`에서 import하며, 메이저 버전이 오르지 않아도 API가 변경될 수 있습니다. Riverpod 업그레이드 시 체인지로그의 Mutation 항목을 반드시 확인합니다.

```dart
final favoritePhotoMutation = Mutation<void>();

@riverpod
class PhotoViewModel extends _$PhotoViewModel {
  // ...

  Future<void> favorite(int photoId) async {
    final mutation = favoritePhotoMutation(photoId);
    if (ref.read(mutation).isPending) return;
    try {
      await mutation.run(ref, (tsx) => tsx.get(photoUseCaseProvider).favorite(photoId));
    } catch (_) {
      // 실패는 Mutation 상태를 통해 화면에 표시하므로 여기서는 무시합니다
    }
  }
}
```

```dart
// View
final favorite = favoritePhotoMutation(photo.id);
final saving = ref.watch(favorite).isPending;
ref.listen(favorite, (_, next) {
  if (next.hasError) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings.favoriteFailed)));
});

IconButton(
  onPressed: saving ? null : () => ref.read(photoViewModelProvider.notifier).favorite(photo.id),
  icon: const Icon(Icons.star),
);
```

## 의존성 주입

ViewModel, 유스케이스, Repository, 데이터 소스, `DioClient`, `AppConfig`, 그리고 `StorageService`나 앱 디렉터리 같은 인프라까지 모두 Riverpod(`@riverpod`)으로 주입합니다.

GetIt 같은 서비스 로케이터는 사용하지 않습니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)는 전역으로 접근 가능한 객체를 피하고 명시적 의존성 주입을 사용할 것을 강하게 권장하는데, 어디서든 호출할 수 있는 `getIt<T>()`가 바로 전역 상태에 해당하기 때문입니다.

비동기 초기화가 필요한 인프라는 기본 구현이 없는 Provider로 선언해 두고, `main`에서 `runApp` 전에 초기화한 뒤 `ProviderScope`에서 오버라이드합니다. `storageServiceProvider`는 이 패키지가 기본 제공하며, 앱 고유 인프라는 `di/`에 정의합니다.

```dart
// di/infrastructure.dart
@Riverpod(keepAlive: true)
Directory appSupportDirectory(Ref ref) => throw UnimplementedError('main에서 오버라이드해야 합니다');
```

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService.open();
  final directory = await getApplicationSupportDirectory();
  runApp(ProviderScope(
    overrides: [
      storageServiceProvider.overrideWithValue(storage),
      appSupportDirectoryProvider.overrideWithValue(directory),
    ],
    child: const App(),
  ));
}
```

- 테스트에서도 동일한 Provider를 Fake 구현체로 오버라이드합니다.
- 위젯 트리 외부에서 실행되는 코드(백그라운드 작업, 네이티브 플랫폼 콜백 등)에는 앱의 `ProviderContainer`를 전달합니다. `main`에서 컨테이너를 생성해 `UncontrolledProviderScope`에 넘기고, 콜백 내부에서 `container.read(...)`로 Provider를 조회합니다.

## 로컬 저장소 선택 기준

| 데이터 유형 | 권장 저장소 |
|---|---|
| 간단한 키-값 설정 (닫은 공지, 플래그 등) | `StorageService.write` / `read` |
| 민감 정보 (인증 토큰 등) | `StorageService.writeSecure` / `readSecure` |
| 콘텐츠 해시 기반 불변 파일 (다운로드 리소스 등) | 앱 지원 디렉터리(Application Support)의 일반 파일 |
| 생성·수정·조회가 필요한 사용자 데이터 (즐겨찾기, 기록 등) | `drift` 같은 로컬 데이터베이스 |

## 코드 생성

```yaml
dev_dependencies:
  build_runner: ">=2.16.2 <2.17.0"
  freezed: ^4.0.3
  json_serializable: ^6.15.2
  retrofit_generator: ^10.3.3
  riverpod_generator: ^4.0.9
```

- `dart run build_runner build`로 코드를 생성합니다.
- `build_runner`는 당분간 2.17 미만으로 유지합니다. 2.17은 `build` 5를 요구하는데 `riverpod_generator`가 아직 지원하지 않기 때문입니다.
- `build_runner`는 2.16.2 이상을 사용합니다. 최신 `freezed`가 `analyzer` 14.7을 가져오면 2.16.1에서는 컴파일되지 않습니다.
- 중첩된 모델이 있다면 `build.yaml`에서 `json_serializable`의 `explicit_to_json: true`를 활성화합니다.
- `analysis_options.yaml`에 `formatter: page_width: 120`을 설정합니다. 기본값(80)에서는 포매터가 한 줄 `if` 문을 줄바꿈해 `curly_braces_in_flow_control_structures` 린트에 걸릴 수 있습니다.
- 생성된 파일의 커밋 여부는 프로젝트별로 결정합니다. 커밋해 두면 저장소를 새로 클론했을 때 별도 코드 생성 없이 바로 빌드할 수 있습니다.

## 리뷰 체크리스트

- [ ] `lib/domain/`이 Flutter, Dio, `data`, `presentation`, 로컬 저장소를 import하지 않는다.
- [ ] `lib/core/`가 `domain`, `data`, `presentation`, `di`를 import하지 않는다.
- [ ] 모든 원격 데이터 소스가 Retrofit 인터페이스로 정의되어 있고, 직접 호출하는 `dio.get()`이 없다.
- [ ] 모든 모델이 `fromJson`을 포함한 Freezed `sealed class`이며, `domain`으로 전달되는 모델에는 `toEntity()`가 있다.
- [ ] Repository Provider는 구현체와 같은 파일에 있고, ViewModel은 수동 Provider가 아니라 `@riverpod`로 정의한다.
- [ ] 서비스 로케이터를 쓰지 않는다. 비동기 인프라는 `main`에서 초기화해 `ProviderScope(overrides: ...)`로 주입한다.
- [ ] 라우터는 `presentation/router/`의 단일 `go_router` Provider이며, 내부에서 `ref.watch`를 호출하지 않는다.
- [ ] 경로는 상수로 관리하고, 딥링크·경로로 진입 가능한 화면은 경로 파라미터의 `id`만 받는다.
- [ ] 실패 피드백이 필요한 사용자 동작은 `Mutation`으로 감싸고, `run`은 ViewModel에서 호출하며, 버튼은 `isPending`인 동안 비활성화한다.
- [ ] `flutter analyze`에서 경고나 에러가 없다.
