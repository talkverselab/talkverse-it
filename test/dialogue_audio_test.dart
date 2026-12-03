import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/screens/sense_course_screen.dart';
import 'package:italian_universe/services/dialogue_audio.dart';

void main() {
  test('음성 목록을 편·턴·판으로 읽는다', () {
    final idx = DialogueAudio.parse('{"base":"https://x/","items":['
        '{"episode":"r0_life_a1","turn":1,"voice":"m","key":"audio/it/r0_life_a1/01_m.mp4?v=1","ms":1700,"text":"Ciao, Alex!"},'
        '{"episode":"r0_life_a1","turn":1,"voice":"f","key":"audio/it/r0_life_a1/01_f.mp4","ms":1700,"text":"Ciao, Stella!"}]}');
    expect(idx['r0_life_a1']![1]!['m']!.url, 'https://x/audio/it/r0_life_a1/01_m.mp4?v=1');
    expect(idx['r0_life_a1']![1]!['f']!.ms, 1700);
  });

  test('녹음 글자와 대사가 같을 때만 녹음을 쓴다', () {
    expect(DialogueAudio.sameText('Ciao, Alex! Come stai?', 'Ciao, {name}! Come stai?'), isTrue);
    expect(DialogueAudio.sameText('Ciao! Come stai?', 'ciao come stai'), isTrue);
    expect(DialogueAudio.sameText('Ciao, Alex! Come va?', 'Ciao, {name}! Come stai?'), isFalse);
    expect(DialogueAudio.sameText('Sono stanco.', 'Sono stanca.'), isFalse);
  });

  test('언어감각 영상: 서버의 정해진 자리와 파일 지문', () {
    expect(ServerLessonVideo.urlFor('L3-talk'), 'https://auth.talkverse.uk/art/video/it/sense_L3.mp4');
    expect(ServerLessonVideo.urlFor('L3-talk', 'sense_L7'), 'https://auth.talkverse.uk/art/video/it/sense_L7.mp4');
    expect(ServerLessonVideo.urlFor('L3-talk', 'https://a/b.mp4'), 'https://a/b.mp4');
    expect(ServerLessonVideo.stamped('https://a/b.mp4', {'etag': '"abc-123"'}), 'https://a/b.mp4?v=abc123');
    expect(ServerLessonVideo.stamped('https://a/b.mp4', {}), 'https://a/b.mp4');
  });
}
