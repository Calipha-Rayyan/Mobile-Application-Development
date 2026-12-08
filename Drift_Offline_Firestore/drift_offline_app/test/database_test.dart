import 'package:drift/drift.dart' show InvalidDataException, Value;
import 'package:drift/native.dart';
import 'package:drift_offline_app/w12/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

AppDatabase _createInMemoryDb() {
  // Use NativeDatabase.memory() for fast, disposable in-memory testing.
  return AppDatabase.forTesting(NativeDatabase.memory());
}

void main() {
  group('Part A - TodoItems', () {
    late AppDatabase db;

    setUp(() {
      db = _createInMemoryDb();
    });

    tearDown(() async {
      await db.close();
    });

    test('insert, watch, setDone, and removeTodo work with where clauses',
        () async {
      final id1 = await db.addTodo('Buy milk');
      final id2 = await db.addTodo('Read Drift docs');

      var items = await db.watchTodos().first;
      expect(items.length, 2);
      expect(items.first.title, 'Read Drift docs'); // desc order
      expect(items.every((t) => !t.done), isTrue);

      await db.setDone(id1, true);
      items = await db.watchTodos().first;
      expect(items.firstWhere((t) => t.id == id1).done, isTrue);
      expect(items.firstWhere((t) => t.id == id2).done, isFalse);

      await db.removeTodo(id1);
      items = await db.watchTodos().first;
      expect(items.length, 1);
      expect(items.single.id, id2);
    });

    test('Experiment 1: update without where updates every row', () async {
      await db.addTodo('Item A');
      await db.addTodo('Item B');
      await db.addTodo('Item C');

      // Simulates setDone without ..where((t) => t.id.equals(id))
      await db.update(db.todoItems).write(const TodoItemsCompanion(done: Value(true)));
      final items = await db.watchTodos().first;
      expect(items.length, 3);
      expect(items.every((t) => t.done), isTrue);
    });

    test('Experiment 2: delete without where deletes every row', () async {
      await db.addTodo('Item A');
      await db.addTodo('Item B');
      await db.addTodo('Item C');

      // Simulates removeTodo without ..where((t) => t.id.equals(id))
      await db.delete(db.todoItems).go();
      final items = await db.watchTodos().first;
      expect(items, isEmpty);
    });

    test('Experiment 3: inserting empty title throws InvalidDataException',
        () async {
      await expectLater(
        () => db.addTodo(''),
        throwsA(isA<InvalidDataException>()),
      );
    });
  });

  group('Part A2 - StudyNotes', () {
    late AppDatabase db;

    setUp(() {
      db = _createInMemoryDb();
    });

    tearDown(() async {
      await db.close();
    });

    test('add, update, pin/unpin, and delete StudyNotes', () async {
      final id1 = await db.addStudyNote('Drift basics', body: 'Watch streams');
      final id2 = await db.addStudyNote('Firestore rules');

      var notes = await db.watchStudyNotes().first;
      expect(notes.length, 2);
      expect(notes.first.id, id2);

      // Pin note 1 -> should sort to top
      await db.setPinned(id1, true);
      notes = await db.watchStudyNotes().first;
      expect(notes.first.id, id1);
      expect(notes.first.isPinned, isTrue);

      // Update note 2
      await db.updateStudyNote(id2, 'Firestore rules v2', 'uid == request.auth.uid');
      notes = await db.watchStudyNotes().first;
      final updated = notes.firstWhere((n) => n.id == id2);
      expect(updated.title, 'Firestore rules v2');
      expect(updated.body, 'uid == request.auth.uid');

      // Delete note 1
      await db.deleteStudyNote(id1);
      notes = await db.watchStudyNotes().first;
      expect(notes.length, 1);
      expect(notes.single.id, id2);
    });
  });

  group('Part B - CachedPosts search (title OR body)', () {
    late AppDatabase db;

    setUp(() {
      db = _createInMemoryDb();
    });

    tearDown(() async {
      await db.close();
    });

    test('watchPosts matches title OR body', () async {
      await db.replaceAllPosts([
        CachedPostsCompanion.insert(
          id: const Value(1),
          userId: 1,
          title: 'Learning Flutter step by step',
          body: 'Sample text for post 1',
        ),
        CachedPostsCompanion.insert(
          id: const Value(2),
          userId: 1,
          title: 'Why databases matter',
          body: 'Special keyword banana in body',
        ),
      ]);

      final byTitle = await db.watchPosts('Flutter').first;
      expect(byTitle.map((p) => p.id), [1]);

      final byBody = await db.watchPosts('banana').first;
      expect(byBody.map((p) => p.id), [2]);

      final all = await db.watchPosts('').first;
      expect(all.length, 2);
    });
  });
}
