import 'package:flutter_test/flutter_test.dart';
import 'package:secret_santa/main.dart';

void main() {
  test('each participant gives to the next, with wraparound', () {
    const friends = [
      Friend('Анна', '10000'),
      Friend('Борис', '20000'),
      Friend('Вера', '30000'),
      Friend('Дима', '40000'),
    ];
    expect(
      List.generate(
        friends.length,
        (index) => recipientFor(friends, index).name,
      ),
      ['Борис', 'Вера', 'Дима', 'Анна'],
    );
  });

  test('personal link preserves names with URL punctuation', () {
    const friend = Friend('Анна + & #', '10000');
    final uri = Uri.parse(giftLink(friend));
    expect(Uri.splitQueryString(uri.fragment)['to'], friend.name);
    expect(uri.query, isEmpty);
  });
}
