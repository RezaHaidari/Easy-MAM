import 'package:easy_mam/features/search/search_controller.dart';
import 'package:easy_mam/features/search/widgets/search_filters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import 'app_flow_test.dart' show containerOf, pumpApp, settle;
import 'image_flow_test.dart' show sampleImage;

/// A chip of the filter bar (not the search field, which shows the query too).
Finder chip(String value) => find.byWidgetPredicate((w) => w is Text && w.data == value);

void main() {
  testWidgets(
    'the docked filter panel writes the query; its chips remove filters',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final h = TestHarness(
        videos: [
          sampleVideo(indexedWith: 'fake'),
          sampleImage(),
        ],
      );
      await pumpApp(tester, h, location: '/search');
      await settle(tester, steps: 10);
      final c = containerOf(tester);
      String query() => c.read(librarySearchProvider).query;

      // Docked beside the results on a Mac.
      expect(find.byType(SearchFilterPanel), findsOneWidget);
      final panel = find.byType(SearchFilterPanel);

      await tester.ensureVisible(find.descendant(of: panel, matching: find.text('4K')));
      await settle(tester, steps: 2);
      await tester.tap(find.descendant(of: panel, matching: find.text('4K')));
      await settle(tester, steps: 5);
      expect(query(), 'res:4k');
      // The bar shows it as a chip.
      expect(chip('4K'), findsNWidgets(2)); // the panel's button and the bar's chip

      await tester.tap(find.descendant(of: panel, matching: find.text('Over 10 min')));
      await settle(tester, steps: 5);
      expect(query(), 'res:4k dur:>600');

      // Media state: Script, Yes.
      await tester.scrollUntilVisible(
        find.text('Script (described)'),
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      final script = find.ancestor(of: find.text('Script (described)'), matching: find.byType(Row)).first;
      await tester.drag(find.descendant(of: panel, matching: find.byType(Scrollable)).first, const Offset(0, -150));
      await settle(tester, steps: 30); // (past the bounce)
      await tester.tap(find.descendant(of: script, matching: find.text('Yes')));
      await settle(tester, steps: 5);
      expect(query(), 'res:4k dur:>600 has:script');

      // Media type from the tabs: Images hides the duration (and drops nothing else).
      await tester.tap(find.text('Images'));
      await settle(tester, steps: 5);
      expect(query(), 'res:4k dur:>600 has:script type:image');
      expect(find.descendant(of: panel, matching: find.text('Duration')), findsNothing);
      await tester.tap(find.text('All').first);
      await settle(tester, steps: 5);

      // Search in: Speech is a scope, shown as a chip too.
      tester
          .state<ScrollableState>(find.descendant(of: panel, matching: find.byType(Scrollable)).first)
          .position
          .jumpTo(0);
      await settle(tester, steps: 5);
      await tester.tap(find.descendant(of: panel, matching: find.text('Speech')));
      await settle(tester, steps: 5);
      expect(c.read(librarySearchProvider).scope, SearchScope.speech);
      expect(find.text('Search in'), findsNWidgets(2)); // the section and the chip

      // A chip's × removes its filter; Clear all the rest.
      await tester.tap(find.byTooltip('Remove filter').first);
      await settle(tester, steps: 5);
      expect(query(), 'dur:>600 has:script');
      await tester.tap(find.text('Clear all'));
      await settle(tester, steps: 5);
      expect(query(), '');
      expect(c.read(librarySearchProvider).scope, SearchScope.everything);

      // A word filter applies on Enter.
      await tester.scrollUntilVisible(
        find.descendant(of: panel, matching: find.text('Words')),
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.tap(find.descendant(of: panel, matching: find.text('Words')));
      await settle(tester, steps: 5);
      final fileName = find.descendant(
        of: find.ancestor(of: find.text('File name'), matching: find.byType(FilterTextField)),
        matching: find.byType(EditableText),
      );
      await tester.scrollUntilVisible(
        fileName,
        200,
        scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)).first,
      );
      await tester.enterText(fileName, 'Holiday');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, steps: 5);
      expect(query(), 'name:Holiday');

      // The Filters button hides the panel and shows it again.
      await tester.tap(find.byTooltip('Show or hide the filters'));
      await settle(tester, steps: 5);
      expect(find.byType(SearchFilterPanel), findsNothing);
      await tester.tap(find.byTooltip('Show or hide the filters'));
      await settle(tester, steps: 5);
      expect(find.byType(SearchFilterPanel), findsOneWidget);
    },
  );

  testWidgets(
    'on an iPhone the filters open in a sheet that shows the results count',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      final h = TestHarness(
        videos: [
          sampleVideo(indexedWith: 'fake'),
          sampleImage(),
        ],
        mobile: true,
      );
      await pumpApp(tester, h, location: '/search');
      tester.view.physicalSize = const Size(393, 852);
      await settle(tester, steps: 10);
      expect(find.byType(SearchFilterPanel), findsNothing);
      await tester.tap(find.byTooltip('Show or hide the filters'));
      await settle(tester, steps: 25);
      expect(find.byType(SearchFilterPanel), findsOneWidget);
      await tester.tap(find.text('Today'));
      await settle(tester, steps: 10);
      expect(containerOf(tester).read(librarySearchProvider).query, 'added:today');
      expect(find.textContaining('Show '), findsOneWidget);
      await tester.tap(find.textContaining('Show '));
      await settle(tester, steps: 25);
      expect(find.byType(SearchFilterPanel), findsNothing);
      expect(chip('Today'), findsOneWidget); // the chip (the sheet has gone)
    },
  );
}
