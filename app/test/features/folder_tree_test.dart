import 'package:easy_mam/data/db/item_store.dart';
import 'package:easy_mam/domain/entities/library_source.dart';
import 'package:easy_mam/features/library/folder_tree.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  FolderNode tree(List<DirStat> dirs, {List<LibrarySource> sources = const [], (int, String?) photos = (0, null)}) =>
      buildFolderTree(
        dirs: dirs,
        albums: photos.$1 > 0 ? const [DirStat('Holiday', 1, '/p/a.jpg')] : const [],
        photos: photos,
        sources: sources,
        resolve: (s) => s,
        photosName: 'Photos',
        everythingName: 'This Mac',
      );

  test('the library by its real folders, Photos albums and watched folders', () {
    final trip = LibrarySource(
      id: 'f1',
      kind: SourceKind.folder,
      name: 'Trip',
      path: '/Users/me/Pictures/Trip',
      addedAt: DateTime(2026),
    );
    final root = tree(
      const [
        DirStat('/Users/me/Pictures/Trip', 1, '/posters/beach.jpg'),
        DirStat('/Users/me/Pictures/Trip/day 2', 1, null),
        DirStat('/Users/me/Movies/Clips', 2, '/posters/a.jpg'),
        DirStat('/Users/me/Movies/Other', 1, null),
      ],
      sources: [trip],
      photos: (2, '/posters/p.jpg'),
    );

    expect([for (final c in root.children) c.name], ['Movies', 'Photos', 'Trip']);
    final photos = root.find('photos')!;
    expect(photos.count, 2);
    expect(photos.query, const LibraryQuery(photos: true));
    expect(photos.children.single.name, 'Holiday');
    expect(photos.children.single.query, const LibraryQuery(album: 'Holiday'));

    final watched = root.find('/Users/me/Pictures/Trip')!;
    expect(watched.source, trip);
    expect(watched.count, 1);
    expect(watched.children.single.name, 'day 2');
    expect(watched.total, 2);

    // "/ › Users › me › Movies" is folded to "Movies"; its folders keep their own names.
    final movies = root.children.first;
    expect(movies.path, '/Users/me/Movies');
    expect(movies.query, isNull); // nothing directly in it
    expect([for (final c in movies.children) c.name], ['Clips', 'Other']);
    expect(movies.total, 3);
    expect(movies.cover, '/posters/a.jpg');
    expect(root.find('/Users/me/Movies/Clips')!.query, const LibraryQuery(dir: '/Users/me/Movies/Clips'));
    expect([for (final f in root.pathTo('/Users/me/Movies/Clips')) f.name], ['', 'Movies', 'Clips']);
  });

  test('a single folder of loose files is shown as itself', () {
    final root = tree(const [DirStat('/var/mobile/Documents/Received', 2, null)]);
    expect(root.children.single.name, 'Received');
    expect(root.children.single.count, 2);
  });

  test('a hundred thousand folders build quickly', () {
    final dirs = [for (var i = 0; i < 100000; i++) DirStat('/Users/me/media/${i ~/ 100}/$i', 3, null)];
    final watch = Stopwatch()..start();
    final root = tree(dirs);
    expect(root.children.single.total, 300000);
    expect(watch.elapsedMilliseconds, lessThan(3000));
  });
}
