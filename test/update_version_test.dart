import 'package:flutter_test/flutter_test.dart';
import 'package:recordame/features/update/update_service.dart';

void main() {
  test('El número que ve el usuario sube de a una décima', () {
    expect(versionFor(72), '1.7');
    expect(versionFor(75), '2.0');
    expect(versionFor(107), '5.2');
    expect(versionFor(108), '5.3');
  });
}
