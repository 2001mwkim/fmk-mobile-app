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
    final path = prefs.getString(_key);
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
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
    await prefs.setString(_key, saved.path);
    _delete(previous);
    return saved;
  }

  /// 기본 사진으로 되돌린다.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString(_key);
    await prefs.remove(_key);
    _delete(previous);
  }

  void _delete(String? path) {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // 지우지 못해도 기능에는 영향이 없다(남는 파일 하나).
    }
  }
}
