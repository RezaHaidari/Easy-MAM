import 'dart:typed_data';


import 'package:easy_mam/data/cloud/cloud_api_people.dart';
import 'package:easy_mam/features/contact_sheet/sheet_pdf.dart';
import 'package:easy_mam/features/duplicates/duplicates_model.dart';
import 'package:easy_mam/features/image_edit/image_transform.dart';
import 'package:easy_mam/features/timeline/timeline_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web's unit tests of the tools (tests/unit/new-features.test.ts, face.test.ts), ported.
void main() {
  group('timeline', () {
    test('knows months and their date ranges', () {
      expect(shiftMonth('2026-01', -1), '2025-12');
      expect(shiftMonth('2025-12', 1), '2026-01');
      expect(monthRange('2026-02'), {'create_date_min': '2026-02-01T00:00:00', 'create_date_max': '2026-02-28T23:59:59'});
      expect(beforeMonth('2026-03'), {'create_date_max': '2026-02-28T23:59:59'});
      expect(yearMonths(2026).first, '2026-12');
      expect(parseMonth('2026-13'), isNull);
    });

    test('groups runs of the same day and month', () {
      final items = [
        DateTime(2026, 11, 18, 10),
        DateTime(2026, 11, 18, 8),
        DateTime(2026, 11, 17, 23),
        DateTime(2026, 10, 2, 12),
      ];
      expect([for (final s in daySections(items)) (s.start, s.count)], [(0, 2), (2, 1), (3, 1)]);
      expect([for (final s in daySections(items, Grouping.month)) (s.key, s.count)], [('2026-11', 3), ('2026-10', 1)]);
      expect(daySections([null, null]).single.key, 'undated');
      final now = DateTime(2026, 11, 18, 12);
      expect(dayLabel(DateTime(2026, 11, 18, 1), now), 'Today');
      expect(dayLabel(DateTime(2026, 11, 17, 1), now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 11, 14), now), 'Saturday');
      expect(dayLabel(DateTime(2026, 3, 3), now), 'Tue, Mar 3');
      expect(dayLabel(DateTime(2024, 11, 12), now), 'Tue, Nov 12, 2024');
    });

    test('lays sections out in rows and moves up and down through them', () {
      final l = sectionRows([(start: 0, count: 5), (start: 5, count: 2)], 3);
      expect([for (final r in l.rows) r.header ? 'header' : 'cards'], ['header', 'cards', 'cards', 'header', 'cards']);
      expect(l.rowOf, [1, 1, 1, 2, 2, 4, 4]);
      expect(moveInRows(l.rows, l.rowOf, 1, 1), 4);
      expect(moveInRows(l.rows, l.rowOf, 4, 1), 6);
      expect(moveInRows(l.rows, l.rowOf, 5, -1), 3);
    });

    test('pages through a month, then the month before', () {
      TimelineChunk<int> page(int n, int index, int total, {bool more = true}) =>
          TimelineChunk(items: List.filled(n, 0), month: '2026-11', index: index, monthTotal: total, more: more);
      expect(nextCursor(page(60, 0, 100), 60), (month: '2026-11', index: 1));
      expect(nextCursor(page(40, 1, 100), 60), (month: '2026-10', index: 0));
      expect(nextCursor(page(10, 0, 10, more: false), 60), isNull);
    });
  });

  group('image edits', () {
    test('turns the picture and its crop together', () {
      expect(orientedSize(4000, 3000, 90), (w: 3000, h: 4000));
      const cropped = Edits(crop: CropRect(0, 0, 0.5, 0.25));
      final turned = rotateEdits(cropped, 1);
      expect(turned.rotate, 90);
      expect(turned.crop, const CropRect(0.75, 0, 0.25, 0.5));
      expect(rotateEdits(turned, -1), cropped);
      expect(rotateEdits(rotateEdits(rotateEdits(rotateEdits(cropped, 1), 1), 1), 1), cropped);
    });
    test('turns the other way on screen while mirrored', () {
      final mirrored = flipEdits(noEdits, 'h');
      expect(rotateEdits(mirrored, 1).rotate, 270);
      expect(isUnchanged(flipEdits(mirrored, 'h')), isTrue);
    });
    test('mirrors the crop', () {
      expect(flipEdits(const Edits(crop: CropRect(0.1, 0.2, 0.3, 0.4)), 'h').crop, const CropRect(0.6, 0.2, 0.3, 0.4));
    });
    test('crops to a shape and keeps the shape while dragging a corner', () {
      const size = (w: 4000, h: 3000);
      final square = cropToAspect(fullCrop, 1, size);
      expect(square.w * size.w, closeTo(square.h * size.h, 1e-2));
      final dragged = dragCrop(square, 'se', -0.1, -0.1, 1, size);
      expect(dragged.w * size.w, closeTo(dragged.h * size.h, 1e-2));
      expect(clampRect(const CropRect(0.9, -1, 0.5, 2)), const CropRect(0.5, 0, 0.5, 1));
      expect(cropPixels(const Edits(rotate: 90, crop: CropRect(0, 0, 0.5, 0.5)), size), (x: 0, y: 0, w: 1500, h: 2000));
    });
    test('keeps JPEG and PNG, and makes JPEG of the rest', () {
      expect(outputFor('Flood photo 067', '.jpg'), (type: 'image/jpeg', name: 'Flood photo 067 (edited).jpg'));
      expect(outputFor('logo.png', null), (type: 'image/png', name: 'logo (edited).png'));
      expect(outputFor('scan', '.bmp').type, 'image/jpeg');
      expect(outputFor('x (edited)', '.jpg').name, 'x (edited).jpg');
    });
    test('applies light and colour as the web does to pixels', () {
      List<double> apply(List<double> m, List<double> rgb) => [
        for (var r = 0; r < 3; r++) m[r * 5] * rgb[0] + m[r * 5 + 1] * rgb[1] + m[r * 5 + 2] * rgb[2] + m[r * 5 + 4],
      ];
      // The web: brightness scales, contrast spreads around 128, saturation around the luminance.
      List<double> web(Adjust a, List<double> rgb) {
        final b = 1 + a.brightness / 100, c = 1 + a.contrast / 100, s = a.grayscale ? 0 : 1 + a.saturation / 100;
        final x = [for (final v in rgb) (v * b - 128) * c + 128];
        final l = 0.2126 * x[0] + 0.7152 * x[1] + 0.0722 * x[2];
        return [for (final v in x) l + (v - l) * s];
      }

      for (final a in const [
        Adjust(brightness: 30),
        Adjust(contrast: -40, saturation: 50),
        Adjust(brightness: -20, contrast: 25, grayscale: true),
      ]) {
        final got = apply(adjustMatrix(a), [200, 100, 30]);
        final want = web(a, [200, 100, 30]);
        for (var i = 0; i < 3; i++) {
          expect(got[i], closeTo(want[i], 1e-6));
        }
      }
      expect(isNeutral(const Adjust()), isTrue);
      expect(isEditableImage('Image', '.heic', 'x.heic'), isFalse);
      expect(isEditableImage('Image', '', 'x.jpg'), isTrue);
    });
  });

  group('near-duplicates', () {
    test('groups each asset with its matches and drops groups inside bigger ones', () {
      final groups = groupFindings([
        (source: 1, matches: [(id: 2, score: 0.97), (id: 3, score: 0.93)]),
        (source: 2, matches: [(id: 1, score: 0.97)]),
        (source: 7, matches: [(id: 8, score: 0.99)]),
        (source: 9, matches: <Match>[]),
      ]);
      expect([for (final g in groups) [g.ids, g.score]], [[[7, 8], 0.99], [[1, 2, 3], 0.97]]);
    });
    test('leaves out pairs marked as not duplicates', () {
      final ignored = groupPairs([7, 8]).toSet();
      expect(ignored, {pairKey(8, 7)});
      expect(groupFindings([(source: 7, matches: [(id: 8, score: 0.99)])], ignored), isEmpty);
    });
    test('suggests keeping the biggest, then the earliest copy', () {
      KeepFacts a({int id = 1, int w = 1920, int h = 1080, DateTime? at}) =>
          (id: id, width: w, height: h, size: 10, created: at ?? DateTime(2026, 1, 2), duration: 0);
      expect(suggestKeep([a(), a(id: 2, w: 3840, h: 2160)]), 2);
      expect(suggestKeep([a(id: 3, at: DateTime(2026, 3, 1)), a()]), 1);
    });
  });

  group('faces', () {
    test('reads faces in seconds, with their crop as an API path', () {
      final f = FaceCard.fromJson({
        'id_file_face': 901,
        'id_file': 12,
        'id_asset': 1110,
        'name': 'Interview.mp4',
        'start_ms': 2500,
        'end_ms': 1000,
        'representative_ms': 3100,
        'id_person': 4,
        'person_name': 'Elif',
        'thumbnail_url': 'https://mam.example/api/Face/faces/901/thumbnail?id_project=1',
        'bbox': [0.1, 0.2, 0.3, 0.4],
      });
      expect(f.start, 2.5);
      expect(f.end, 2.5);
      expect(f.at, 3.1);
      expect(f.thumbnailUrl, 'Face/faces/901/thumbnail');
      expect(f.box?.w, 0.3);
      expect(FaceCard.fromJson({'id_file_face': 5, 'id_file': 1}).thumbnailUrl, 'Face/faces/5/thumbnail');
      expect(FaceBox.read({'left': 0.1, 'top': 0.1, 'width': 0, 'height': 0.2}), isNull);
    });
    test('reads people, files and jobs', () {
      final p = FacePerson.fromJson({'id_person': 3, 'name': '  ', 'media_count': 4});
      expect(p.name, isNull);
      // As the web: a blank name still counts as given (`Boolean(name)`).
      expect(p.labelled, isTrue);
      expect(FacePerson.fromJson({'id_person': 4}).labelled, isFalse);
      expect(FaceFile.fromJson({'id_file': 1, 'state': 'running'}).state, FaceJobState.running);
      expect(FaceFile.fromJson({'id_file': 1, 'completed': true}).state, FaceJobState.done);
      expect(FaceFile.fromJson({'id_file': 1}).startable, isTrue);
      expect(FaceJob.fromJson({'id_archive_job': 1, 'id_file': 2, 'state': 'Running', 'progress': 140}).progress, 100);
      expect(FaceAssetJob.fromJson({'id_archive_job': 1, 'result': 'L*FailedL* bad'}).state, 'failed');
      expect(FaceAssetJob.fromJson({'id_archive_job': 1, 'active': true, 'is_running': true}).state, 'active');
      expect(isCloseMatch(0.7), isTrue);
      expect(isCloseMatch(null), isNull);
    });
  });

  group('contact sheet', () {
    test('cuts pages after whole rows', () {
      expect(pageBreaks([(0, 90), (100, 190), (200, 290)], 290, 200), [0, 200, 290]);
      // A row taller than a page is cut where the page ends.
      expect(pageBreaks([(0, 450)], 450, 200), [0, 200, 400, 450]);
      final pdf = String.fromCharCodes(
        sheetPdf(Paper.of('A4 landscape'), [PagePicture(rgb: List.filled(12, 255).toUint8(), width: 2, height: 2)]).take(400),
      );
      expect(pdf, startsWith('%PDF-1.4'));
      expect(pdf, contains('/MediaBox [0 0 841.89 595.28]'));
    });
  });
}

extension on List<int> {
  Uint8List toUint8() => Uint8List.fromList(this);
}
