/// Vercel 웹앱 origin — `/api/standings`·`/api/race-results` 가 여기에 있다.
///
/// 이름에 News 가 붙은 건 소식 API 가 이 상수를 처음 썼기 때문이다(그 API 는
/// 2026-12 에 없앴다). 빌드 플래그 이름(`NEWS_API_BASE_URL`)이 스크립트·문서에
/// 퍼져 있어 식별자를 그대로 둔다.
///
/// apex(`formulamagazine.kr`)는 www 로 308 리다이렉트되므로 www 를 직접 쓴다.
///   flutter run --dart-define=NEWS_API_BASE_URL=http://localhost:3000
const String kNewsApiBaseUrl = String.fromEnvironment(
  'NEWS_API_BASE_URL',
  defaultValue: 'https://www.formulamagazine.kr',
);
