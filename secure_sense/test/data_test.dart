import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_sense/services/api_config.dart';
import 'package:secure_sense/services/crime_data_api.dart';
import 'package:secure_sense/services/network_connectivity.dart';

void main() {
  test('crime data keeps good rows and skips malformed ones', () {
    final records = CrimeDataApi.parse('''[
      {"state":"Selangor","district":"Klang","category":"assault","type":"all","date":"2020-01-01","count":5},
      {"state":"Johor","date":"2020-02-01","count":"7"},
      {"state":"Kedah","date":"bad","count":1},
      {"state":"Perak","date":"2020-01-01","count":null},
      42]''');
    expect(records.map((r) => (r.state, r.count)),
        [('Selangor', 5), ('Johor', 7)]);
  });

  test('backend URLs come from either .env style', () {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://h/app/');
    expect('${ApiConfig.feedback}', 'http://h/app/api/submit_feedback.php');
    expect('${ApiConfig.crimeData}', 'http://h/app/api/get_crime_data.php');

    dotenv.testLoad(fileInput: 'API_URL=http://h/app/api/get_crime_data.php');
    expect('${ApiConfig.feedback}', 'http://h/app/api/submit_feedback.php');

    dotenv.testLoad(fileInput: 'OTHER=1');
    expect(ApiConfig.feedback, isNull);
    expect(ApiConfig.crimeData, isNull);
  });

  test('any usable interface counts as online', () {
    bool online(List<ConnectivityResult> r) => NetworkConnectivity.isOnlineFrom(r);
    expect(online([ConnectivityResult.vpn]), isTrue);
    expect(online([ConnectivityResult.none]), isFalse);
    expect(online([]), isFalse);
  });
}
