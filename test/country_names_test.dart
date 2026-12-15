import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/data/country_names.dart';

void main() {
  test(
    'copre tutti i codici nazionali e territoriali in entrambe le lingue',
    () {
      expect(countryNamesItByCode, hasLength(257));
      expect(countryNamesEnByCode, hasLength(257));
      expect(
        countryNamesItByCode.keys.toSet(),
        countryNamesEnByCode.keys.toSet(),
      );
      expect(countryNamesItByCode.values, everyElement(isNotEmpty));
      expect(countryNamesEnByCode.values, everyElement(isNotEmpty));
    },
  );

  test('localizza Paesi e territori che prima non erano coperti', () {
    expect(countryNamesItByCode['GL'], 'Groenlandia');
    expect(countryNamesEnByCode['GL'], 'Greenland');
    expect(countryNamesItByCode['XK'], 'Kosovo');
    expect(countryNamesItByCode['RE'], 'Riunione');
    expect(countryNamesItByCode['VA'], 'Città del Vaticano');
    expect(countryNamesItByCode['CQ'], 'Sark');
  });
}
