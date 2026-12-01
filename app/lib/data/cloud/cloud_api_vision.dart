import 'cloud_api.dart';

/// What the server saw and heard in an asset: faces (`Face/faces`), on-screen text (`Ocr/files/{id}/segments`, `Ocr/capabilities`) and the transcript (speech).
// TODO(ws3): the overlay and side-tab endpoints of the asset page.
extension CloudVisionApi on CloudApi {}
