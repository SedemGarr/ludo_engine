import 'package:ludo_engine/ludo_engine.dart';
import 'package:test/test.dart';

void main() {
  test('a seat keeps its look through JSON, and leaves it out when empty', () {
    const seat = Seat(id: 'a', name: 'Ama', colour: 0, avatar: 7, look: 'n1AQ');
    final back = Seat.fromJson(seat.toJson());
    expect((back.avatar, back.look), (7, 'n1AQ'));
    expect(seat.copyWith(name: 'Ama B').look, 'n1AQ');
    expect(seat.copyWith(look: '').toJson().containsKey('look'), isFalse);
  });

  test('a seat from before looks, or with a whole double for avatar, reads', () {
    final seat = Seat.fromJson({
      'id': 'a',
      'colour': 1,
      'avatar': 42.0,
      'pieces': [-1, -1, -1, -1],
    });
    expect((seat.avatar, seat.look), (42, ''));
  });
}
