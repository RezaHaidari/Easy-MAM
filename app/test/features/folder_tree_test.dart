import 'package:easy_mam/domain/entities/library_source.dart';
import 'package:easy_mam/domain/entities/video_item.dart';
import 'package:easy_mam/features/library/folder_tree.dart';
import 'package:flutter_test/flutter_test.dart';

VideoItem item(String path, {String? source, List<String> albums = const []}) => VideoItem(
  id: path,
  path: path,
  name: path.split('/').last,
  addedAt: DateTime(2026),
  sourceId: source,
  albums: albums,
);

void main() {
  test('the library by its real folders, Photos albums and watched folders', () {
    final trip = LibrarySource(
      id: 'f1',
      kind: SourceKind.folder,
      name: 'Trip',
      path: '/Users/me/Pictures/Trip',
      addedAt: DateTime(2026),
    );
    final tree = buildFolderTree(
      [
        item('photos://A', albums: ['Holiday']),
        item('photos://B'),
        item('/Users/me/Pictures/Trip/beach.mp4', source: 'f1'),
        item('/Users/me/Pictures/Trip/day 2/sunset.jpg', source: 'f1'),
        item('/Users/me/Movies/Clips/a.mov'),
        item('/Users/me/Movies/Clips/b.mov'),
        item('/Users/me/Movies/Other/c.mov'),
      ],
      [trip],
      photosName: 'Photos',
      everythingName: 'This Mac',
    );

    expect([for (final c in tree.children) c.name], ['Movies', 'Photos', 'Trip']);
    final photos = tree.find('photos')!;
    expect(photos.total, 2 + 1); // every item, plus the album's
    expect(photos.children.single.name, 'Holiday');
    expect(photos.children.single.items.single.path, 'photos://A');

    final watched = tree.find('/Users/me/Pictures/Trip')!;
    expect(watched.source, trip);
    expect(watched.items.single.name, 'beach.mp4');
    expect(watched.children.single.name, 'day 2');
    expect(watched.total, 2);

    // "/ › Users › me › Movies" is folded to "Movies"; its folders keep their own names.
    final movies = tree.children.first;
    expect(movies.path, '/Users/me/Movies');
    expect([for (final c in movies.children) c.name], ['Clips', 'Other']);
    expect(movies.total, 3);
    expect(movies.cover?.name, 'a.mov');
    expect([for (final f in tree.pathTo('/Users/me/Movies/Clips')) f.name], ['', 'Movies', 'Clips']);
  });

  test('a single folder of loose files is shown as itself', () {
    final tree = buildFolderTree(
      [item('/var/mobile/Documents/Received/x.jpg'), item('/var/mobile/Documents/Received/y.jpg')],
      const [],
      photosName: 'Photos',
      everythingName: 'This Mac',
    );
    expect(tree.children.single.name, 'Received');
    expect(tree.children.single.items, hasLength(2));
  });
}
