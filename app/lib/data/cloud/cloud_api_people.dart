import 'cloud_api.dart';
import 'cloud_client.dart';

/// Face recognition (`Face/*`): the People page, the faces of an asset and the face boxes.
extension CloudPeopleApi on CloudApi {
  /// Whether face recognition answers for this project (the web's `faceAvailable` probe:
  /// `Face/capabilities`; any error counts as no).
  Future<bool> faceAvailable() async {
    try {
      await client.get('Face/capabilities');
      return true;
    } on CloudException {
      return false;
    }
  }
}
