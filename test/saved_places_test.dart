import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zontes_connect/core/maps/saved_places.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recent places keep the newest spot first and drop duplicates', () async {
    SharedPreferences.setMockInitialValues({});
    await rememberPlace(const SavedPlace(name: 'Home', latitude: 30.0, longitude: 31.0, route: '4.2 km · 12 min'));
    await rememberPlace(const SavedPlace(name: 'Cafe', latitude: 30.1, longitude: 31.1));
    await rememberPlace(const SavedPlace(name: 'Home again', latitude: 30.0001, longitude: 31.0001, route: '1 km · 3 min'));
    final places = await loadRecentPlaces();
    expect(places, hasLength(2));
    expect(places.first.name, 'Home again');
    expect(places.first.route, '1 km · 3 min');
    expect(places.last.name, 'Cafe');
  });

  test('route line is stored and cleared', () async {
    SharedPreferences.setMockInitialValues({});
    await setDashRouteLine('8.0 km · 18 min');
    expect(await loadDashRouteLine(), '8.0 km · 18 min');
    await setDashRouteLine(null);
    expect(await loadDashRouteLine(), isNull);
  });
}
