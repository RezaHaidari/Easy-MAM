import 'package:easy_mam/shared/ui/results/library_options.dart';
import 'package:easy_mam/shared/ui/results/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

// The web's tests/unit/library-options.test.ts.
void main() {
  const defaults = LibraryOptions.defaults;

  test('drops only real file extensions from names', () {
    expect(withoutExtension('Interview.mp4'), 'Interview');
    expect(withoutExtension('Rundown v1.2.final.docx'), 'Rundown v1.2.final');
    expect(withoutExtension('.hidden'), '.hidden');
    expect(withoutExtension('No extension'), 'No extension');
    expect(withoutExtension('Clip.with a long tail'), 'Clip.with a long tail');
  });

  test('groups asset types and hides the groups and shortcuts the options leave out', () {
    expect(typeGroupId('VGX'), 'graphics');
    expect(typeGroupId('Subtitle'), 'caption');
    expect(typeGroupId('Closed_Caption'), 'caption');
    expect(typeGroupId('Image'), 'image');
    expect(typeGroupId(null), 'file');
    expect(typeGroupId('Bin'), 'file');
    final o = defaults.copyWith(hiddenTypes: ['image'], shortcuts: false);
    expect(o.isListed('Image'), isFalse);
    expect(o.isListed('Video'), isTrue);
    expect(o.isListed('Video', shortcut: true), isFalse);
  });

  test('keeps one view for every folder unless folders keep their own', () {
    var o = defaults.withLook(5, view: ResultsMode.list);
    expect(o.lookOf(6).view, ResultsMode.list);

    o = o.copyWith(perFolder: true).withLook(5, view: ResultsMode.filmstrip, sort: ResultsSort.newest);
    expect(o.lookOf(5), const FolderLook(view: ResultsMode.filmstrip, sort: ResultsSort.newest));
    // Other folders still use the default look.
    expect(o.lookOf(6).view, ResultsMode.list);

    o = o.applyToAll(5);
    expect(o.folderLooks, isEmpty);
    expect(o.lookOf(6), const FolderLook(view: ResultsMode.filmstrip, sort: ResultsSort.newest));
  });

  test('counts changed options and resets them, keeping the last folder', () {
    final o = defaults
        .copyWith(lastBin: 7, folderOpen: FolderOpen.doubleClick, badges: false)
        .toggleType('audio');
    expect(o.changedCount(), 3);
    final reset = o.reset();
    expect(reset.changedCount(), 0);
    expect(reset.lastBin, 7);
  });

  test('counts and resets only the shared options in Browse', () {
    final o = defaults.copyWith(folderOpen: FolderOpen.doubleClick, details: false, assetOpen: AssetOpen.quickLook);
    expect(o.changedCount(OptionsScope.browse), 2);
    final reset = o.resetScope(OptionsScope.browse);
    expect(reset.details, isTrue);
    expect(reset.assetOpen, AssetOpen.page);
    // Library-only options stay as they were.
    expect(reset.folderOpen, FolderOpen.doubleClick);
  });

  test('"Only" keeps one type group; toggling brings one back', () {
    final o = defaults.onlyType('graphics');
    expect(o.hiddenTypes, hasLength(6));
    expect(o.isListed('VGX'), isTrue);
    expect(o.isListed('Video'), isFalse);
    expect(o.toggleType('video').isListed('Video'), isTrue);
  });

  test('round-trips through the workspace and takes over the earlier page settings', () {
    final o = defaults
        .copyWith(perFolder: true, thumbFit: ThumbFit.fill, start: LibraryStart.last, lastBin: 11)
        .withLook(11, view: ResultsMode.list)
        .toggleType('audio');
    final back = LibraryOptions.fromJson(o.toJson());
    expect(back.toJson(), o.toJson());
    expect(back.lookOf(11).view, ResultsMode.list);
    expect(back.lastBin, 11);

    // Before the options were first saved: `library.tree`, `library.view`, `library.sort`.
    final legacy = LibraryOptions.fromJson(
      null,
      pages: {'library.tree': false, 'library.view': 'filmstrip', 'library.sort': 'newest'},
    );
    expect(legacy.tree, isFalse);
    expect(legacy.look, const FolderLook(view: ResultsMode.filmstrip, sort: ResultsSort.newest));
    expect(LibraryOptions.fromJson(null).look, const FolderLook());
  });
}
