import '../models/licensed_image.dart';

/// 그랑프리별 현장 사진(위키미디어 공용, 일부는 플리커 CC) — 시즌 리캡의 "최고의 순간"·"올해의 레이스"
/// 장에 폴라로이드로 붙인다.
///
/// 2026-12 에 파일 페이지의 라이선스(CC BY / BY-SA / CC0 / 퍼블릭 도메인)를 API 로
/// 확인하고 눈으로 골랐다. 기준: 특정 드라이버·팀의 차가 주인공이 아닌 장면(서킷
/// 전경·관중·현장 분위기), 공식 로고가 크게 찍히지 않은 것. 2026 시즌 사진이 없는
/// 곳은 같은 서킷의 예전 사진이다. 마땅한 사진이 없는 그랑프리는 비워 두며, 그러면
/// 서킷 지도만 나온다. 작가·라이선스는 리캡 장 아래에 글자로 찍힌다.
const Map<String, LicensedImage> racePhotoByRaceId = {
  'australia-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/df/2026_Australian_Grand_Prix_%28028A7885%29.jpg/1280px-2026_Australian_Grand_Prix_%28028A7885%29.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:2026_Australian_Grand_Prix_(028A7885).jpg',
    author: 'Yu Chu Chin',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    modified: false,
  ),
  'japan-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/45/Suzuka_circuit_ino_station_2026.jpg/1280px-Suzuka_circuit_ino_station_2026.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Suzuka_circuit_ino_station_2026.jpg',
    author: 'Pksois23',
    license: 'CC0',
    licenseUrl: 'http://creativecommons.org/publicdomain/zero/1.0/deed.en',
    modified: false,
  ),
  'canada-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/01/Circuit_Gilles_Villeneuve_Hairpin.jpg/1280px-Circuit_Gilles_Villeneuve_Hairpin.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Circuit_Gilles_Villeneuve_Hairpin.jpg',
    author: 'magicfab',
    license: 'CC BY 2.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/2.0',
    modified: false,
  ),
  'monaco-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8f/Fairmont_Hairpin_Monaco_IMG_1012.jpg/1280px-Fairmont_Hairpin_Monaco_IMG_1012.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Fairmont_Hairpin_Monaco_IMG_1012.jpg',
    author: 'Alexander Migl',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    modified: false,
  ),
  'barcelona-catalunya-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/3c/F1_Circuit_de_Catalunya_-_Tribuna.jpg/1280px-F1_Circuit_de_Catalunya_-_Tribuna.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:F1_Circuit_de_Catalunya_-_Tribuna.jpg',
    author: 'Mutari',
    license: 'Public domain',
    licenseUrl: 'https://commons.wikimedia.org/wiki/Commons:Licensing',
    modified: false,
  ),
  'netherlands-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/7/79/Signage_at_Amsterdam_Centraal_directing_passengers_to_trains_for_the_2026_Dutch_Grand_Prix.jpeg/1280px-Signage_at_Amsterdam_Centraal_directing_passengers_to_trains_for_the_2026_Dutch_Grand_Prix.jpeg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Signage_at_Amsterdam_Centraal_directing_passengers_to_trains_for_the_2026_Dutch_Grand_Prix.jpeg',
    author: 'Robot8A',
    license: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0',
    modified: false,
  ),
  'italy-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/d4/Ferrari_fans_at_Monza.jpg/1280px-Ferrari_fans_at_Monza.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Ferrari_fans_at_Monza.jpg',
    author: 'Gzzz',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    modified: false,
  ),
  'azerbaijan-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/21/Formula_1_2026_Azerbaijan_Grand_Prix_5.jpg/1280px-Formula_1_2026_Azerbaijan_Grand_Prix_5.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Formula_1_2026_Azerbaijan_Grand_Prix_5.jpg',
    author: 'Azerbaijan Presidential Press Service',
    license: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0',
    modified: false,
  ),
  'united-states-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1b/Dyess_B-1s_make_historic_flyover_at_Formula_1_U.S._Grand_Prix%2C_Longhorn_Band_on_track.jpg/1280px-Dyess_B-1s_make_historic_flyover_at_Formula_1_U.S._Grand_Prix%2C_Longhorn_Band_on_track.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Dyess_B-1s_make_historic_flyover_at_Formula_1_U.S._Grand_Prix,_Longhorn_Band_on_track.jpg',
    author: 'Holly Cook',
    license: 'Public domain',
    licenseUrl: 'https://commons.wikimedia.org/wiki/Commons:Licensing',
    modified: false,
  ),
  'mexico-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8d/Formula_1_2016_-i---i-_%2830061627393%29.jpg/1280px-Formula_1_2016_-i---i-_%2830061627393%29.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Formula_1_2016_-i---i-_(30061627393).jpg',
    author: 'Gobierno CDMX',
    license: 'CC0',
    licenseUrl: 'http://creativecommons.org/publicdomain/zero/1.0/deed.en',
    modified: false,
  ),
  'brazil-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/24/Vista_a%C3%A9rea_del_Aut%C3%B3dromo_Jos%C3%A9_Carlos_Pace_03.jpg/1280px-Vista_a%C3%A9rea_del_Aut%C3%B3dromo_Jos%C3%A9_Carlos_Pace_03.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Vista_a%C3%A9rea_del_Aut%C3%B3dromo_Jos%C3%A9_Carlos_Pace_03.jpg',
    author: 'ProtoplasmaKid',
    license: 'CC BY-SA 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0',
    modified: false,
  ),
  'qatar-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/f4/Grand_Stand.JPG/1280px-Grand_Stand.JPG',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Grand_Stand.JPG',
    author: 'Trinidade',
    license: 'CC BY-SA 3.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/3.0',
    modified: false,
  ),
  'abu-dhabi-2026': LicensedImage(
    imageUrl:
        'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/3d/Sunset_at_Yas_Marina_circuit_-_Abu_Dhabi_2014.jpg/1280px-Sunset_at_Yas_Marina_circuit_-_Abu_Dhabi_2014.jpg',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Sunset_at_Yas_Marina_circuit_-_Abu_Dhabi_2014.jpg',
    author: 'Cesar I. Martins',
    license: 'CC BY 2.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/2.0',
    modified: false,
  ),
  // 아래 둘은 위키미디어에 마땅한 사진이 없어 플리커의 CC 사진을 쓴다(Openverse 로
  // 라이선스 확인). 출처 줄은 sourceUrl 을 보고 "Flickr"로 찍힌다.
  'china-2026': LicensedImage(
    imageUrl: 'https://live.staticflickr.com/1264/776757659_ba974de789_b.jpg',
    sourceUrl: 'https://www.flickr.com/photos/62799548@N00/776757659',
    author: 'jiazi',
    license: 'CC BY-SA 2.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-sa/2.0/',
    modified: false,
  ),
  'singapore-2026': LicensedImage(
    imageUrl: 'https://live.staticflickr.com/3501/3896307993_91b646e750_b.jpg',
    sourceUrl: 'https://www.flickr.com/photos/37325040@N07/3896307993',
    author: 'Kojach',
    license: 'CC BY 2.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/2.0/',
    modified: false,
  ),
};
