// Small tests that run without Supabase.
import 'package:flutter_test/flutter_test.dart';
import 'package:soap_opera_studio/data.dart';
import 'package:soap_opera_studio/widgets.dart';

void main() {
  test('every episode status has a label', () {
    for (final s in EpisodeStatus.values) {
      expect(statusLabel(s), isNotEmpty);
    }
  });

  test('voting episodes are labelled Voting', () {
    expect(statusLabel(EpisodeStatus.voting), 'Voting');
  });

  test('two free episodes, then only opened ones and members', () {
    Access a(List<String> opened, {bool member = false}) => Access.fromJson({
          'account': true,
          'free_total': 2,
          'opened': opened,
          'member': member,
        });
    expect(a([]).freeLeft, 2);
    expect(a(['e1']).canOpen('e2'), isTrue);
    expect(a(['e1', 'e2']).freeLeft, 0);
    expect(a(['e1', 'e2']).canOpen('e3'), isFalse);
    expect(a(['e1', 'e2']).canOpen('e1'), isTrue);
    expect(a(['e1', 'e2'], member: true).canOpen('e3'), isTrue);
    expect(a(['e1', 'e2', 'e3']).freeLeft, 0); // a former member
  });

  test('a database without memberships keeps every episode open', () {
    expect(const Access.open().allowed, isTrue);
    expect(const Access.open().canOpen('any'), isTrue);
  });

  test('plans match the ids the database accepts', () {
    expect(kPlans.map((p) => p.id).toSet(), {'monthly', 'yearly'});
    expect(planById('monthly').name, 'Monthly');
  });
}
