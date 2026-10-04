import 'sqlite.dart';
import 'text_index.dart';

/// The library in numbers, for Activity → Overview: what is there, what the AI has done
/// with it, what is in the cloud, and what came in day by day.
class LibraryOverview {
  const LibraryOverview({
    this.files = 0,
    this.images = 0,
    this.thumbnails = 0,
    this.proxies = 0,
    this.searchable = 0,
    this.described = 0,
    this.pending = 0,
    this.failed = 0,
    this.bytes = 0,
    this.proxyBytes = 0,
    this.videoSeconds = 0,
    this.describedSeconds = 0,
    this.describedImages = 0,
    this.inCloud = 0,
    this.addedByDay = const {},
  });

  final int files;
  final int images;
  int get videos => files - images;

  /// Files with a thumbnail, and videos with a proxy.
  final int thumbnails;
  final int proxies;

  /// Indexed for visual search (any analysis done).
  final int searchable;

  /// Described by the AI (scenes, objects, speech: a full analysis).
  final int described;
  final int describedImages;
  int get describedVideos => described - describedImages;

  /// Waiting to be analysed; analysis that failed last time.
  final int pending;
  final int failed;

  /// Size of the originals and of the proxies made for them.
  final int bytes;
  final int proxyBytes;

  /// Length of every video, and of the videos described.
  final double videoSeconds;
  final double describedSeconds;

  /// Files uploaded to Easy MAM Cloud.
  final int inCloud;

  /// Files added on each day (local midnight, as days since the epoch → count).
  final Map<int, int> addedByDay;

  /// Reads [db]; days of [addedByDay] since [since].
  static LibraryOverview read(Database db, {required DateTime since}) {
    final r = db
        .prepare('''
      SELECT COUNT(*), SUM(kind = 1), SUM(poster), SUM(proxy_bytes > 0), SUM(analyzed), SUM(pending),
        SUM(json_extract(data, '\$.last_error') IS NOT NULL AND analyzed = 0), SUM(size), SUM(proxy_bytes),
        SUM(CASE WHEN kind = 0 THEN json_extract(data, '\$.duration_sec') END),
        SUM(json_extract(data, '\$.analyzed_depth') IS NOT NULL),
        SUM(CASE WHEN kind = 0 AND json_extract(data, '\$.analyzed_depth') IS NOT NULL
            THEN json_extract(data, '\$.duration_sec') END),
        SUM(kind = 1 AND json_extract(data, '\$.analyzed_depth') IS NOT NULL)
      FROM items''')
        .rows()
        .first;
    int n(int i) => (r[i] as num?)?.toInt() ?? 0;
    double d(int i) => (r[i] as num?)?.toDouble() ?? 0;
    // Local days: the offset moves the epoch day boundary to local midnight.
    final offset = since.timeZoneOffset.inMilliseconds;
    final days = {
      for (final row
          in db.prepare('SELECT (added + ?) / 86400000 AS day, COUNT(*) FROM items WHERE added >= ? GROUP BY day').rows(
            [offset, since.millisecondsSinceEpoch],
          ))
        (row[0]! as num).toInt(): (row[1]! as num).toInt(),
    };
    return LibraryOverview(
      files: n(0),
      images: n(1),
      thumbnails: n(2),
      proxies: n(3),
      searchable: n(4),
      pending: n(5),
      failed: n(6),
      bytes: n(7),
      proxyBytes: n(8),
      videoSeconds: d(9),
      described: n(10),
      describedSeconds: d(11),
      describedImages: n(12),
      inCloud: (db.scalar('SELECT COUNT(*) FROM cloud_links') as num?)?.toInt() ?? 0,
      addedByDay: days,
    );
  }

  /// [read] on another isolate with its own connection: a big library is never counted on
  /// the UI thread.
  static Future<LibraryOverview> readFile(String dbFile, {required DateTime since}) => TextIndex.runner(() {
    final db = Database.open(dbFile);
    try {
      return read(db, since: since);
    } finally {
      db.close();
    }
  });

  /// Days since the epoch of [t] in local time (the keys of [addedByDay]).
  static int dayOf(DateTime t) => (t.millisecondsSinceEpoch + t.timeZoneOffset.inMilliseconds) ~/ 86400000;
}
