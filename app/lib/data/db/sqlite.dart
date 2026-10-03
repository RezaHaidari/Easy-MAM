import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// A small binding to the SQLite every platform ships (macOS and iOS: libsqlite3,
/// Linux: libsqlite3.so.0, Windows 10+: winsqlite3.dll), so the library can hold
/// millions of items without a package or a bundled copy.
final class _Sqlite {
  _Sqlite(DynamicLibrary lib)
    : open = lib
          .lookupFunction<
            Int32 Function(Pointer<Utf8>, Pointer<Pointer<Void>>, Int32, Pointer<Utf8>),
            int Function(Pointer<Utf8>, Pointer<Pointer<Void>>, int, Pointer<Utf8>)
          >('sqlite3_open_v2'),
      close = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('sqlite3_close_v2'),
      errmsg = lib.lookupFunction<Pointer<Utf8> Function(Pointer<Void>), Pointer<Utf8> Function(Pointer<Void>)>(
        'sqlite3_errmsg',
      ),
      prepare = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>, Int32, Pointer<Pointer<Void>>, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, Pointer<Utf8>, int, Pointer<Pointer<Void>>, Pointer<Pointer<Utf8>>)
          >('sqlite3_prepare_v2'),
      step = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('sqlite3_step'),
      reset = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('sqlite3_reset'),
      clearBindings = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
        'sqlite3_clear_bindings',
      ),
      finalize = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('sqlite3_finalize'),
      bindInt64 = lib
          .lookupFunction<Int32 Function(Pointer<Void>, Int32, Int64), int Function(Pointer<Void>, int, int)>(
            'sqlite3_bind_int64',
          ),
      bindDouble = lib
          .lookupFunction<Int32 Function(Pointer<Void>, Int32, Double), int Function(Pointer<Void>, int, double)>(
            'sqlite3_bind_double',
          ),
      bindText = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int32, Pointer<Utf8>, Int32, IntPtr),
            int Function(Pointer<Void>, int, Pointer<Utf8>, int, int)
          >('sqlite3_bind_text'),
      bindNull = lib.lookupFunction<Int32 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>(
        'sqlite3_bind_null',
      ),
      columnCount = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
        'sqlite3_column_count',
      ),
      columnType = lib.lookupFunction<Int32 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>(
        'sqlite3_column_type',
      ),
      columnInt64 = lib.lookupFunction<Int64 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>(
        'sqlite3_column_int64',
      ),
      columnDouble = lib.lookupFunction<Double Function(Pointer<Void>, Int32), double Function(Pointer<Void>, int)>(
        'sqlite3_column_double',
      ),
      columnText = lib
          .lookupFunction<Pointer<Utf8> Function(Pointer<Void>, Int32), Pointer<Utf8> Function(Pointer<Void>, int)>(
            'sqlite3_column_text',
          ),
      columnBytes = lib.lookupFunction<Int32 Function(Pointer<Void>, Int32), int Function(Pointer<Void>, int)>(
        'sqlite3_column_bytes',
      ),
      changes = lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('sqlite3_changes'),
      columnName = lib
          .lookupFunction<Pointer<Utf8> Function(Pointer<Void>, Int32), Pointer<Utf8> Function(Pointer<Void>, int)>(
            'sqlite3_column_name',
          );

  final int Function(Pointer<Utf8>, Pointer<Pointer<Void>>, int, Pointer<Utf8>) open;
  final int Function(Pointer<Void>) close;
  final Pointer<Utf8> Function(Pointer<Void>) errmsg;
  final int Function(Pointer<Void>, Pointer<Utf8>, int, Pointer<Pointer<Void>>, Pointer<Pointer<Utf8>>) prepare;
  final int Function(Pointer<Void>) step, reset, clearBindings, finalize, columnCount, changes;
  final int Function(Pointer<Void>, int, int) bindInt64;
  final int Function(Pointer<Void>, int, double) bindDouble;
  final int Function(Pointer<Void>, int, Pointer<Utf8>, int, int) bindText;
  final int Function(Pointer<Void>, int) bindNull, columnType, columnInt64, columnBytes;
  final double Function(Pointer<Void>, int) columnDouble;
  final Pointer<Utf8> Function(Pointer<Void>, int) columnText, columnName;

  static _Sqlite? _instance;

  static _Sqlite get instance => _instance ??= _Sqlite(_load());

  static DynamicLibrary _load() {
    if (Platform.isIOS) {
      // The system's copy (in the shared cache); also linked into the app as a fallback.
      try {
        return DynamicLibrary.open('/usr/lib/libsqlite3.dylib');
      } on ArgumentError {
        return DynamicLibrary.process();
      }
    }
    if (Platform.isMacOS) return DynamicLibrary.open('/usr/lib/libsqlite3.dylib');
    if (Platform.isWindows) return DynamicLibrary.open('winsqlite3.dll');
    if (Platform.isAndroid) return DynamicLibrary.open('libsqlite3.so');
    return DynamicLibrary.open('libsqlite3.so.0');
  }
}

const _ok = 0, _row = 100, _done = 101;
const _openReadWrite = 0x2, _openCreate = 0x4, _openFullMutex = 0x10000;
const _typeInteger = 1, _typeFloat = 2, _typeText = 3, _typeNull = 5;

/// SQLITE_TRANSIENT: SQLite copies bound text.
const _transient = -1;

class SqliteException implements Exception {
  SqliteException(this.message, [this.sql]);
  final String message;
  final String? sql;
  @override
  String toString() => 'SqliteException: $message${sql == null ? '' : ' ($sql)'}';
}

