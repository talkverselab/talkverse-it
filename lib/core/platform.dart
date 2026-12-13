import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 갤럭시(Android) / 아이폰(iOS) 분기 — 한 곳에서만 판단한다.
bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 화면 아래 시스템 영역(아이폰 홈 인디케이터, 갤럭시 제스처 바) 높이.
/// 하단 고정 버튼·목록 바닥 여백에 더해 가려지지 않게 한다.
double bottomInset(BuildContext context) => MediaQuery.paddingOf(context).bottom;

/// 두 화면(왼쪽 목록 | 오른쪽 내용) 기준 — 가로 720 이상: 아이패드(세로·가로)·안드로이드 태블릿·폴드 펼침. 일본어앱과 같은 기준.
const wideMin = 720.0;
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= wideMin;

/// 두 화면·접는 기기(듀오 등) — MediaQuery.displayFeatures 를 읽어 가려지는 만큼 비킨다(외부 리뷰 12-13, 앱 틀 한 곳 = app.dart builder).
/// - 가운데를 가르는 경첩·접힘: 한쪽 화면에만 그린다(DisplayFeatureSubScreen — 글자가 경첩에 걸리지 않게).
/// - 가장자리에 붙은 가림(카메라 구멍 등): 그 깊이만큼 안쪽 여백.
Widget avoidDisplayFeatures(BuildContext context, Widget child) {
  final mq = MediaQuery.of(context);
  // 좌우 시스템 여백(듀오의 옆 상태 표시줄, 가로 아이폰의 노치 쪽 등) — 화면마다 SafeArea 를 두지 않아도 앱 틀에서 한 번에 비킨다(uk 12-13).
  // 비킨 만큼은 MediaQuery 에서 빼 안쪽 SafeArea 가 두 번 더하지 않게 한다. 세로 아이폰·아이패드는 좌우가 0 이라 그대로.
  final side = mq.padding.left > 0 || mq.padding.right > 0;
  if (side) {
    child = ColoredBox(
      color: const Color(0xFFFFFFFF), // 비킨 자리(상태 표시줄 밑)는 흰색 — 검은 띠가 남지 않게
      child: Padding(
        padding: EdgeInsets.only(left: mq.padding.left, right: mq.padding.right),
        child: MediaQuery.removePadding(context: context, removeLeft: true, removeRight: true, child: child),
      ),
    );
  }
  final feats = mq.displayFeatures.where((f) => !f.bounds.isEmpty).toList();
  if (feats.isEmpty) return child;
  final size = mq.size;
  double l = 0, t = 0, r = 0, b = 0;
  var splits = false;
  for (final f in feats) {
    final x = f.bounds;
    final edge = x.left <= 0 || x.top <= 0 || x.right >= size.width || x.bottom >= size.height;
    final spansV = x.top <= 0 && x.bottom >= size.height; // 위아래로 가로지름(세로 경첩)
    final spansH = x.left <= 0 && x.right >= size.width;
    if ((spansV && x.left > 0 && x.right < size.width) || (spansH && x.top > 0 && x.bottom < size.height)) {
      splits = true; // 화면을 둘로 가름
    } else if (edge) {
      if (x.left <= 0 && !spansH) l = l > x.right ? l : x.right;
      if (x.right >= size.width && !spansH) r = r > size.width - x.left ? r : size.width - x.left;
      if (x.top <= 0 && !spansV) t = t > x.bottom ? t : x.bottom;
      if (x.bottom >= size.height && !spansV) b = b > size.height - x.top ? b : size.height - x.top;
    }
  }
  // 시스템 여백이 이미 덮는 만큼은 빼고 모자란 만큼만 더한다
  final p = mq.padding;
  final extra = EdgeInsets.fromLTRB((l - p.left).clamp(0, double.infinity), (t - p.top).clamp(0, double.infinity),
      (r - p.right).clamp(0, double.infinity), (b - p.bottom).clamp(0, double.infinity));
  Widget out = extra == EdgeInsets.zero ? child : Padding(padding: extra, child: child);
  if (splits) out = DisplayFeatureSubScreen(child: out);
  return out;
}
