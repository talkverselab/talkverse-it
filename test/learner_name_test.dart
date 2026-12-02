import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/services/learner_prefs.dart';

void main() {
  test('이름이 비면 기본 이름 Alex(남)·Stella(여)', () {
    LearnerPrefs.name.value = '';
    LearnerPrefs.gender.value = 'male';
    expect(LearnerPrefs.fill('Ciao, {name}!'), 'Ciao, Alex!');
    LearnerPrefs.gender.value = 'female';
    expect(LearnerPrefs.fill('Ciao, {name}!'), 'Ciao, Stella!');
    LearnerPrefs.name.value = 'Yuna';
    expect(LearnerPrefs.fill('Ciao, {name}!'), 'Ciao, Yuna!');
  });
}