/// One connection. Statements are cached by their SQL.
class Database {
  Database._(this._db);

  /// Opens (or creates) [path]; WAL so readers in other isolates are not blocked.
  factory Database.open(String path) {
    final s = _Sqlite.instance;
    return using((arena) {
      final out = arena<Pointer<Void>>();
      final rc = s.open(
        path.toNativeUtf8(allocator: arena),
        out,
        _openReadWrite | _openCreate | _openFullMutex,
        nullptr,
      );
      if (rc != _ok) {
        final message = out.value == nullptr ? 'cannot open $path' : s.errmsg(out.value).toDartString();
        if (out.value != nullptr) s.close(out.value);
        throw SqliteException(message);
      }
      final db = Database._(out.value)
        ..execute('PRAGMA journal_mode=WAL')
        ..execute('PRAGMA synchronous=NORMAL')
        ..execute('PRAGMA busy_timeout=5000')
        ..execute('PRAGMA temp_store=MEMORY');
      return db;
    });
  }

  final Pointer<Void> _db;
  final _statements = <String, Statement>{};
  bool _closed = false;
  int _depth = 0;

  _Sqlite get _s => _Sqlite.instance;

  String get _error => _s.errmsg(_db).toDartString();

  /// A prepared statement, cached and reused.
  Statement prepare(String sql) {
    if (_closed) throw SqliteException('database is closed', sql);
    final cached = _statements[sql];
    if (cached != null) return cached;
    return using((arena) {
      final out = arena<Pointer<Void>>();
      final rc = _s.prepare(_db, sql.toNativeUtf8(allocator: arena), -1, out, nullptr);
      if (rc != _ok) throw SqliteException(_error, sql);
      return _statements[sql] = Statement._(this, out.value, sql);
    });
  }

  /// Runs [sql] (no results); [args] are bound in order.
  int execute(String sql, [List<Object?> args = const []]) => prepare(sql).run(args);

  List<Map<String, Object?>> select(String sql, [List<Object?> args = const []]) => prepare(sql).select(args);

  Object? scalar(String sql, [List<Object?> args = const []]) {
    final rows = prepare(sql).rows(args);
    return rows.isEmpty ? null : rows.first.first;
  }

  int get changes => _s.changes(_db);

  /// Runs [body] in one transaction (nested calls join the outer one).
  T transaction<T>(T Function() body) {
    if (_depth > 0) {
      _depth++;
      try {
        return body();
      } finally {
        _depth--;
      }
    }
    execute('BEGIN IMMEDIATE');
    _depth = 1;
    try {
      final result = body();
      execute('COMMIT');
      return result;
    } catch (_) {
      execute('ROLLBACK');
      rethrow;
    } finally {
      _depth = 0;
    }
  }

  void close() {
    if (_closed) return;
    for (final s in _statements.values) {
      _s.finalize(s._stmt);
    }
    _statements.clear();
    _s.close(_db);
    _closed = true;
  }
}

class Statement {
  Statement._(this._database, this._stmt, this.sql);

  final Database _database;
  final Pointer<Void> _stmt;
  final String sql;

  _Sqlite get _s => _Sqlite.instance;

  void _bind(List<Object?> args) {
    _s.reset(_stmt);
    _s.clearBindings(_stmt);
    for (var i = 0; i < args.length; i++) {
      final v = args[i];
      final rc = switch (v) {
        null => _s.bindNull(_stmt, i + 1),
        final bool b => _s.bindInt64(_stmt, i + 1, b ? 1 : 0),
        final int n => _s.bindInt64(_stmt, i + 1, n),
        final double d => _s.bindDouble(_stmt, i + 1, d),
        final String t => using((arena) {
          final units = t.toNativeUtf8(allocator: arena);
          return _s.bindText(_stmt, i + 1, units, units.length, _transient);
        }),
        _ => throw SqliteException('cannot bind ${v.runtimeType}', sql),
      };
      if (rc != _ok) throw SqliteException(_database._error, sql);
    }
  }

  Object? _column(int i) => switch (_s.columnType(_stmt, i)) {
    _typeInteger => _s.columnInt64(_stmt, i),
    _typeFloat => _s.columnDouble(_stmt, i),
    _typeText => _s.columnText(_stmt, i).toDartString(length: _s.columnBytes(_stmt, i)),
    _typeNull => null,
    _ => null, // blobs are not used
  };

  int run([List<Object?> args = const []]) {
    _bind(args);
    final rc = _s.step(_stmt);
    _s.reset(_stmt);
    if (rc != _done && rc != _row) throw SqliteException(_database._error, sql);
    return _database.changes;
  }

  /// Rows as lists of column values.
  List<List<Object?>> rows([List<Object?> args = const []]) {
    _bind(args);
    final out = <List<Object?>>[];
    final columns = _s.columnCount(_stmt);
    try {
      while (true) {
        final rc = _s.step(_stmt);
        if (rc == _done) break;
        if (rc != _row) throw SqliteException(_database._error, sql);
        out.add([for (var i = 0; i < columns; i++) _column(i)]);
      }
    } finally {
      _s.reset(_stmt);
    }
    return out;
  }

  List<Map<String, Object?>> select([List<Object?> args = const []]) {
    final names = _names;
    return [
      for (final r in rows(args)) {for (var i = 0; i < r.length; i++) names[i]: r[i]},
    ];
  }

  late final List<String> _names = [
    for (var i = 0; i < _s.columnCount(_stmt); i++) _s.columnName(_stmt, i).toDartString(),
  ];
}
