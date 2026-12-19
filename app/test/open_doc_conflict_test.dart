import 'package:flutter_test/flutter_test.dart';
import 'package:mobcode/ui/workbench/open_doc.dart';

/// Saving must not silently replace a file changed outside the editor (found on the emulator:
/// a stale editor copy overwrote an external change).
void main() {
  test('a change made outside the editor is a conflict', () {
    expect(changedOnDisk(diskText: '<h1>site</h1>', onDisk: '<h1>Live reload works</h1>', toWrite: '<h1>site</h1>EDITED'), isTrue);
  });
  test('an unchanged file is not', () {
    expect(changedOnDisk(diskText: 'a', onDisk: 'a', toWrite: 'ab'), isFalse);
  });
  test('the disk already holds what we write: no conflict', () {
    expect(changedOnDisk(diskText: 'a', onDisk: 'b', toWrite: 'b'), isFalse);
  });
  test('unreadable or deleted file, or unknown original: no conflict', () {
    expect(changedOnDisk(diskText: 'a', onDisk: null, toWrite: 'b'), isFalse);
    expect(changedOnDisk(diskText: null, onDisk: 'x', toWrite: 'b'), isFalse);
  });
}
