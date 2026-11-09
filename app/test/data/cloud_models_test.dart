import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/data/cloud/cloud_models.dart';
import 'package:easy_mam/features/cloud/widgets/cloud_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cloud lengths and trim points are milliseconds', () {
    // As the server sends them: 196430 ms is 3:16.
    final asset = CloudAsset.fromJson({
      'id_asset': 6,
      'name': 'ANTRENMAN.mp4',
      'type': 'Video',
      'real_duration': 196430,
      'file_duration': 196430,
      'fps': 25,
    });
    expect(asset.durationSec, closeTo(196.43, 0.001));
    expect(timecode(asset.durationSec, asset.fps), '00:03:16:11');

    final trim = CloudMark.fromJson({
      'id_trim_point': 2,
      'name': 'test',
      'mark_in': 39560,
      'mark_out': 78640,
      'type': 0,
    })!;
    expect((trim.start, trim.end), (39.56, 78.64));
    expect(trim.end < asset.durationSec, isTrue);
  });

  test('the cloud is Easy MAM Cloud\'s API; settings kept with the old test server move to it', () {
    expect(const AppSettings().cloudServer, 'https://mamapi.easymediasuitecloud.com');
    expect(AppSettings.fromJson(const {}).cloudServer, 'https://mamapi.easymediasuitecloud.com');
    expect(
      AppSettings.fromJson(const {'cloud_server': 'https://catherine-retail-happened-canberra.trycloudflare.com'})
          .cloudServer,
      'https://mamapi.easymediasuitecloud.com',
    );
    expect(
      AppSettings.fromJson(const {'cloud_server': 'https://mam.example.com'}).cloudServer,
      'https://mam.example.com',
    );
  });
}
