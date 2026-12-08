# CS 442 Week 12 Exercise Answers — Drift, Offline Data, and Firestore

---

## Part A3 — Deliberately Break and Understand Database Operations

The experiments below were verified using a disposable in-memory SQLite database (`NativeDatabase.memory()`) in `drift_offline_app/test/database_test.dart` so that no persistent app data was harmed.

| Change | Prediction | Actual Observation | Explanation |
| :--- | :--- | :--- | :--- |
| **1. Remove `..where(...)` from `setDone` and tick one item** | Every row in `todo_items` will be updated to `done = true` instead of only the selected item. | Verified in unit test (`Experiment 1`): all 3 rows (`Item A`, `Item B`, `Item C`) changed to `done == true`. | Without `..where((t) => t.id.equals(id))`, Drift generates `UPDATE todo_items SET done = 1;` with no `WHERE` clause, so SQLite applies the update to every row in the table. |
| **2. Remove `..where(...)` from `removeTodo` and delete one item** | Every row in `todo_items` will be deleted, leaving the table empty. | Verified in unit test (`Experiment 2`): all 3 rows were deleted and `watchTodos()` returned an empty list `[]`. | Without `..where((t) => t.id.equals(id))`, Drift generates `DELETE FROM todo_items;`, which removes all rows in the table. |
| **3. Attempt to insert an empty title (`""`)** | Drift will reject the insert because `TodoItems.title` has `withLength(min: 1, max: 80)`. | Verified in unit test (`Experiment 3`): `db.addTodo('')` threw `InvalidDataException` before writing to SQLite. | Drift validates column constraints (`withLength(min: 1, max: 80)`) on the Companion object during `insert()`, protecting the database from invalid data. |
| **4. Change a database table without regenerating `app_database.g.dart`** | Dart will fail to compile if code uses the new column, or SQLite will use the stale schema from the old `.g.dart` file. | Not left in broken state; `app_database.g.dart` holds the generated `TodoItem`/`StudyNote` classes, Companions, and `CREATE TABLE` SQL. Until `dart run build_runner build` runs, new fields do not exist on generated classes. | `app_database.dart` relies on `part 'app_database.g.dart';` for `_$AppDatabase`, row classes, and table SQL. Changing a table requires regenerating `.g.dart` (and clearing old IndexedDB or bumping `schemaVersion` with a migration). |

---

## Part B — Offline Pattern Observation Table

> **Note:** The offline sync logic and `title OR body` search query were verified in code (`providers.dart`, `fake_web_service.dart`, `app_database.dart`) and via unit tests (`test/database_test.dart`). Interactive browser observations below describe the exact expected UI behavior from the implemented code; capture your own Edge screenshots in `evidence/` when running `flutter run -d edge --web-port=5000 -t lib/w12/posts_offline_main.dart`.

| Test Case | Expected Behavior (from implemented code) | Verification Status |
| :--- | :--- | :--- |
| **1. First ever run (no saved IndexedDB database)** | Shows `"No saved posts yet."` briefly while `LinearProgressIndicator` runs during the 3-second `FakeWebService.fetchPosts()` delay, then 30 posts appear once `replaceAllPosts(rows)` writes to `CachedPosts`. | Sync & `replaceAllPosts` logic verified in code; DB write/watch verified in unit tests. |
| **2. Stop and restart the application (`--web-port=5000`)** | The 30 saved posts appear **immediately** from IndexedDB (`w12_app_db`) on startup, while the blue `LinearProgressIndicator` runs in the background for 3 seconds to refresh from `FakeWebService`. | Persistence uses Drift's `w12_app_db` in IndexedDB on the same port (`5000`). |
| **3. Switch `Offline` ON and tap Refresh** | `FakeWebService.fetchPosts()` throws `WebServiceException('No internet connection.')`. `SyncNotifier` catches it, keeps the 30 saved posts visible, and displays the amber banner: `"Offline: showing saved data. No internet connection."`. | Exception handling and state preservation verified in `SyncNotifier.sync()` (`providers.dart`). |
| **4. Type a word in the search box** | **Database query**, not a web call. `searchQueryProvider` updates and `savedPostsProvider` re-runs `db.watchPosts(query)`, matching `title` OR `body` in SQLite. | `title OR body` query verified in `test/database_test.dart` (`watchPosts matches title OR body`). |
| **5. Restart while offline** | Saved posts still load immediately from the local Drift database (`CachedPosts`) without needing internet. | Verified by offline-first architecture (`OfflinePostsScreen` reads only `savedPostsProvider`). |

### Part B2 — Two Modifications Made
1. **`lib/w12/fake_web_service.dart`**: Changed `Future.delayed(const Duration(seconds: 1))` to `Duration(seconds: 3)`. While waiting 3 seconds, the user sees the blue `LinearProgressIndicator` at the top, and the old saved posts remain on screen because the UI reads `savedPostsProvider` (the local Drift stream), which is not cleared until `replaceAllPosts` succeeds.
2. **`lib/w12/app_database.dart`**: Updated `watchPosts(String query)` to match `p.title.contains(query) | p.body.contains(query)` using Drift's `|` (OR) operator.

