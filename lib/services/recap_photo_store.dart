import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 리캡 마지막 장에 사용자가 직접 넣은 사진(2026-12).
///
/// 기본 사진은 위키미디어의 무료 라이선스 사진인데 드라이버마다 품질이 들쭉날쭉하고
/// 없는 드라이버도 있다. 그래서 공유용 마지막 장만큼은 자기 사진(직관 사진 등)으로
/// 바꿀 수 있게 했다. 사진은 기기 안(앱 문서 폴더)에만 복사해 두고 서버로 보내지
/// 않는다 — 갤러리에서 원본을 지워도 리캡이 깨지지 않게 하려는 복사다.
class RecapPhotoStore {
  const RecapPhotoStore({this.season = 2026});

  final int season;

  String get _key => 'recap_${season}_custom_photo';

  /// 저장해 둔 사진. 없거나 파일이 사라졌으면 null.
  Future<File?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final file = await _resolve(prefs.getString(_key));
    return file != null && file.existsSync() ? file : null;
  }

  /// 저장값은 파일 이름뿐이다 — iOS 는 앱을 업데이트하면 문서 폴더의 절대 경로가
  /// 바뀔 수 있어서, 경로를 통째로 저장하면 사진이 조용히 사라진다.
  Future<File?> _resolve(String? stored) async {
    if (stored == null || stored.isEmpty) return null;
    final name = stored.split(RegExp(r'[/\\]')).last;
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$name');
  }

  /// [sourcePath] 의 사진을 앱 폴더로 복사하고 그 파일을 돌려준다.
  Future<File> save(String sourcePath) async {
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString(_key);
    final directory = await getApplicationDocumentsDirectory();
    final dot = sourcePath.lastIndexOf('.');
    final extension = dot < 0 || sourcePath.length - dot > 6
        ? '.jpg'
        : sourcePath.substring(dot);
    // 이름에 시각을 넣는다 — 같은 경로를 덮어쓰면 이미지 캐시가 옛 사진을 보여 준다.
    final target = File(
      '${directory.path}/recap_${season}_photo_'
      '${DateTime.now().millisecondsSinceEpoch}$extension',
    );
    final saved = await File(sourcePath).copy(target.path);
    await prefs.setString(_key, saved.uri.pathSegments.last);
    _delete(await _resolve(previous));
    return saved;
  }

  /// 기본 사진으로 되돌린다.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString(_key);
    await prefs.remove(_key);
    _delete(await _resolve(previous));
  }

  void _delete(File? file) {
    if (file == null) return;
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // 지우지 못해도 기능에는 영향이 없다(남는 파일 하나).
    }
  }
}
