# 아키텍처 가이드

`leaf_architecture` 위에 Flutter 앱을 어떻게 짜는지 정리한 문서입니다. Clean Architecture 레이어, Riverpod 기반 MVVM 화면, 그리고 레이어를 서로 떼어 두는 몇 가지 규칙을 다룹니다.

[English](ARCHITECTURE.md) · **한국어**

실제로 돌아가는 예제는 [leaf-architecture-demo](https://github.com/leafworks-team/leaf-architecture-demo)에 있습니다.

## 폴더 구조

```
lib/
├── main.dart
├── core/                   앱의 업무를 모르는 기반
│   ├── config/             빌드할 때 넣는 설정(AppConfig)
│   ├── network/            서버마다 DioClient provider 하나
│   ├── design/             디자인 토큰 · 테마 · 업무와 상관없는 컴포넌트 (파일 하나면 themes/)
│   └── utils/              작은 순수 함수(날짜 · 거리 · 포맷)
├── di/                     시작할 때 main 이 채우는 인프라 provider, 유스케이스 provider
├── domain/                 이 앱만의 규칙
│   ├── entities/           업무 객체
│   ├── repositories/       추상 Repository
│   ├── usecases/           화면이 부르는 얇은 진입점
│   └── services/           저장소 없이 계산만 하는 순수 로직
├── data/                   앱 바깥과 닿는 모든 것
│   ├── datasources/        Retrofit API · 파일 · 로컬 저장소
│   ├── models/             fromJson 과 toEntity() 가 있는 Freezed 모델
│   └── repositories/       Repository 구현과 그 provider
├── presentation/
│   ├── <기능>/
│   │   ├── view/           화면 (ConsumerWidget / ConsumerStatefulWidget)
│   │   ├── viewmodels/     @riverpod Notifier
│   │   ├── state/          화면 상태 (Freezed)
│   │   └── widget/         이 기능에서만 쓰는 위젯
│   ├── router/             go_router 경로와 이동 조건(redirect)
│   └── common/             domain 타입이 필요한, 여러 기능이 같이 쓰는 위젯
└── l10n/
```

## 의존 규칙

```
presentation  →  domain  ←  data
        ↘          ↓          ↙
                 core
```

- **domain 은 앱의 다른 레이어에 의존하지 않습니다.** Flutter, Dio, 저장소를 모릅니다. 예외는 `core/utils` 의 순수 Dart 코드뿐입니다.
- **data 가 domain 을 구현합니다.** 통신 에러를 domain 의 실패 타입으로 바꿔서, 위쪽 레이어는 Dio 를 몰라도 됩니다.
- **presentation 은 유스케이스를 부릅니다.** 데이터 소스를 직접 부르지 않습니다.
- **core 는 앱 레이어를 import 하지 않습니다.** domain 타입이 필요한 위젯(상태 배지, 엔티티를 보여 주는 목록 줄)은 `core/design/` 이 아니라 `presentation/common/` 에 둡니다. domain 값과 디자인 토큰을 잇는 매핑도 거기에 둡니다(예: 토큰 클래스의 extension). 라우터도 화면을 import 해야 해서 `core/` 가 아니라 `presentation/router/` 에 둡니다.

## 레이어별 규칙

### core/config: 빌드할 때 넣는 설정

서버 주소와 환경은 코드에 두지 않습니다. 빌드할 때 넣고, 빠졌거나 잘못됐으면 바로 멈춥니다.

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
AppConfig appConfig(Ref ref) => AppConfig.current; // 테스트는 이 provider 를 바꿔 끼웁니다
```

공개 주소만 든 env 파일은 커밋하고, 키와 토큰은 git 이 무시하는 파일에 둡니다. CI 는 대상에 맞는 env 파일을 바꿔 넣습니다.

### core/network: 서버마다 DioClient 하나

서버마다 주소, 인증, 타임아웃이 다르니 클라이언트 하나에 예외를 늘리지 말고 provider 를 따로 둡니다.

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

- 원격 데이터 소스는 Retrofit `@RestApi` 인터페이스입니다. provider 는 같은 파일에 둡니다. `dio.get()` 을 손으로 부르지 않습니다.
- `package:leaf_architecture/network.dart` 는 이 파일들에서만 import 합니다(이유는 README 참고).
- 로컬 데이터 소스(파일, `StorageService`)는 provider 가 붙은 일반 클래스입니다.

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

- `fromJson` 이 있는 `@freezed sealed class` 와 `toEntity()` extension 을 둡니다. 엔티티는 JSON 을 모릅니다.
- 모르는 필드는 무시합니다. 서버가 필드를 더해도 옛 앱이 깨지지 않습니다.
- 없어도 되는 칸은 너그럽게 읽습니다. 설정 묶음 하나가 깨졌으면 응답 전체를 실패시키지 말고 그 묶음만 없는 것으로 봅니다.
- data 레이어 밖으로 나가지 않는 모델(예: Repository 만 읽는 manifest)에는 `toEntity()` 가 필요 없습니다.

### data/repositories

- domain 인터페이스를 구현합니다. provider 는 구현 옆에 둡니다.
- 통신 에러(`DioException`, 파일 에러)를 domain 의 실패 타입으로 바꿉니다. 화면은 네트워크 라이브러리를 몰라도 문구를 고를 수 있습니다.

```dart
@riverpod
PhotoRepository photoRepository(Ref ref) => PhotoRepositoryImpl(ref.watch(photoRemoteDataSourceProvider));
```

### domain

- **entities**: 일반 Dart 클래스입니다. 엔티티 하나에 딸린 업무 규칙은 그 클래스의 메서드로 둬도 됩니다.
- **repositories**: 추상 클래스만 둡니다.
- **usecases**: 영역별로 묶은 얇은 클래스입니다. `di/usecase_providers.dart` 에서 만듭니다.
- **services**: 저장소 없이 엔티티로 계산만 하는 순수 함수나 클래스입니다(가격 규칙, 일정 계산 같은 것). 유스케이스로 감싸지 않고 바로 부릅니다.

### presentation

- ViewModel 은 `@riverpod` Notifier 입니다. 유스케이스를 부르고 Freezed 상태를 내보냅니다.
- 화면은 상태를 watch 하고, 화면에만 필요한 것(컨트롤러, 애니메이션, 플랫폼 뷰)만 가집니다.
- 한 번만 일어나는 일(다이얼로그, 화면 이동, 스낵바)은 `build` 가 아니라 고른 필드에 대한 `ref.listen` 으로 처리합니다.
- 상태에 큰 목록이 있으면 `@Freezed(equal: false)` 로 깊은 비교 대신 같은 객체인지만 봅니다.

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

- 라우팅은 [go_router](https://pub.dev/packages/go_router) 로 합니다. 주소로 화면을 찾기 때문에, 딥링크나 알림으로 여는 화면도 앱 안에서 이동할 때와 같은 방식으로 다룹니다.
- 라우터는 `presentation/router/app_router.dart` 의 keepAlive provider 하나입니다.
- 라우터 provider 에서는 `ref.watch` 하지 않습니다. 값이 바뀔 때마다 라우터가 새로 만들어져서 쌓인 화면이 사라집니다. 이동 조건에 필요한 값은 `redirect` 안에서 `ref.read` 로 읽습니다.
- 경로는 상수로 둡니다. 화면 코드에 경로 문자열을 직접 쓰지 않습니다.
- 주소로 열 수 있는 화면은 경로의 id 만 받고, 나머지는 provider 에서 찾습니다. 알림이나 링크는 주소 하나만 넘겨주기 때문입니다.
- 주소로 열 수 있는 화면은 결과를 `push` 의 반환값으로 돌려주지 않습니다. 알림이나 링크로 열면 결과를 기다리는 화면이 없습니다. 이전 화면이 알아야 하는 일은 ViewModel 상태로 알립니다.
- 첫 실행 안내나 로그인처럼 조건에 따라 보내는 이동은 `redirect` 에서 처리합니다. 조건이 화면 밖에서 바뀌면(로그아웃 등) `refreshListenable` 로 다시 검사합니다.
- 탭은 `StatefulShellRoute.indexedStack` 으로 만들어서, 탭마다 쌓인 화면을 따로 둡니다.
- 다이얼로그와 바텀시트는 경로로 만들지 않고 `showDialog`, `showModalBottomSheet` 로 띄웁니다.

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
          // 하위 경로라서 이 주소로 바로 열어도 아래에 목록이 깔리고, 뒤로 가면 목록으로 돌아갑니다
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

저장, 삭제, 결제처럼 사용자가 누르는 동작 가운데 **실패를 보여 줘야 하거나 항목별로 실행 상태를 나눠야 하는 것**은 Riverpod 의 `Mutation` 으로 감쌉니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)가 권장하는 Command 패턴을 Riverpod 에서 쓰는 방법입니다. 화면을 채우는 데이터 불러오기는 지금처럼 ViewModel 상태로 다룹니다.

- Mutation 은 ViewModel 파일 최상위에 두고, `run` 은 ViewModel 메서드 안에서 부릅니다. 화면은 Mutation 상태만 봅니다.
- `run` 은 실패를 다시 던집니다. ViewModel 에서 잡고, 실패 알림은 화면이 `hasError` 를 보고 띄웁니다.
- Mutation 은 같은 동작이 두 번 도는 것을 막지 않습니다. 메서드 첫 줄에서 `isPending` 이면 돌아가고, 화면은 `isPending` 인 동안 버튼을 끕니다.
- 같은 동작을 항목마다 따로 보려면 키를 붙입니다(`favoritePhotoMutation(photoId)`).
- 실패를 보여 주지 않고 항목도 하나뿐인 동작(권한을 물은 뒤 다음 화면으로 가기 같은 것)은 상태 필드 하나로 충분합니다.
- 연속으로 들어오는 입력(검색어, 센서 값)은 Mutation 이 아니라 debounce, throttle 로 줄입니다.
- **실험 기능입니다.** `package:flutter_riverpod/experimental/mutation.dart` 로 불러오고, 메이저 버전이 아니어도 사용법이 바뀔 수 있습니다. Riverpod 을 올릴 때 변경 기록에서 Mutation 항목을 확인합니다.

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
      // 실패는 Mutation 상태로 화면에 보여서 여기서는 넘깁니다
    }
  }
}
```

```dart
// 화면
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

ViewModel, 유스케이스, Repository, 데이터 소스, DioClient, AppConfig, 그리고 `StorageService`와 앱 폴더 같은 인프라까지 모두 Riverpod(`@riverpod`)으로 주입합니다.

GetIt 같은 서비스 로케이터는 쓰지 않습니다. [Flutter 아키텍처 가이드](https://docs.flutter.dev/app-architecture/recommendations)는 앱에 전역으로 꺼내 쓰는 객체가 없도록 의존성 주입을 강하게 권장하는데, 어디서든 부르는 `getIt<T>()`가 바로 그런 전역 객체입니다.

비동기로만 준비되는 인프라는 값이 없는 provider 로 두고, `main`이 `runApp` 전에 준비해서 덮어씁니다. 이 패키지는 `storageServiceProvider`를 이미 제공하고, 앱에만 필요한 것은 `di/`에 둡니다.

```dart
// di/infrastructure.dart
@Riverpod(keepAlive: true)
Directory appSupportDirectory(Ref ref) => throw UnimplementedError('main 에서 넣음');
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

- 테스트도 같은 provider 를 가짜로 덮어씁니다.
- 위젯 트리 밖에서 도는 코드(백그라운드 콜백, 네이티브 플랫폼 콜백)는 앱의 `ProviderContainer`를 받아 씁니다. `main`에서 만들어 `UncontrolledProviderScope`에 넘기고, `container.read(...)`로 provider 를 읽습니다.

## 로컬 저장소 고르기

| 데이터 | 어디에 |
|---|---|
| 작은 키-값 설정(닫은 공지, 플래그) | `StorageService.write` / `read` |
| 비밀 값(토큰) | `StorageService.writeSecure` / `readSecure` |
| 받아서 바뀌지 않는 파일(내용 해시 이름) | 앱 지원 폴더의 일반 파일 |
| 사용자가 만들고 고치고 찾는 기록(즐겨찾기, 기록) | drift 같은 데이터베이스 |

## 코드 생성

```yaml
dev_dependencies:
  build_runner: ">=2.16.2 <2.17.0"
  freezed: ^4.0.3
  json_serializable: ^6.15.2
  retrofit_generator: ^10.3.3
  riverpod_generator: ^4.0.9
```

- `dart run build_runner build` 로 만듭니다.
- build_runner 는 당분간 2.17 아래에 둡니다. 2.17 은 build 5 를 쓰는데 riverpod_generator 가 아직 지원하지 않습니다.
- build_runner 는 2.16.2 부터 씁니다. 새 freezed 가 analyzer 14.7 을 가져오면 2.16.1 은 컴파일되지 않습니다.
- 모델 안에 모델이 있으면 `build.yaml` 에서 json_serializable 의 `explicit_to_json: true` 를 켭니다.
- `analysis_options.yaml` 에 `formatter: page_width: 120` 을 둡니다. 기본값 80 이면 포매터가 한 줄 `if` 를 쪼개서 `curly_braces_in_flow_control_structures` 린트에 걸립니다.
- 생성 파일을 커밋할지는 프로젝트마다 정합니다. 커밋하면 새로 받은 사람이 생성기를 돌리지 않고도 빌드할 수 있습니다.

## 리뷰 체크리스트

- [ ] `lib/domain/` 이 Flutter, Dio, data, presentation, 저장소를 import 하지 않는다.
- [ ] `lib/core/` 가 domain, data, presentation, di 를 import 하지 않는다.
- [ ] 원격 데이터 소스는 모두 Retrofit 인터페이스다. 손으로 쓴 `dio.get()` 이 없다.
- [ ] 모델은 모두 `fromJson` 이 있는 Freezed sealed class 이고, domain 으로 나가면 `toEntity()` 가 있다.
- [ ] Repository provider 는 구현 옆에 있고, ViewModel 은 손으로 만든 provider 가 아니라 `@riverpod` 다.
- [ ] 서비스 로케이터를 쓰지 않는다. 비동기 인프라는 `main`에서 열어 `ProviderScope(overrides: ...)`로 넣는다.
- [ ] 라우터는 `presentation/router/` 의 go_router provider 하나이고, 그 provider 에서 `ref.watch` 하지 않는다.
- [ ] 경로는 상수이고, 주소로 열 수 있는 화면은 경로의 id 만 받는다.
- [ ] 실패를 보여 줘야 하는 사용자 동작은 Mutation 으로 감싸고, `run` 은 ViewModel 에서 부르며, 버튼은 `isPending` 인 동안 꺼진다.
- [ ] `flutter analyze` 에 문제가 없다.
