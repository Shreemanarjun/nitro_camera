import 'package:test/test.dart';
import 'package:nitro_camera/nitro_camera.dart';

import '../support/fake_nitro_camera.dart';
import 'controller_fixtures.dart';

void main() {
  late FakeNitroCamera fake;
  late CameraController c;

  setUp(() async {
    fake = FakeNitroCamera();
    c = CameraController(device: testDevice(), native: fake);
    await c.initialize();
  });

  tearDown(() async {
    await c.dispose();
    await fake.close();
  });

  test('a throwing listener does not block later listeners', () {
    var good = 0;
    c.addListener(() => throw StateError('listener boom'));
    c.addListener(() => good++);

    expect(() => c.setActive(false), throwsStateError);
    expect(good, 1, reason: 'remaining listeners must still be notified');
  });

  test('removeListener stops future notifications', () {
    var n = 0;
    void listener() => n++;
    c.addListener(listener);
    c.setActive(false);
    expect(n, 1);

    c.removeListener(listener);
    c.setActive(true);
    expect(n, 1);
  });
}