### Part B3 — Think About Your Project (3 Lines)
1. **Web list in capstone:** In a study/course companion app, the **Course Announcements / Assignments feed** comes from the web API.
2. **Local Drift table:** A `CachedAnnouncements` table (with server `id` as primary key, `title`, `body`, and `postedAt`) would hold its saved copy.
3. **When offline:** The user should immediately see the previously cached announcements from Drift along with a non-blocking banner indicating they are viewing saved offline data.

---

## Part C — Firestore Completion Questions

1. **Two windows signed in as the same user:** When you add or tick a task in one Edge window, the second window updates automatically without refreshing because `TaskRepository.watchTasks()` listens to a real-time Firestore stream (`q.limit(50).snapshots()`), just like Drift's `.watch()`.
2. **Firestore operation behind each button:**
   - **`+` (Add):** `doc.set(Task(id: doc.id, title: title).toJson())` — **CREATE**
   - **Checkbox (Tick):** `_tasksCol().doc(t.id).update({'done': done})` — **UPDATE**
   - **Pencil (Rename):** `_tasksCol().doc(t.id).update({'title': title})` — **UPDATE**
   - **Swipe (Delete one):** `_tasksCol().doc(t.id).delete()` — **DELETE**
   - **Broom (Clear completed):** `FirebaseFirestore.instance.batch()` looping `batch.delete(d.reference)` followed by `await batch.commit()` — **BATCH DELETE**
3. **Filters (`all` / `open` / `done`):** **Firestore** does the filtering on the server! This is proven by lines 124–125 of `firestore_week10_app/lib/main.dart`:
   ```dart
   if (filter == TaskFilter.open) q = q.where('done', isEqualTo: false);
   if (filter == TaskFilter.done) q = q.where('done', isEqualTo: true);
   ```
   (Sorting by title is done in Dart on line 128 to avoid needing a composite Firestore index.)
4. **Firebase Console live edit:** Editing a task field directly in the Firebase Console immediately pushes the updated snapshot over the active listener, so the Flutter UI updates live.
5. **Security Rules (`firestore.rules`):**
   - Adding a task with a title longer than 80 characters is rejected by Firestore with `permission-denied` because of line 10 in `firestore.rules`:
     ```
     && request.resource.data.title.size() <= 80;
     ```
   - A second signed-in user **cannot** see the first user's tasks because `allow read, delete: if request.auth != null && request.auth.uid == uid;` (line 6) requires the authenticated user's `uid` to match the `{uid}` segment in `users/{uid}/tasks/{taskId}`.

---

## Part D — Check Yourself (All 6 Questions)

1. **Why does a table class need one getter per column, and what does Drift write for you from it?**
   Each getter defines a column's name, SQL type (`integer()`, `text()`, `boolean()`), and constraints (`autoIncrement()`, `withLength()`, `withDefault()`, `nullable()`). From that class, `build_runner` generates the immutable row data class (e.g., `TodoItem`), the `Companion` class used for inserts/updates (e.g., `TodoItemsCompanion`), and the underlying SQL `CREATE TABLE` statements.

2. **In `(update(todoItems)..where((t) => t.id.equals(id))).write(...)`: what do `..`, `where`, and `t` each do? What happens without `where`?**
   - `..` (Dart cascade) calls `.where(...)` on the `UpdateStatement` and returns the statement itself so `.write(...)` can be called on it.
   - `where` adds the SQL `WHERE` clause to target only matching rows.
   - `t` is the table parameter representing `todoItems` so you can reference columns like `t.id`.
   - Without `where`, **every row** in `todoItems` is updated.

3. **Why does `app_database.dart` start with a `part` line?**
   `part 'app_database.g.dart';` links `app_database.dart` to the generated file in the same Dart library so `AppDatabase` can `extend _$AppDatabase` (which is defined in `app_database.g.dart`).

4. **Is SQLite a database or a spreadsheet? Give two things a spreadsheet does not do.**
   SQLite is a real relational database engine (not a spreadsheet). Two things a spreadsheet does not do: (1) enforce strict column types and constraints (like `withLength(min: 1, max: 80)`) at the engine level, and (2) execute atomic ACID transactions (like `batch` all-or-nothing writes) and fast indexed SQL queries.

5. **Name two benefits and two limits of storing data as JSON. When is a database the better choice?**
   - **Benefits:** Universal, human-readable text format; great for sending data over web APIs or storing small settings.
   - **Limits:** No built-in querying/filtering/sorting without loading and parsing the whole file into memory; rewriting a single item requires rewriting the entire JSON text.
   - **When a database is better:** When you have lists of records that need to be searched, sorted, updated individually, or kept reliably across restarts.

6. **Do all phones have SQLite? Which platform needs `sqlite3.wasm` and `drift_worker.js`, and why?**
   Android and iOS both include SQLite in the OS (and Flutter bundles a consistent SQLite build via `sqlite3_flutter_libs`). **Web (Edge/Chrome)** needs `sqlite3.wasm` and `drift_worker.js` because browsers do not have native SQLite built in—Drift runs SQLite compiled to WebAssembly inside a Web Worker and persists the database file in IndexedDB.
