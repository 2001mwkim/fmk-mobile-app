import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// WEC 하이퍼카 제조사의 표시 색(collector `data/wec.json` 의 `manufacturers[].id` 기준).
///
/// MY WEC TEAM 으로 고른 제조사의 줄을 왼쪽 세로 줄 하나로 표시할 때만 쓴다 — 로고는
/// 쓰지 않는다. 검정 배경에서 보이도록 각 브랜드 색을 어림한 값이고(F1 팀 컬러처럼
/// 테마와 무관한 const), 목록에 없는 제조사는 [AppColors.genesisMagma] 로 둔다.
/// 시즌에 새 제조사가 들어오면 여기에 한 줄 추가할 것.
const Map<String, Color> _wecManufacturerColors = {
  'genesis': AppColors.genesisMagma,
  'toyota': Color(0xFFEB0A1E),
  'ferrari': Color(0xFFDC0000),
  'bmw': Color(0xFF1C8CE0),
  'cadillac': Color(0xFFC8A45A),
  'aston-martin': Color(0xFF00A489),
  'mclaren': Color(0xFFFF8000),
  'ford': Color(0xFF3F7FE0),
  'alpine': Color(0xFF2293D1),
  'peugeot': Color(0xFFB8C400),
};

Color wecManufacturerColor(String? id) =>
    _wecManufacturerColors[id] ?? AppColors.genesisMagma;
